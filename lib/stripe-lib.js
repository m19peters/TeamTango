import Stripe from 'stripe'
import { createClient } from '@supabase/supabase-js'

export function normalizeSupabaseUrl(rawUrl) {
  if (!rawUrl) return ''
  return rawUrl.replace(/\/+$/, '').replace(/\/rest\/v1$/, '')
}

export async function readRawBody(req) {
  if (typeof req.body === 'string') return Buffer.from(req.body)
  if (Buffer.isBuffer(req.body)) return req.body
  const chunks = []
  for await (const chunk of req) chunks.push(chunk)
  return Buffer.concat(chunks)
}

export async function readJsonBody(req) {
  if (req.body && typeof req.body === 'object' && !Buffer.isBuffer(req.body)) return req.body
  const raw = (await readRawBody(req)).toString('utf8')
  return raw ? JSON.parse(raw) : {}
}

export function accessTokenFrom(req) {
  const header = req.headers.authorization || req.headers.Authorization || ''
  return header.startsWith('Bearer ') ? header.slice(7) : ''
}

export function requestOrigin(req) {
  const origin = req.headers.origin
  if (origin) return origin.replace(/\/+$/, '')
  const host = req.headers['x-forwarded-host'] || req.headers.host
  const proto = req.headers['x-forwarded-proto'] || (host?.includes('localhost') ? 'http' : 'https')
  return host ? `${proto}://${host}` : 'https://myteamtango.com'
}

function supabaseConfig() {
  const supabaseUrl = normalizeSupabaseUrl(process.env.VITE_SUPABASE_URL || process.env.SUPABASE_URL || '')
  const supabaseAnonKey = process.env.VITE_SUPABASE_ANON_KEY || process.env.SUPABASE_ANON_KEY || ''
  const serviceRole = process.env.SUPABASE_SERVICE_ROLE_KEY || ''
  return { supabaseUrl, supabaseAnonKey, serviceRole }
}

export function userClient(accessToken) {
  const { supabaseUrl, supabaseAnonKey } = supabaseConfig()
  if (!supabaseUrl || !supabaseAnonKey) return null
  return createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: accessToken ? { Authorization: `Bearer ${accessToken}` } : {} }
  })
}

export function adminClient() {
  const { supabaseUrl, serviceRole } = supabaseConfig()
  if (!supabaseUrl || !serviceRole) return null
  return createClient(supabaseUrl, serviceRole, {
    auth: { persistSession: false, autoRefreshToken: false }
  })
}

export async function requireUser(accessToken) {
  const { supabaseUrl, supabaseAnonKey } = supabaseConfig()
  if (!supabaseUrl || !supabaseAnonKey) {
    return { error: { status: 503, body: { error: 'Sign-in check is not configured.' } } }
  }
  if (!accessToken) {
    return { error: { status: 401, body: { error: 'Sign in to continue.' } } }
  }
  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  })
  const { data, error } = await supabase.auth.getUser(accessToken)
  if (error || !data?.user) {
    return { error: { status: 401, body: { error: 'Sign in to continue.' } } }
  }
  return { user: data.user, accessToken }
}

export function stripeConfigured() {
  const key = process.env.STRIPE_SECRET_KEY?.trim() || ''
  if (!key) return { ok: false, error: 'Stripe is not configured.', status: 503 }
  if (!key.startsWith('sk_test_') && !key.startsWith('rk_test_')) {
    return { ok: false, error: 'Stripe test mode is required.', status: 503 }
  }
  return { ok: true, key }
}

export function getStripe() {
  const configured = stripeConfigured()
  if (!configured.ok) return configured
  return { ok: true, stripe: new Stripe(configured.key) }
}

export function publicStripeError(error, fallback) {
  const message = error?.raw?.message || error?.message
  if (typeof message === 'string' && message.trim()) return message.trim()
  return fallback
}

export function needsPayment(cost) {
  return cost != null && Number(cost) > 0
}

export function amountCents(cost, stored) {
  if (stored != null && Number(stored) > 0) return Number(stored)
  if (!needsPayment(cost)) return 0
  return Math.round(Number(cost) * 100)
}

