import { supabase } from '../config/supabase.js'
import { parseMoney } from '../utils/money.js'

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

export function startTeamCheckout({ paymentId, token, installments = false, payAll = false, teamId, playerId }) {
  return postJson('/api/team-checkout', { paymentId, token, installments: Boolean(installments), payAll: Boolean(payAll), teamId, playerId })
}

export function cancelTeamInstallments(paymentId) {
  return postJson('/api/team-checkout', { paymentId, cancelInstallments: true })
}

export function confirmTeamCheckout({ sessionId, token, paymentId, teamId }) {
  return postJson('/api/team-checkout', { sessionId, token, paymentId, teamId })
}

export function startTournamentCheckout({ paymentId, token, payAll = false, tournamentId, teamId }) {
  return postJson('/api/tournament-checkout', { paymentId, token, payAll: Boolean(payAll), tournamentId, teamId })
}

export function confirmTournamentCheckout({ sessionId, token, paymentId, tournamentId }) {
  return postJson('/api/tournament-checkout', { sessionId, token, paymentId, tournamentId })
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

const parsedAmount = (amount) => {
  const parsed = parseMoney(amount, { allowBlank: true })
  if (parsed.error) throw new Error(parsed.error)
  return parsed.value
}

export function installmentCountValue(count) {
  const value = Number(count)
  if (!Number.isFinite(value) || value < 2) return null
  return Math.min(Math.floor(value), 24)
}

export function monthlyAmount(amount, count) {
  const payments = installmentCountValue(count)
  const value = Number(amount)
  if (!payments || !Number.isFinite(value) || value <= 0) return null
  const monthlyCents = Math.floor(Math.round(value * 100) / payments)
  if (monthlyCents < 50) return null
  return monthlyCents / 100
}

export async function saveTeamPaymentItem(teamId, { itemId, name, usualAmount, installmentCount }) {
  const { data, error } = await supabase.rpc('save_team_payment_item', {
    p_team_id: teamId,
    p_item_id: itemId || null,
    p_name: name,
    p_usual_amount: parsedAmount(usualAmount) ?? 0,
    p_installment_count: installmentCountValue(installmentCount)
  })
  if (error) throw error
  return data
}

export async function deleteTeamPaymentItem(itemId) {
  const { error } = await supabase.rpc('delete_team_payment_item', { p_item_id: itemId })
  if (error) throw error
}

export async function setTeamPlayerItemAmount(itemId, playerId, amount) {
  const { data, error } = await supabase.rpc('set_team_player_item_amount', {
    p_item_id: itemId,
    p_player_id: playerId,
    p_amount: parsedAmount(amount)
  })
  if (error) throw error
  return data
}

export async function setTournamentTeamAmounts(tournamentId, teamId, { depositAmount, fullAmount }) {
  const { data, error } = await supabase.rpc('set_tournament_team_amounts', {
    p_tournament_id: tournamentId,
    p_team_id: teamId,
    p_deposit_amount: parsedAmount(depositAmount),
    p_full_amount: parsedAmount(fullAmount)
  })
  if (error) throw error
  return data
}

export async function setTrainingRegistrationAmount(registrationId, amount) {
  const { data, error } = await supabase.rpc('set_training_registration_amount', {
    p_registration_id: registrationId,
    p_amount: parsedAmount(amount) ?? 0
  })
  if (error) throw error
  return data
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

export async function canPayTournamentTeam(tournamentId, teamId) {
  const { data, error } = await supabase.rpc('can_pay_tournament_team', {
    p_tournament_id: tournamentId,
    p_team_id: teamId
  })
  if (error) return false
  return Boolean(data)
}

export async function canViewTournamentPayLink(tournamentId, teamId) {
  const { data, error } = await supabase.rpc('can_view_tournament_team', {
    p_tournament_id: tournamentId,
    p_team_id: teamId
  })
  if (error) return false
  return Boolean(data)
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
