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

export async function loadCheckoutAccount(admin, trainingId) {
  const { data } = await admin
    .from('training_stripe_accounts')
    .select('training_id, stripe_account_id, charges_enabled, details_submitted')
    .eq('training_id', trainingId)
    .maybeSingle()
  return data
}

export async function refreshConnectAccount(stripe, admin, trainingId, accountId) {
  const account = await stripe.accounts.retrieve(accountId)
  const row = {
    training_id: trainingId,
    stripe_account_id: account.id,
    charges_enabled: Boolean(account.charges_enabled),
    details_submitted: Boolean(account.details_submitted),
    updated_at: new Date().toISOString()
  }
  const { error } = await admin.from('training_stripe_accounts').upsert(row)
  if (error) throw error
  return row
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
    .maybeSingle()
  if (error) throw error
  return data
}

export async function confirmCheckoutSession(stripe, admin, { sessionId, accountId }) {
  const session = await stripe.checkout.sessions.retrieve(sessionId, {}, { stripeAccount: accountId })
  const registrationId = session.metadata?.registration_id
  if (!registrationId) return { paid: false }
  if (session.payment_status === 'paid') {
    await markRegistrationPaid(admin, {
      registrationId,
      sessionId: session.id,
      paymentIntentId: typeof session.payment_intent === 'string' ? session.payment_intent : session.payment_intent?.id
    })
    return { paid: true, registrationId }
  }
  return { paid: false, registrationId }
}