export async function loadUserStripeAccount(admin, userId) {
  if (!userId) return null
  const { data } = await admin
    .from('user_stripe_accounts')
    .select('user_id, stripe_account_id, charges_enabled, details_submitted')
    .eq('user_id', userId)
    .maybeSingle()
  return data
}

export async function loadUserStripeAccountByStripeId(admin, accountId) {
  if (!accountId) return null
  const { data } = await admin
    .from('user_stripe_accounts')
    .select('user_id, stripe_account_id, charges_enabled, details_submitted')
    .eq('stripe_account_id', accountId)
    .maybeSingle()
  return data
}

async function loadHeadTrainerAccount(admin, trainingId) {
  const { data: heads } = await admin
    .from('training_staff')
    .select('user_id, created_at')
    .eq('training_id', trainingId)
    .eq('role', 'head_trainer')
    .order('created_at', { ascending: true })
  const userIds = (heads || []).map(row => row.user_id).filter(Boolean)
  if (!userIds.length) return null
  const { data: accounts } = await admin
    .from('user_stripe_accounts')
    .select('user_id, stripe_account_id, charges_enabled, details_submitted')
    .in('user_id', userIds)
  const byUser = Object.fromEntries((accounts || []).map(row => [row.user_id, row]))
  const connected = userIds.map(id => byUser[id]).filter(Boolean)
  return connected.find(row => row.charges_enabled) || connected[0] || null
}

async function loadDirectorAccount(admin, { staffTable, idColumn, id, role }) {
  const { data: directors } = await admin
    .from(staffTable)
    .select('user_id, created_at')
    .eq(idColumn, id)
    .eq('role', role)
    .order('created_at', { ascending: true })
  const userIds = (directors || []).map(row => row.user_id).filter(Boolean)
  if (!userIds.length) return null
  const { data: accounts } = await admin
    .from('user_stripe_accounts')
    .select('user_id, stripe_account_id, charges_enabled, details_submitted')
    .in('user_id', userIds)
  const byUser = Object.fromEntries((accounts || []).map(row => [row.user_id, row]))
  const connected = userIds.map(userId => byUser[userId]).filter(Boolean)
  return connected.find(row => row.charges_enabled) || connected[0] || null
}

export async function loadTeamCheckoutAccount(admin, teamId) {
  const account = await loadDirectorAccount(admin, {
    staffTable: 'team_staff',
    idColumn: 'team_id',
    id: teamId,
    role: 'director'
  })
  if (!account) return null
  return { team_id: teamId, ...account }
}

export async function loadTournamentCheckoutAccount(admin, tournamentId) {
  const account = await loadDirectorAccount(admin, {
    staffTable: 'tournament_staff',
    idColumn: 'tournament_id',
    id: tournamentId,
    role: 'director'
  })
  if (account) return { tournament_id: tournamentId, ...account }
  const { data: tournament } = await admin
    .from('tournaments')
    .select('user_id')
    .eq('id', tournamentId)
    .maybeSingle()
  const owner = await loadUserStripeAccount(admin, tournament?.user_id)
  if (!owner) return null
  return { tournament_id: tournamentId, ...owner }
}

export async function loadCheckoutAccount(admin, trainingId) {
  const { data: trainingAccount } = await admin
    .from('training_stripe_accounts')
    .select('training_id, stripe_account_id, charges_enabled, details_submitted')
    .eq('training_id', trainingId)
    .maybeSingle()
  if (trainingAccount) return trainingAccount
  const headAccount = await loadHeadTrainerAccount(admin, trainingId)
  if (!headAccount) return null
  return {
    training_id: trainingId,
    user_id: headAccount.user_id,
    stripe_account_id: headAccount.stripe_account_id,
    charges_enabled: headAccount.charges_enabled,
    details_submitted: headAccount.details_submitted
  }
}

