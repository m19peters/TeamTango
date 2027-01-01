import {
  accessTokenFrom,
  adminClient,
  amountCents,
  confirmCheckoutSession,
  getStripe,
  loadCheckoutAccount,
  needsPayment,
  readJsonBody,
  requestOrigin,
  requireUser,
  userClient
} from '../lib/stripe-lib.js'

async function loadRegistrationForPayer(admin, accessToken, { registrationId, token }) {
  const supabase = userClient(accessToken)
  if (token) {
    const { data, error } = await supabase.rpc('get_training_pay_offer', { p_token: token })
    if (error) return { error: { status: 403, body: { error: error.message } } }
    const offer = Array.isArray(data) ? data[0] : data
    if (!offer) return { error: { status: 404, body: { error: 'Pay link not found.' } } }
    registrationId = offer.registration_id
  }

  const { data: registration, error } = await admin
    .from('training_registrations')
    .select('id, event_id, training_id, player_id, status, payment_status, amount_cents, amount_override_cents, pay_token, signed_up_by')
    .eq('id', registrationId)
    .maybeSingle()
  if (error || !registration) return { error: { status: 404, body: { error: 'Signup not found.' } } }

  const { data: allowed } = await supabase
    .from('training_registrations')
    .select('id')
    .eq('id', registration.id)
    .maybeSingle()
  if (!allowed) return { error: { status: 403, body: { error: 'You cannot pay for that signup.' } } }

  const { data: event } = await admin
    .from('training_events')
    .select('id, training_id, event_date, location, cost')
    .eq('id', registration.event_id)
    .maybeSingle()
  const { data: training } = await admin
    .from('trainings')
    .select('id, name')
    .eq('id', registration.training_id)
    .maybeSingle()
  const { data: player } = await admin
    .from('players')
    .select('id, first_name, last_name')
    .eq('id', registration.player_id)
    .maybeSingle()

  return { registration, event, training, player }
}

export async function createTrainingCheckout({ accessToken, registrationId, token, origin }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const loaded = await loadRegistrationForPayer(admin, accessToken, { registrationId, token })
  if (loaded.error) return loaded.error
  const { registration, event, training, player } = loaded

  if (registration.status !== 'registered') {
    return { status: 400, body: { error: 'A wait-list signup is not charged.' } }
  }
  if (registration.payment_status === 'paid') {
    return { status: 200, body: { alreadyPaid: true } }
  }
  if (registration.amount_override_cents != null && !(Number(registration.amount_override_cents) >= 50)) {
    return { status: 400, body: { error: 'This event has no checkout.' } }
  }
  if (registration.amount_override_cents == null && !needsPayment(event?.cost) && !(registration.amount_cents > 0)) {
    return { status: 400, body: { error: 'This event has no checkout.' } }
  }

  const account = await loadCheckoutAccount(admin, registration.training_id)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this trainer can accept charges.' } }
  }

  const cents = registration.amount_override_cents != null
    ? Number(registration.amount_override_cents)
    : amountCents(event.cost, registration.amount_cents)
  if (cents < 50) {
    return { status: 400, body: { error: 'This event has no checkout.' } }
  }

  const payPath = registration.pay_token ? `/training/pay/${registration.pay_token}` : '/training'
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: `${training?.name || 'Training'} · ${event.event_date}`,
          description: `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || event.location
        }
      }
    }],
    success_url: `${origin}${payPath}?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}${payPath}?cancelled=1`,
    metadata: {
      registration_id: registration.id,
      training_id: registration.training_id,
      event_id: registration.event_id,
      player_id: registration.player_id
    },
    payment_intent_data: {
      metadata: {
        registration_id: registration.id,
        training_id: registration.training_id
      }
    }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('training_registrations')
    .update({
      stripe_checkout_session_id: session.id,
      amount_cents: cents,
      updated_at: new Date().toISOString()
    })
    .eq('id', registration.id)

  return { status: 200, body: { url: session.url } }
}

function registrationAmountCents(registration, event) {
  if (registration.amount_override_cents != null) return Math.max(Number(registration.amount_override_cents) || 0, 0)
  if (registration.amount_cents != null) return Math.max(Number(registration.amount_cents) || 0, 0)
  return event?.cost != null ? Math.round(Number(event.cost) * 100) : 0
}

export async function createTrainingPayAllCheckout({ accessToken, trainingId, playerId, origin }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!trainingId || !playerId) return { status: 400, body: { error: 'Choose a player.' } }

  const supabase = userClient(accessToken)
  const { data: linked } = await supabase
    .from('player_users')
    .select('player_id')
    .eq('player_id', playerId)
    .eq('user_id', auth.user.id)
    .maybeSingle()
  if (!linked) return { status: 403, body: { error: 'Only a linked player or guardian can pay that training amount.' } }

  const { data: registrations, error } = await admin
    .from('training_registrations')
    .select('id, event_id, training_id, player_id, status, payment_status, amount_cents, amount_override_cents, pay_token')
    .eq('training_id', trainingId)
    .eq('player_id', playerId)
  if (error) throw error

  const eventIds = [...new Set((registrations || []).map(row => row.event_id).filter(Boolean))]
  const { data: events } = eventIds.length
    ? await admin.from('training_events').select('id, training_id, event_date, location, cost').in('id', eventIds)
    : { data: [] }
  const eventsById = Object.fromEntries((events || []).map(row => [row.id, row]))

  const included = (registrations || []).filter(registration => {
    if (registration.status !== 'registered' || registration.payment_status !== 'unpaid') return false
    return registrationAmountCents(registration, eventsById[registration.event_id]) >= 50
  })
  const cents = included.reduce((sum, registration) => (
    sum + registrationAmountCents(registration, eventsById[registration.event_id])
  ), 0)
  if (!included.length || cents < 50) {
    return { status: 400, body: { error: 'This player has no confirmed training amount due.' } }
  }

  const account = await loadCheckoutAccount(admin, trainingId)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this trainer can accept charges.' } }
  }

  const { data: training } = await admin.from('trainings').select('id, name').eq('id', trainingId).maybeSingle()
  const { data: player } = await admin.from('players').select('id, first_name, last_name').eq('id', playerId).maybeSingle()
  const registrationIds = included.map(registration => registration.id)
  const metadata = {
    kind: 'training',
    pay_all: '1',
    registration_id: registrationIds[0],
    registration_ids: registrationIds.join(','),
    training_id: trainingId,
    player_id: playerId
  }
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: `${training?.name || 'Training'} · Pay all in full`,
          description: `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Player'
        }
      }
    }],
    success_url: `${origin}/training/payments?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}/training/payments?cancelled=1`,
    metadata,
    payment_intent_data: { metadata }
  }, { stripeAccount: account.stripe_account_id })

  for (const registration of included) {
    await admin
      .from('training_registrations')
      .update({
        stripe_checkout_session_id: session.id,
        amount_cents: registrationAmountCents(registration, eventsById[registration.event_id]),
        updated_at: new Date().toISOString()
      })
      .eq('id', registration.id)
  }

  return { status: 200, body: { url: session.url } }
}

