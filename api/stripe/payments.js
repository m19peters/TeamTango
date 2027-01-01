import { randomUUID } from 'node:crypto'
import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadCheckoutAccount,
  loadUserStripeAccount,
  markRegistrationPaid,
  publicStripeError,
  readJsonBody,
  refreshConnectAccount,
  requestOrigin,
  requireUser,
  userClient
} from '../../lib/stripe-lib.js'
import { formatTrainingEventWhen } from '../../src/utils/trainingFormat.js'

function newPayToken() {
  return `${randomUUID()}${randomUUID()}`.replaceAll('-', '')
}

async function assignDueTrainingPayTokens(admin, registrations, eventsById) {
  for (const registration of registrations) {
    if (registration.pay_token) continue
    if (registration.status !== 'registered' || registration.payment_status !== 'unpaid') continue
    const event = eventsById[registration.event_id]
    if (registrationAmountCents(registration, event) < 50) continue
    const token = newPayToken()
    const { data, error } = await admin
      .from('training_registrations')
      .update({ pay_token: token })
      .eq('id', registration.id)
      .is('pay_token', null)
      .select('id, pay_token')
      .maybeSingle()
    if (error) throw error
    if (data?.pay_token) registration.pay_token = data.pay_token
    else {
      const { data: current } = await admin
        .from('training_registrations')
        .select('pay_token')
        .eq('id', registration.id)
        .maybeSingle()
      registration.pay_token = current?.pay_token || null
    }
  }
}

async function requireTrainingStaff(accessToken, trainingId) {
  const auth = await requireUser(accessToken)
  if (auth.error) return auth
  if (!trainingId) {
    return { error: { status: 400, body: { error: 'Choose a training.' } } }
  }
  const supabase = userClient(accessToken)
  const { data, error } = await supabase.rpc('is_training_staff', { training_uuid: trainingId })
  if (error || !data) {
    return { error: { status: 403, body: { error: 'Only training staff can view payments.' } } }
  }
  return { ...auth, supabase, staff: true }
}

async function requireTrainingViewer(accessToken, trainingId) {
  const staffAuth = await requireTrainingStaff(accessToken, trainingId)
  if (!staffAuth.error) return staffAuth
  const auth = await requireUser(accessToken)
  if (auth.error) return auth
  if (!trainingId) {
    return { error: { status: 400, body: { error: 'Choose a training.' } } }
  }
  const supabase = userClient(accessToken)
  const { data: playerIds, error } = await supabase.rpc('training_player_ids_for_user', { training_uuid: trainingId })
  const ids = (playerIds || []).map(row => (typeof row === 'string' ? row : row?.training_player_ids_for_user || row?.player_id)).filter(Boolean)
  if (error || !ids.length) {
    return { error: { status: 403, body: { error: 'You cannot view those payments.' } } }
  }
  return { ...auth, supabase, staff: false, playerIds: new Set(ids) }
}

async function requireHeadTrainer(accessToken, trainingId) {
  const auth = await requireTrainingStaff(accessToken, trainingId)
  if (auth.error) return auth
  const { data, error } = await auth.supabase.rpc('is_training_head', { training_uuid: trainingId })
  if (error || !data) {
    return { error: { status: 403, body: { error: 'Only the head trainer can change payment setup or refund.' } } }
  }
  return auth
}

function chargeFromIntent(intent) {
  const charge = intent?.latest_charge
  if (!charge || typeof charge === 'string') return null
  return charge
}

function stripePaymentStatus(intent) {
  if (intent?.status !== 'succeeded') return ''
  const charge = chargeFromIntent(intent)
  const refundedAmount = Number(charge?.amount_refunded || 0)
  const amount = Number(charge?.amount || intent.amount || 0)
  if (charge?.refunded || (amount > 0 && refundedAmount >= amount)) return 'refunded'
  return 'paid'
}

function stripePaidAt(intent, status) {
  const charge = chargeFromIntent(intent)
  if (status === 'refunded') {
    const refund = charge?.refunds?.data?.[0]
    if (refund?.created) return new Date(refund.created * 1000).toISOString()
  }
  const seconds = charge?.created || intent.created
  return seconds ? new Date(seconds * 1000).toISOString() : null
}