export async function findAdoptableTrainingAccount(admin, userId) {
  const { data: heads } = await admin
    .from('training_staff')
    .select('training_id')
    .eq('user_id', userId)
    .eq('role', 'head_trainer')
  const trainingIds = (heads || []).map(row => row.training_id).filter(Boolean)
  if (!trainingIds.length) return null
  const { data: accounts } = await admin
    .from('training_stripe_accounts')
    .select('training_id, stripe_account_id, charges_enabled, details_submitted, updated_at')
    .in('training_id', trainingIds)
  const rows = accounts || []
  rows.sort((left, right) => {
    if (Boolean(right.charges_enabled) !== Boolean(left.charges_enabled)) {
      return Number(Boolean(right.charges_enabled)) - Number(Boolean(left.charges_enabled))
    }
    return String(right.updated_at || '').localeCompare(String(left.updated_at || ''))
  })
  return rows[0] || null
}

export async function refreshConnectAccount(stripe, admin, accountId, { userId } = {}) {
  const account = await stripe.accounts.retrieve(accountId)
  const flags = {
    stripe_account_id: account.id,
    charges_enabled: Boolean(account.charges_enabled),
    details_submitted: Boolean(account.details_submitted),
    updated_at: new Date().toISOString()
  }

  if (userId) {
    const { error } = await admin.from('user_stripe_accounts').upsert({
      user_id: userId,
      ...flags
    })
    if (error) throw error
  } else {
    const { error } = await admin
      .from('user_stripe_accounts')
      .update(flags)
      .eq('stripe_account_id', account.id)
    if (error) throw error
  }

  const { error: trainingError } = await admin
    .from('training_stripe_accounts')
    .update({
      charges_enabled: flags.charges_enabled,
      details_submitted: flags.details_submitted,
      updated_at: flags.updated_at
    })
    .eq('stripe_account_id', account.id)
  if (trainingError) throw trainingError

  const stored = userId
    ? await loadUserStripeAccount(admin, userId)
    : await loadUserStripeAccountByStripeId(admin, account.id)
  return stored || flags
}

export async function markRegistrationPaid(admin, { registrationId, sessionId, paymentIntentId }) {
  const { data: current } = await admin
    .from('training_registrations')
    .select('id, status, payment_status, stripe_checkout_session_id, stripe_payment_intent_id')
    .eq('id', registrationId)
    .maybeSingle()
  if (!current || current.status !== 'registered') return current
  if (current.payment_status === 'paid') return current
  const patch = {
    payment_status: 'paid',
    stripe_payment_intent_id: paymentIntentId || current.stripe_payment_intent_id || null,
    updated_at: new Date().toISOString()
  }
  if (sessionId) patch.stripe_checkout_session_id = sessionId
  const { data, error } = await admin
    .from('training_registrations')
    .update(patch)
    .eq('id', registrationId)
    .eq('status', 'registered')
    .select('id, payment_status')
    .maybeSingle()
  if (error) throw error
  return data
}

export async function markRegistrationRefunded(admin, { paymentIntentId, refundId }) {
  if (!paymentIntentId) return null
  const { data, error } = await admin
    .from('training_registrations')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refundId || null,
      updated_at: new Date().toISOString()
    })
    .eq('stripe_payment_intent_id', paymentIntentId)
    .eq('payment_status', 'paid')
    .select('id, payment_status')
  if (error) throw error
  return data
}

async function stopTeamPlanCharges(stripe, accountId, payment) {
  if (!stripe || !accountId || !payment?.stripe_subscription_id) return
  try {
    await stripe.subscriptions.cancel(payment.stripe_subscription_id, {}, { stripeAccount: accountId })
  } catch (error) {
    const message = error?.raw?.message || error?.message || ''
    if (!/no such subscription|canceled/i.test(message)) throw error
  }
}