export async function confirmTrainingCheckout({ accessToken, sessionId, token, registrationId, trainingId }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!sessionId) return { status: 400, body: { error: 'Missing checkout session.' } }

  if (!registrationId && !token) {
    if (!trainingId) return { status: 400, body: { error: 'Choose a training.' } }
    const account = await loadCheckoutAccount(admin, trainingId)
    if (!account) return { status: 409, body: { error: 'This trainer has not connected Stripe.' } }
    const result = await confirmCheckoutSession(stripeState.stripe, admin, {
      sessionId,
      accountId: account.stripe_account_id
    })
    return { status: 200, body: { paid: Boolean(result.paid) } }
  }

  const loaded = await loadRegistrationForPayer(admin, accessToken, { registrationId, token })
  if (loaded.error) return loaded.error
  const account = await loadCheckoutAccount(admin, loaded.registration.training_id)
  if (!account) return { status: 409, body: { error: 'This trainer has not connected Stripe.' } }

  const result = await confirmCheckoutSession(stripeState.stripe, admin, {
    sessionId,
    accountId: account.stripe_account_id
  })
  if (!result.payAll && result.registrationId && result.registrationId !== loaded.registration.id) {
    return { status: 403, body: { error: 'That payment does not match this signup.' } }
  }
  return { status: 200, body: { paid: Boolean(result.paid) } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const accessToken = accessTokenFrom(req)
    const result = body.sessionId
      ? await confirmTrainingCheckout({
        accessToken,
        sessionId: body.sessionId,
        token: body.token,
        registrationId: body.registrationId,
        trainingId: body.trainingId
      })
      : body.payAll
        ? await createTrainingPayAllCheckout({
          accessToken,
          trainingId: body.trainingId,
          playerId: body.playerId,
          origin: requestOrigin(req)
        })
        : await createTrainingCheckout({
          accessToken,
          registrationId: body.registrationId,
          token: body.token,
          origin: requestOrigin(req)
        })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Training checkout error:', error)
    res.status(500).json({ error: 'Could not start checkout.' })
  }
}
