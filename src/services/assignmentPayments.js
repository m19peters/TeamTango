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

export const formatMoney = (amount) => {
  if (amount == null || amount === '') return 'None'
  const value = Number(amount)
  if (!Number.isFinite(value) || value <= 0) return 'None'
  return `$${value.toFixed(2).replace(/\.00$/, '')}`
}

export const formatCents = (cents, currency = 'usd') => {
  const amount = Number(cents || 0) / 100
  try {
    return new Intl.NumberFormat(undefined, { style: 'currency', currency: String(currency).toUpperCase() }).format(amount)
  } catch {
    return `$${amount.toFixed(2)}`
  }
}

export function loadTeamPayments(teamId) {
  return postJson('/api/stripe/assignment-payments', { teamId })
}

export function loadTournamentPayments(tournamentId, teamId) {
  return postJson('/api/stripe/assignment-payments', { tournamentId, teamId })
}

export function startTeamCheckout({ paymentId, token }) {
  return postJson('/api/team-checkout', { paymentId, token })
}

export function confirmTeamCheckout({ sessionId, token, paymentId }) {
  return postJson('/api/team-checkout', { sessionId, token, paymentId })
}

export function startTournamentCheckout({ paymentId, token }) {
  return postJson('/api/tournament-checkout', { paymentId, token })
}

export function confirmTournamentCheckout({ sessionId, token, paymentId }) {
  return postJson('/api/tournament-checkout', { sessionId, token, paymentId })
}

export function refundTeamPayment(paymentId) {
  return postJson('/api/team-refund', { paymentId, directorOnly: true })
}

export function refundTournamentPayment(paymentId) {
  return postJson('/api/tournament-refund', { paymentId, directorOnly: true })
}

export function refundWithdrawnTournamentTeam({ tournamentId, teamId }) {
  return postJson('/api/tournament-refund', { tournamentId, teamId, directorOnly: false })
}

export async function saveTeamDues(teamId, amount) {
  const parsed = amount === '' || amount == null ? null : Number(amount)
  const { data, error } = await supabase.rpc('save_team_dues', {
    p_team_id: teamId,
    p_amount: Number.isFinite(parsed) ? parsed : null
  })
  if (error) throw error
  return data
}

export async function loadTeamDues(teamId) {
  const { data, error } = await supabase.rpc('get_team_dues', { p_team_id: teamId })
  if (error) throw error
  const row = Array.isArray(data) ? data[0] : data
  return row?.amount_due ?? null
}

export async function isTeamDirector(teamId) {
  const { data, error } = await supabase.rpc('is_team_director', { team_uuid: teamId })
  if (error) return false
  return Boolean(data)
}

export async function saveTournamentPaymentSetup(tournamentId, { depositAmount, fullAmount, balanceDueDate }) {
  const deposit = depositAmount === '' || depositAmount == null ? null : Number(depositAmount)
  const full = fullAmount === '' || fullAmount == null ? null : Number(fullAmount)
  const { data, error } = await supabase.rpc('save_tournament_payment_setup', {
    p_tournament_id: tournamentId,
    p_deposit_amount: Number.isFinite(deposit) ? deposit : null,
    p_full_amount: Number.isFinite(full) ? full : null,
    p_balance_due_date: balanceDueDate || null
  })
  if (error) throw error
  return data
}

export async function isTournamentDirector(tournamentId) {
  const { data, error } = await supabase.rpc('is_tournament_director', { tournament_uuid: tournamentId })
  if (error) return false
  return Boolean(data)
}

export async function teamPayLinkFor(paymentId) {
  const { data, error } = await supabase.rpc('ensure_team_player_pay_token', { p_payment_id: paymentId })
  if (error || !data) return null
  return `${window.location.origin}/team/pay/${data}`
}

export async function tournamentPayLinkFor(paymentId) {
  const { data, error } = await supabase.rpc('ensure_tournament_pay_token', { p_payment_id: paymentId })
  if (error || !data) return null
  return `${window.location.origin}/tournament/pay/${data}`
}

export async function loadTeamPayOffer(token) {
  const { data, error } = await supabase.rpc('get_team_player_pay_offer', { p_token: token })
  if (error) throw error
  return Array.isArray(data) ? data[0] : data
}

export async function loadTournamentPayOffer(token) {
  const { data, error } = await supabase.rpc('get_tournament_pay_offer', { p_token: token })
  if (error) throw error
  return Array.isArray(data) ? data[0] : data
}

export async function loadTeamCheckoutStatus(teamId) {
  const { data, error } = await supabase.rpc('get_team_checkout_status', { p_team_id: teamId })
  if (error) return { chargesEnabled: false, connected: false }
  const row = Array.isArray(data) ? data[0] : data
  return {
    chargesEnabled: Boolean(row?.charges_enabled),
    connected: Boolean(row?.connected)
  }
}

export async function loadTournamentCheckoutStatus(tournamentId) {
  const { data, error } = await supabase.rpc('get_tournament_checkout_status', { p_tournament_id: tournamentId })
  if (error) return { chargesEnabled: false, connected: false }
  const row = Array.isArray(data) ? data[0] : data
  return {
    chargesEnabled: Boolean(row?.charges_enabled),
    connected: Boolean(row?.connected)
  }
}