export async function markTeamPlayerPaid(admin, { paymentId, sessionId, paymentIntentId, stripe, accountId }) {
  const { data: current } = await admin
    .from('team_player_payments')
    .select('id, team_id, player_id, payment_status, stripe_checkout_session_id, stripe_payment_intent_id, stripe_subscription_id, plan_status, amount_cents')
    .eq('id', paymentId)
    .maybeSingle()
  if (!current) return current
  const { data: roster } = await admin
    .from('team_roster')
    .select('id')
    .eq('team_id', current.team_id)
    .eq('player_id', current.player_id)
    .maybeSingle()
  if (!roster) return current
  if (current.payment_status === 'paid') {
    await stopTeamPlanCharges(stripe, accountId, current)
    if (current.plan_status === 'active' || current.plan_status === 'past_due') {
      const { error: planError } = await admin
        .from('team_player_payments')
        .update({ plan_status: 'complete', updated_at: new Date().toISOString() })
        .eq('id', paymentId)
        .in('plan_status', ['active', 'past_due'])
      if (planError) throw planError
    }
    return current
  }
  const planWasOpen = current.plan_status === 'active' || current.plan_status === 'past_due'
  const patch = {
    payment_status: 'paid',
    collected_cents: Number(current.amount_cents) || 0,
    stripe_payment_intent_id: paymentIntentId || current.stripe_payment_intent_id || null,
    updated_at: new Date().toISOString()
  }
  if (planWasOpen) patch.plan_status = 'complete'
  if (sessionId) patch.stripe_checkout_session_id = sessionId
  const { data, error } = await admin
    .from('team_player_payments')
    .update(patch)
    .eq('id', paymentId)
    .eq('payment_status', 'unpaid')
    .select('id, payment_status, plan_status, stripe_subscription_id')
    .maybeSingle()
  if (error) throw error
  if (!data) {
    const { data: latest } = await admin
      .from('team_player_payments')
      .select('id, payment_status, plan_status, stripe_subscription_id')
      .eq('id', paymentId)
      .maybeSingle()
    if (latest?.payment_status === 'paid') {
      await stopTeamPlanCharges(stripe, accountId, { ...current, ...latest })
    }
    return latest
  }
  if (planWasOpen) await stopTeamPlanCharges(stripe, accountId, current)
  return data
}

export async function markTournamentPaymentPaid(admin, { paymentId, sessionId, paymentIntentId }) {
  const { data: current } = await admin
    .from('tournament_payments')
    .select('id, payment_status, stripe_checkout_session_id, stripe_payment_intent_id, registration_id')
    .eq('id', paymentId)
    .maybeSingle()
  if (!current) return current
  const { data: registration } = await admin
    .from('tournament_registrations')
    .select('id, status')
    .eq('id', current.registration_id)
    .maybeSingle()
  if (!registration || registration.status !== 'registered') return current
  if (current.payment_status === 'paid') return current
  const patch = {
    payment_status: 'paid',
    stripe_payment_intent_id: paymentIntentId || current.stripe_payment_intent_id || null,
    updated_at: new Date().toISOString()
  }
  if (sessionId) patch.stripe_checkout_session_id = sessionId
  const { data, error } = await admin
    .from('tournament_payments')
    .update(patch)
    .eq('id', paymentId)
    .select('id, payment_status')
    .maybeSingle()
  if (error) throw error
  return data
}

export async function markTeamPlayerRefunded(admin, { paymentIntentId, refundId }) {
  if (!paymentIntentId) return null
  const { data, error } = await admin
    .from('team_player_payments')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refundId || null,
      updated_at: new Date().toISOString()
    })
    .eq('stripe_payment_intent_id', paymentIntentId)
    .eq('payment_status', 'paid')
    .select('id, payment_status')
  if (error) throw error
  return data
}

export async function markTournamentPaymentRefunded(admin, { paymentIntentId, refundId }) {
  if (!paymentIntentId) return null
  const { data, error } = await admin
    .from('tournament_payments')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refundId || null,
      updated_at: new Date().toISOString()
    })
    .eq('stripe_payment_intent_id', paymentIntentId)
    .eq('payment_status', 'paid')
    .select('id, payment_status')
  if (error) throw error
  return data
}

export function payAllIds(value) {
  return String(value || '').split(',').map(item => item.trim()).filter(Boolean)
}

export async function paidRowsForIntent(admin, table, paymentIntentId) {
  if (!paymentIntentId) return []
  const { data, error } = await admin
    .from(table)
    .select('id')
    .eq('stripe_payment_intent_id', paymentIntentId)
    .eq('payment_status', 'paid')
  if (error) throw error
  return data || []
}

export async function refundConnectedCharge(stripe, accountId, { paymentIntentId, amountCents, paidSiblingCount }) {
  const params = { payment_intent: paymentIntentId }
  if (Number(paidSiblingCount) > 1 && Number(amountCents) > 0) {
    params.amount = Number(amountCents)
  }
  return stripe.refunds.create(params, { stripeAccount: accountId })
}