async function listConnectedPaymentIntents(stripe, accountId) {
  const intents = []
  let startingAfter
  for (let page = 0; page < 5; page += 1) {
    const params = { limit: 100, expand: ['data.latest_charge'] }
    if (startingAfter) params.starting_after = startingAfter
    const result = await stripe.paymentIntents.list(params, { stripeAccount: accountId })
    intents.push(...(result.data || []))
    if (!result.has_more || !result.data?.length) break
    startingAfter = result.data[result.data.length - 1].id
  }
  return intents
}

async function markRegistrationRefundedFromStripe(admin, { registrationId, paymentIntentId: intentId, refundId, amountCents }) {
  const { data: current } = await admin
    .from('training_registrations')
    .select('id, payment_status')
    .eq('id', registrationId)
    .maybeSingle()
  if (!current) return null
  if (current.payment_status === 'refunded') return current
  const patch = {
    payment_status: 'refunded',
    stripe_refund_id: refundId || null,
    updated_at: new Date().toISOString()
  }
  if (intentId) patch.stripe_payment_intent_id = intentId
  if (amountCents > 0) patch.amount_cents = amountCents
  const { data, error } = await admin
    .from('training_registrations')
    .update(patch)
    .eq('id', registrationId)
    .in('payment_status', ['unpaid', 'paid'])
    .select('id, payment_status')
    .maybeSingle()
  if (error) throw error
  return data
}

async function loadTrainingPayments(admin, trainingId) {
  const { data: registrations, error } = await admin
    .from('training_registrations')
    .select('id, event_id, training_id, player_id, status, payment_status, amount_cents, amount_override_cents, pay_token, stripe_checkout_session_id, stripe_payment_intent_id, stripe_refund_id, updated_at, created_at')
    .eq('training_id', trainingId)
  if (error) throw error

  const playerIds = [...new Set((registrations || []).map(row => row.player_id).filter(Boolean))]
  const eventIds = [...new Set((registrations || []).map(row => row.event_id).filter(Boolean))]
  const [{ data: players }, { data: events }] = await Promise.all([
    playerIds.length
      ? admin.from('players').select('id, first_name, last_name').in('id', playerIds)
      : Promise.resolve({ data: [] }),
    eventIds.length
      ? admin.from('training_events').select('id, event_date, event_time, location, cost').in('id', eventIds)
      : Promise.resolve({ data: [] })
  ])

  return {
    registrations: registrations || [],
    playersById: Object.fromEntries((players || []).map(row => [row.id, row])),
    eventsById: Object.fromEntries((events || []).map(row => [row.id, row]))
  }
}

