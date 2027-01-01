import { supabase } from '../config/supabase.js'

async function authHeaders() {
  const { data, error } = await supabase.auth.getSession()
  const token = data.session?.access_token
  if (error || !token) {
    const failure = new Error('Sign in to continue.')
    failure.status = 401
    throw failure
  }
  return {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${token}`
  }
}

async function postJson(path, body) {
  const response = await fetch(path, {
    method: 'POST',
    headers: await authHeaders(),
    body: JSON.stringify(body)
  })
  const payload = await response.json().catch(() => ({}))
  if (!response.ok) {
    const failure = new Error(payload.error || 'Request failed.')
    failure.status = response.status
    throw failure
  }
  return payload
}

export const eventNeedsPayment = (event) => event?.cost != null && Number(event.cost) > 0

export const formatCost = (cost) => {
  if (cost == null || cost === '') return 'Free'
  const amount = Number(cost)
  if (!Number.isFinite(amount) || amount <= 0) return 'Free'
  return `$${amount.toFixed(2).replace(/\.00$/, '')}`
}

export const paymentLabel = (row, event) => {
  const cost = event?.cost ?? row?.event?.cost
  if (!eventNeedsPayment({ cost }) && !(row?.amount_cents > 0)) return ''
  if (row?.status === 'waitlisted') return 'Unpaid'
  if (row?.payment_status === 'paid') return 'Paid'
  if (row?.payment_status === 'refunded') return 'Refunded'
  return 'Unpaid'
}

export async function loadCheckoutStatus(trainingId) {
  const { data, error } = await supabase.rpc('get_training_checkout_status', { p_training_id: trainingId })
  if (error) return { chargesEnabled: false, connected: false, detailsSubmitted: false }
  const row = Array.isArray(data) ? data[0] : data
  return {
    chargesEnabled: Boolean(row?.charges_enabled),
    connected: Boolean(row?.connected),
    detailsSubmitted: Boolean(row?.details_submitted)
  }
}

export function startConnect(country) {
  return postJson('/api/stripe/connect', { country })
}

export function refreshConnect() {
  return postJson('/api/stripe/status', {})
}

export function loadTrainerPayments(trainingId) {
  return postJson('/api/stripe/payments', { trainingId })
}

export function openTrainerDashboard(trainingId) {
  return postJson('/api/stripe/dashboard', { trainingId })
}

export function openOwnDashboard() {
  return postJson('/api/stripe/dashboard', {})
}

export function startCheckout({ registrationId, token, payAll = false, trainingId, playerId }) {
  return postJson('/api/training-checkout', { registrationId, token, payAll: Boolean(payAll), trainingId, playerId })
}

export function confirmCheckout({ sessionId, token, registrationId, trainingId }) {
  return postJson('/api/training-checkout', { sessionId, token, registrationId, trainingId })
}

export function refundSignup({ eventId, playerId, headOnly = false }) {
  return postJson('/api/training-refund', { eventId, playerId, headOnly })
}

export async function payLinkFor(registrationId) {
  const { data, error } = await supabase.rpc('ensure_training_pay_token', { p_registration_id: registrationId })
  if (error || !data) return null
  return `${window.location.origin}/training/pay/${data}`
}

export async function loadPayOffer(token) {
  const { data, error } = await supabase.rpc('get_training_pay_offer', { p_token: token })
  if (error) throw error
  return Array.isArray(data) ? data[0] : data
}