export function invoiceSubscriptionId(invoice) {
  const direct = invoice?.subscription
  if (typeof direct === 'string' && direct) return direct
  if (direct?.id) return direct.id
  const nested = invoice?.parent?.subscription_details?.subscription
  if (typeof nested === 'string' && nested) return nested
  if (nested?.id) return nested.id
  return null
}

export function invoicePaymentIntentId(invoice) {
  const direct = invoice?.payment_intent
  if (typeof direct === 'string' && direct) return direct
  if (direct?.id) return direct.id
  const payments = invoice?.payments?.data || []
  for (const row of payments) {
    const intent = row?.payment?.payment_intent
    if (typeof intent === 'string' && intent) return intent
    if (intent?.id) return intent.id
  }
  return null
}

async function loadInvoiceForRecording(stripe, accountId, invoice) {
  if (!invoice?.id) return invoice
  if (invoiceSubscriptionId(invoice) && invoicePaymentIntentId(invoice)) return invoice
  try {
    return await stripe.invoices.retrieve(invoice.id, { expand: ['payments'] }, { stripeAccount: accountId })
  } catch {
    return invoice
  }
}

export function installmentSplit(amountCents, count) {
  const total = Math.max(Number(amountCents) || 0, 0)
  const payments = Number(count) || 0
  if (payments < 2 || total < 50) return null
  const monthly = Math.floor(total / payments)
  const last = total - monthly * (payments - 1)
  if (monthly < 50 || last < 50) return null
  return { monthly, last, count: payments }
}

export function teamPaymentMetadata(payment) {
  return {
    kind: 'team',
    payment_id: payment.id,
    team_id: payment.team_id,
    item_id: payment.item_id || '',
    player_id: payment.player_id,
    event_id: payment.team_id
  }
}

async function tagPaymentIntent(stripe, accountId, paymentIntentId, metadata) {
  if (!paymentIntentId) return
  try {
    await stripe.paymentIntents.update(paymentIntentId, { metadata }, { stripeAccount: accountId })
  } catch {
    // Tagging is best-effort so a missing intent does not block recording the charge.
  }
}

export async function recordTeamInstallmentInvoice(stripe, admin, {
  accountId,
  invoice,
  payment
}) {
  if (!invoice?.id || !payment?.id) return payment
  if (payment.payment_status === 'paid') return payment
  if (invoice.status && invoice.status !== 'paid') return payment

  const paymentIntentId = invoicePaymentIntentId(invoice)
  const amountCents = Number(invoice.amount_paid || invoice.amount_due || 0)
  const { error: insertError } = await admin
    .from('team_player_installment_charges')
    .upsert({
      payment_id: payment.id,
      stripe_invoice_id: invoice.id,
      stripe_payment_intent_id: paymentIntentId,
      amount_cents: amountCents
    }, { onConflict: 'stripe_invoice_id' })
  if (insertError) throw insertError

  await tagPaymentIntent(stripe, accountId, paymentIntentId, {
    ...teamPaymentMetadata(payment),
    installments: '1'
  })

  const { data: charges } = await admin
    .from('team_player_installment_charges')
    .select('amount_cents')
    .eq('payment_id', payment.id)
  const paidCount = (charges || []).length
  const collected = (charges || []).reduce((sum, row) => sum + (Number(row.amount_cents) || 0), 0)
  const count = Number(payment.installment_count) || 0
  const complete = count >= 2 && paidCount >= count
  const patch = {
    installments_paid: paidCount,
    collected_cents: collected,
    stripe_payment_intent_id: paymentIntentId || payment.stripe_payment_intent_id || null,
    plan_status: complete ? 'complete' : (payment.plan_status === 'cancelled' ? 'cancelled' : 'active'),
    updated_at: new Date().toISOString()
  }
  if (complete) {
    patch.payment_status = 'paid'
  }
  const { data: saved, error } = await admin
    .from('team_player_payments')
    .update(patch)
    .eq('id', payment.id)
    .select('*')
    .maybeSingle()
  if (error) throw error

  if (complete && payment.stripe_subscription_id) {
    try {
      await stripe.subscriptions.cancel(payment.stripe_subscription_id, {}, { stripeAccount: accountId })
    } catch {
      // Already cancelled after the last payment.
    }
  } else if (!complete && paidCount === count - 1 && payment.stripe_subscription_id && payment.stripe_customer_id) {
    const remaining = Math.max((Number(payment.amount_cents) || 0) - collected, 0)
    const monthly = Number(payment.installment_amount_cents) || 0
    const extra = remaining - monthly
    if (extra > 0) {
      try {
        await stripe.invoiceItems.create({
          customer: payment.stripe_customer_id,
          subscription: payment.stripe_subscription_id,
          amount: extra,
          currency: 'usd',
          description: 'Last installment remainder'
        }, { stripeAccount: accountId, idempotencyKey: `team-installment-remainder-${payment.id}` })
      } catch {
        // The last invoice still charges the monthly amount if the remainder item cannot be added.
      }
    }
  }
  return saved || payment
}