function playerName(player) {
  return `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Player'
}

function eventLabel(event) {
  if (!event) return 'Training event'
  return [formatTrainingEventWhen(event), event.location].filter(Boolean).join(' · ')
}

function registrationAmountCents(registration, event) {
  if (registration.amount_override_cents != null) return Math.max(Number(registration.amount_override_cents) || 0, 0)
  if (registration.amount_cents != null) return Math.max(Number(registration.amount_cents) || 0, 0)
  return event?.cost != null ? Math.round(Number(event.cost) * 100) : 0
}

function storedPaymentRow(registration, playersById, eventsById) {
  const event = eventsById[registration.event_id]
  const unpaidRegistered = registration.status === 'registered' && registration.payment_status === 'unpaid'
  if (registration.payment_status !== 'paid' && registration.payment_status !== 'refunded' && !unpaidRegistered) return null
  const amountCents = registrationAmountCents(registration, event)
  return {
    id: registration.id,
    registrationId: registration.id,
    playerName: playerName(playersById[registration.player_id]),
    eventLabel: eventLabel(event),
    amountCents,
    amountOverrideCents: registration.amount_override_cents,
    amountDue: amountCents / 100,
    currency: 'usd',
    status: registration.payment_status === 'paid' || registration.payment_status === 'refunded' ? registration.payment_status : 'unpaid',
    paidAt: registration.payment_status === 'paid' || registration.payment_status === 'refunded' ? (registration.updated_at || registration.created_at) : null,
    eventId: registration.event_id || null,
    playerId: registration.player_id || null,
    payToken: registration.pay_token || null,
    source: 'signup'
  }
}

async function reconcileIntent(admin, registration, intent, status) {
  if (!registration) return registration
  const intentId = intent.id
  const amountCents = Number(intent.amount_received || intent.amount || 0)
  const charge = chargeFromIntent(intent)
  const refundId = charge?.refunds?.data?.[0]?.id || null

  if (status === 'paid' && registration.payment_status !== 'paid' && registration.payment_status !== 'refunded') {
    await markRegistrationPaid(admin, {
      registrationId: registration.id,
      sessionId: registration.stripe_checkout_session_id || null,
      paymentIntentId: intentId
    })
    if (amountCents > 0) {
      await admin
        .from('training_registrations')
        .update({ amount_cents: amountCents, updated_at: new Date().toISOString() })
        .eq('id', registration.id)
        .eq('payment_status', 'paid')
    }
    return { ...registration, payment_status: 'paid', stripe_payment_intent_id: intentId, amount_cents: amountCents || registration.amount_cents }
  }

  if (status === 'refunded' && registration.payment_status !== 'refunded') {
    await markRegistrationRefundedFromStripe(admin, {
      registrationId: registration.id,
      paymentIntentId: intentId,
      refundId,
      amountCents
    })
    return { ...registration, payment_status: 'refunded', stripe_payment_intent_id: intentId, stripe_refund_id: refundId }
  }

  if (!registration.stripe_payment_intent_id && intentId) {
    await admin
      .from('training_registrations')
      .update({ stripe_payment_intent_id: intentId, updated_at: new Date().toISOString() })
      .eq('id', registration.id)
    return { ...registration, stripe_payment_intent_id: intentId }
  }

  return registration
}

function intentBelongsToTraining(intent, trainingId, registrationsById, registrationsByIntent) {
  const metadataTraining = intent.metadata?.training_id
  if (metadataTraining && metadataTraining !== trainingId) return false
  if (metadataTraining === trainingId) return true
  if (intent.metadata?.registration_id && registrationsById[intent.metadata.registration_id]) return true
  if (registrationsByIntent[intent.id]) return true
  return false
}

export async function loadTrainerPaymentStatus({ accessToken, trainingId }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const auth = await requireTrainingViewer(accessToken, trainingId)
  if (auth.error) return auth.error
  const { data: isHead } = auth.staff
    ? await auth.supabase.rpc('is_training_head', { training_uuid: trainingId })
    : { data: false }

  const stripeState = getStripe()
  const existing = await loadCheckoutAccount(admin, trainingId)
  let account = existing
  if (existing && stripeState.ok) {
    const refreshed = await refreshConnectAccount(stripeState.stripe, admin, existing.stripe_account_id)
    account = {
      ...existing,
      charges_enabled: Boolean(refreshed.charges_enabled),
      details_submitted: Boolean(refreshed.details_submitted)
    }
  }

  const loaded = await loadTrainingPayments(admin, trainingId)
  if (!auth.staff) {
    loaded.registrations = loaded.registrations.filter(row => auth.playerIds.has(row.player_id))
  }
  await assignDueTrainingPayTokens(admin, loaded.registrations, loaded.eventsById)
  const registrationsById = Object.fromEntries(loaded.registrations.map(row => [row.id, row]))
  const registrationsByIntent = Object.fromEntries(
    loaded.registrations.filter(row => row.stripe_payment_intent_id).map(row => [row.stripe_payment_intent_id, row])
  )

  const payments = []
  const matchedRegistrationIds = new Set()
  let stripeLive = false
  let stripeError = ''

  if (auth.staff && account?.stripe_account_id && stripeState.ok) {
    try {
      const intents = await listConnectedPaymentIntents(stripeState.stripe, account.stripe_account_id)
      stripeLive = true
      for (const intent of intents) {
        const status = stripePaymentStatus(intent)
        if (!status) continue
        if (!intentBelongsToTraining(intent, trainingId, registrationsById, registrationsByIntent)) continue

        const registrationId = intent.metadata?.registration_id
        let registration = (registrationId && registrationsById[registrationId])
          || registrationsByIntent[intent.id]
          || null
        if (registration && registration.training_id !== trainingId) registration = null
        if (registration) {
          registration = await reconcileIntent(admin, registration, intent, status)
          registrationsById[registration.id] = registration
          const index = loaded.registrations.findIndex(row => row.id === registration.id)
          if (index >= 0) loaded.registrations[index] = { ...loaded.registrations[index], ...registration }
          matchedRegistrationIds.add(registration.id)
        }
      }
    } catch (error) {
      stripeError = publicStripeError(error, 'Could not read Stripe payments.')
    }
  }

  const { data: links } = await auth.supabase
    .from('player_users')
    .select('player_id')
    .eq('user_id', auth.user.id)
  const linkedPlayerIds = new Set((links || []).map(link => link.player_id))

  for (const registration of loaded.registrations) {
    const current = registrationsById[registration.id] || registration
    const stored = storedPaymentRow(current, loaded.playersById, loaded.eventsById)
    if (!stored) continue
    stored.linkedToViewer = linkedPlayerIds.has(stored.playerId)
    payments.push(stored)
  }

  payments.sort((left, right) => String(left.playerName || '').localeCompare(String(right.playerName || ''))
    || String(left.eventLabel || '').localeCompare(String(right.eventLabel || '')))

  return {
    status: 200,
    body: {
      configured: stripeState.ok,
      connected: Boolean(account),
      chargesEnabled: Boolean(account?.charges_enabled),
      detailsSubmitted: Boolean(account?.details_submitted),
      stripeLive,
      stripeError,
      canManageSetup: Boolean(isHead),
      canRefund: Boolean(isHead),
      canSetAmount: Boolean(isHead),
      payments
    }
  }
}

async function dashboardLinkForAccount(stripe, accountId, origin, refreshPath) {
  const refreshUrl = `${origin}${refreshPath}`
  try {
    const link = await stripe.v2.core.accountLinks.create({
      account: accountId,
      use_case: {
        type: 'account_dashboard',
        account_dashboard: { refresh_url: refreshUrl }
      }
    })
    if (link?.url) return link.url
  } catch {
    // Full-dashboard accounts may reject an Account Link. Fall through.
  }

  try {
    const login = await stripe.accounts.createLoginLink(accountId)
    if (login?.url) return login.url
  } catch {
    // Login links are for Express accounts.
  }

  return 'https://dashboard.stripe.com'
}

export async function createTrainerDashboardLink({ accessToken, trainingId, origin }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const auth = await requireHeadTrainer(accessToken, trainingId)
  if (auth.error) return auth.error

  const account = await loadCheckoutAccount(admin, trainingId)
  if (!account) return { status: 409, body: { error: 'This trainer has not connected Stripe.' } }

  const stripeState = getStripe()
  if (!stripeState.ok) {
    return {
      status: 200,
      body: { url: 'https://dashboard.stripe.com', configured: false }
    }
  }

  const url = await dashboardLinkForAccount(
    stripeState.stripe,
    account.stripe_account_id,
    origin,
    `/training/payments?training=${encodeURIComponent(trainingId)}`
  )
  return { status: 200, body: { url, configured: true } }
}

export async function createOwnDashboardLink({ accessToken, origin }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const account = await loadUserStripeAccount(admin, auth.user.id)
  if (!account) return { status: 409, body: { error: 'Connect Stripe on your profile first.' } }

  const stripeState = getStripe()
  if (!stripeState.ok) {
    return {
      status: 200,
      body: { url: 'https://dashboard.stripe.com', configured: false }
    }
  }

  const url = await dashboardLinkForAccount(stripeState.stripe, account.stripe_account_id, origin, '/profile')
  return { status: 200, body: { url, configured: true } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const accessToken = accessTokenFrom(req)
    const result = body.dashboard
      ? (body.trainingId
        ? await createTrainerDashboardLink({
          accessToken,
          trainingId: body.trainingId,
          origin: requestOrigin(req)
        })
        : await createOwnDashboardLink({
          accessToken,
          origin: requestOrigin(req)
        }))
      : await loadTrainerPaymentStatus({
        accessToken,
        trainingId: body.trainingId
      })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe payments error:', error)
    res.status(500).json({ error: publicStripeError(error, 'Could not load trainer payments.') })
  }
}