export async function markTeamInstallmentFailed(admin, { subscriptionId }) {
  if (!subscriptionId) return null
  const { data, error } = await admin
    .from('team_player_payments')
    .update({
      plan_status: 'past_due',
      payment_status: 'unpaid',
      updated_at: new Date().toISOString()
    })
    .eq('stripe_subscription_id', subscriptionId)
    .in('plan_status', ['active', 'past_due'])
    .neq('payment_status', 'paid')
    .select('id, payment_status, plan_status')
    .maybeSingle()
  if (error) throw error
  return data
}

export async function confirmTeamInstallmentCheckout(stripe, admin, { session, accountId }) {
  const paymentId = session.metadata?.payment_id
  if (!paymentId) return { paid: false }
  const subscriptionId = typeof session.subscription === 'string' ? session.subscription : session.subscription?.id
  const customerId = typeof session.customer === 'string' ? session.customer : session.customer?.id
  const { data: payment } = await admin
    .from('team_player_payments')
    .select('*')
    .eq('id', paymentId)
    .maybeSingle()
  if (!payment) return { paid: false, paymentId }

  const patch = {
    stripe_checkout_session_id: session.id,
    stripe_subscription_id: subscriptionId || payment.stripe_subscription_id || null,
    stripe_customer_id: customerId || payment.stripe_customer_id || null,
    plan_status: payment.payment_status === 'paid' ? 'complete' : 'active',
    updated_at: new Date().toISOString()
  }
  await admin.from('team_player_payments').update(patch).eq('id', paymentId)

  if (subscriptionId) {
    try {
      await stripe.subscriptions.update(subscriptionId, {
        metadata: {
          ...teamPaymentMetadata(payment),
          installments: '1'
        }
      }, { stripeAccount: accountId })
    } catch {
      // Metadata can already be present from Checkout.
    }
  }

  const invoiceId = typeof session.invoice === 'string' ? session.invoice : session.invoice?.id
  if (invoiceId) {
    const invoice = await loadInvoiceForRecording(stripe, accountId, { id: invoiceId })
    const saved = await recordTeamInstallmentInvoice(stripe, admin, {
      accountId,
      invoice,
      payment: { ...payment, ...patch }
    })
    return { paid: saved?.payment_status === 'paid', paymentId, started: true }
  }
  return { paid: false, paymentId, started: true }
}

export async function handleTeamInstallmentInvoice(stripe, admin, { invoice, accountId, failed = false }) {
  invoice = await loadInvoiceForRecording(stripe, accountId, invoice)
  const subscriptionId = invoiceSubscriptionId(invoice)
  if (!subscriptionId) return null
  const { data: payment } = await admin
    .from('team_player_payments')
    .select('*')
    .eq('stripe_subscription_id', subscriptionId)
    .maybeSingle()
  if (!payment) {
    const subscription = await stripe.subscriptions.retrieve(subscriptionId, {}, { stripeAccount: accountId })
    const paymentId = subscription.metadata?.payment_id
    if (!paymentId || subscription.metadata?.installments !== '1') return null
    const { data: byId } = await admin.from('team_player_payments').select('*').eq('id', paymentId).maybeSingle()
    if (!byId) return null
    if (failed) return markTeamInstallmentFailed(admin, { subscriptionId })
    return recordTeamInstallmentInvoice(stripe, admin, { accountId, invoice, payment: { ...byId, stripe_subscription_id: subscriptionId } })
  }
  if (failed) return markTeamInstallmentFailed(admin, { subscriptionId })
  return recordTeamInstallmentInvoice(stripe, admin, { accountId, invoice, payment })
}

async function confirmPayAllSession(admin, session, paymentIntentId, stripe, accountId) {
  const kind = session.metadata?.kind
  const paid = session.payment_status === 'paid'
  if (kind === 'team') {
    const ids = new Set(payAllIds(session.metadata?.payment_ids))
    const { data: stamped } = await admin
      .from('team_player_payments')
      .select('id')
      .eq('stripe_checkout_session_id', session.id)
    for (const row of stamped || []) ids.add(row.id)
    if (paid) {
      for (const paymentId of ids) {
        await markTeamPlayerPaid(admin, { paymentId, sessionId: session.id, paymentIntentId, stripe, accountId })
      }
    }
    return { paid, paymentId: session.metadata?.payment_id || [...ids][0] || null, payAll: true }
  }
  if (kind === 'tournament') {
    const ids = new Set(payAllIds(session.metadata?.payment_ids))
    const { data: stamped } = await admin
      .from('tournament_payments')
      .select('id')
      .eq('stripe_checkout_session_id', session.id)
    for (const row of stamped || []) ids.add(row.id)
    if (paid) {
      for (const paymentId of ids) {
        await markTournamentPaymentPaid(admin, { paymentId, sessionId: session.id, paymentIntentId })
      }
    }
    return { paid, paymentId: session.metadata?.payment_id || [...ids][0] || null, payAll: true }
  }
  const ids = new Set(payAllIds(session.metadata?.registration_ids))
  const { data: stamped } = await admin
    .from('training_registrations')
    .select('id')
    .eq('stripe_checkout_session_id', session.id)
  for (const row of stamped || []) ids.add(row.id)
  if (paid) {
    for (const registrationId of ids) {
      await markRegistrationPaid(admin, {
        registrationId,
        sessionId: session.id,
        paymentIntentId
      })
    }
  }
  return { paid, registrationId: session.metadata?.registration_id || [...ids][0] || null, payAll: true }
}

export async function confirmCheckoutSession(stripe, admin, { sessionId, accountId }) {
  const session = await stripe.checkout.sessions.retrieve(sessionId, {}, { stripeAccount: accountId })
  const paymentIntentId = typeof session.payment_intent === 'string' ? session.payment_intent : session.payment_intent?.id
  const kind = session.metadata?.kind
  if (session.metadata?.pay_all === '1') {
    return confirmPayAllSession(admin, session, paymentIntentId, stripe, accountId)
  }
  if (kind === 'team') {
    const paymentId = session.metadata?.payment_id
    if (!paymentId) return { paid: false }
    if (session.metadata?.installments === '1' || session.mode === 'subscription') {
      return confirmTeamInstallmentCheckout(stripe, admin, { session, accountId })
    }
    if (session.payment_status === 'paid') {
      await markTeamPlayerPaid(admin, { paymentId, sessionId: session.id, paymentIntentId, stripe, accountId })
      return { paid: true, paymentId }
    }
    return { paid: false, paymentId }
  }
  if (kind === 'tournament') {
    const paymentId = session.metadata?.payment_id
    if (!paymentId) return { paid: false }
    if (session.payment_status === 'paid') {
      await markTournamentPaymentPaid(admin, { paymentId, sessionId: session.id, paymentIntentId })
      return { paid: true, paymentId }
    }
    return { paid: false, paymentId }
  }
  const registrationId = session.metadata?.registration_id
  if (!registrationId) return { paid: false }
  if (session.payment_status === 'paid') {
    await markRegistrationPaid(admin, {
      registrationId,
      sessionId: session.id,
      paymentIntentId
    })
    return { paid: true, registrationId }
  }
  return { paid: false, registrationId }
}
