import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadTeamCheckoutAccount,
  loadTournamentCheckoutAccount,
  publicStripeError,
  readJsonBody,
  refreshConnectAccount,
  requireUser,
  userClient
} from '../../lib/stripe-lib.js'

function playerName(player) {
  return `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Player'
}

async function requireTeamViewer(accessToken, teamId) {
  const auth = await requireUser(accessToken)
  if (auth.error) return auth
  if (!teamId) return { error: { status: 400, body: { error: 'Choose a team.' } } }
  const supabase = userClient(accessToken)
  const { data, error } = await supabase.rpc('can_view_team_dues', { p_team_id: teamId })
  if (error || !data) {
    return { error: { status: 403, body: { error: 'You cannot view those payments.' } } }
  }
  return { ...auth, supabase }
}

async function requireTournamentViewer(accessToken, tournamentId) {
  const auth = await requireUser(accessToken)
  if (auth.error) return auth
  if (!tournamentId) return { error: { status: 400, body: { error: 'Choose a tournament.' } } }
  const supabase = userClient(accessToken)
  const { data: staff } = await supabase.rpc('is_tournament_staff', { tournament_uuid: tournamentId })
  if (staff) return { ...auth, supabase, staff: true }
  const { data: member } = await supabase.rpc('is_registered_tournament_member', { tournament_uuid: tournamentId })
  if (!member) {
    return { error: { status: 403, body: { error: 'You cannot view those payments.' } } }
  }
  return { ...auth, supabase, staff: false }
}

async function refreshAccount(admin, account) {
  const stripeState = getStripe()
  if (!account || !stripeState.ok) return { account, stripeState, stripeError: '' }
  try {
    const refreshed = await refreshConnectAccount(stripeState.stripe, admin, account.stripe_account_id)
    return {
      account: {
        ...account,
        charges_enabled: Boolean(refreshed.charges_enabled),
        details_submitted: Boolean(refreshed.details_submitted)
      },
      stripeState,
      stripeError: ''
    }
  } catch (error) {
    return { account, stripeState, stripeError: publicStripeError(error, 'Could not refresh Stripe.') }
  }
}

export async function loadTeamPaymentStatus({ accessToken, teamId }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireTeamViewer(accessToken, teamId)
  if (auth.error) return auth.error

  const { data: staff } = await auth.supabase.rpc('is_team_staff', { team_uuid: teamId })
  const { data: director } = await auth.supabase.rpc('is_team_director', { team_uuid: teamId })
  const existing = staff ? await loadTeamCheckoutAccount(admin, teamId) : null
  const refreshed = await refreshAccount(admin, existing)

  const { data: itemRows, error: itemError } = await auth.supabase.rpc('list_team_payment_items', { p_team_id: teamId })
  if (itemError) return { status: 400, body: { error: itemError.message } }
  const { data: rows, error } = await auth.supabase.rpc('list_team_player_payments', { p_team_id: teamId })
  if (error) return { status: 400, body: { error: error.message } }
  const { data: links } = await auth.supabase
    .from('player_users')
    .select('player_id')
    .eq('user_id', auth.user.id)
  const linkedPlayerIds = new Set((links || []).map(link => link.player_id))

  const payments = (rows || []).map(row => ({
    id: row.id,
    playerId: row.player_id,
    itemId: row.item_id,
    playerName: playerName({ first_name: row.player_first_name, last_name: row.player_last_name }),
    eventLabel: row.item_name || 'Payment',
    amountCents: Number(row.amount_cents) || 0,
    amountDue: row.amount_due,
    usualAmount: row.usual_amount,
    amountOverride: row.amount_override,
    currency: 'usd',
    status: row.payment_status,
    paidAt: row.payment_status === 'paid' || row.payment_status === 'refunded' ? (row.updated_at || null) : null,
    payToken: row.pay_token,
    onRoster: Boolean(row.on_roster),
    installmentCount: row.installment_count == null ? null : Number(row.installment_count),
    installmentsPaid: Number(row.installments_paid) || 0,
    installmentAmountCents: row.installment_amount_cents == null ? null : Number(row.installment_amount_cents),
    collectedCents: Number(row.collected_cents) || 0,
    planStatus: row.plan_status || null,
    linkedToViewer: linkedPlayerIds.has(row.player_id),
    source: 'item'
  }))

  return {
    status: 200,
    body: {
      configured: refreshed.stripeState.ok,
      connected: Boolean(refreshed.account),
      chargesEnabled: Boolean(refreshed.account?.charges_enabled),
      detailsSubmitted: Boolean(refreshed.account?.details_submitted),
      stripeError: refreshed.stripeError,
      canManageSetup: Boolean(director),
      canRefund: Boolean(director),
      canManageItems: Boolean(director),
      canCancelPlan: Boolean(director),
      items: (itemRows || []).map(item => ({
        id: item.id,
        name: item.name,
        usualAmount: item.usual_amount,
        installmentCount: item.installment_count == null ? null : Number(item.installment_count)
      })),
      payments
    }
  }
}

export async function loadTournamentPaymentStatus({ accessToken, tournamentId, teamId }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireTournamentViewer(accessToken, tournamentId)
  if (auth.error) return auth.error

  const { data: director } = await auth.supabase.rpc('is_tournament_director', { tournament_uuid: tournamentId })
  const existing = auth.staff ? await loadTournamentCheckoutAccount(admin, tournamentId) : null
  const refreshed = await refreshAccount(admin, existing)

  const { data: tournament } = await admin
    .from('tournaments')
    .select('id, name, deposit_amount, full_amount, balance_due_date')
    .eq('id', tournamentId)
    .maybeSingle()

  const { data: rows, error } = await auth.supabase.rpc('list_tournament_payments', {
    p_tournament_id: tournamentId,
    p_team_id: teamId || null
  })
  if (error) return { status: 400, body: { error: error.message } }
  const visible = rows || []
  const { data: overrideRows } = director
    ? await admin.from('tournament_team_amounts').select('team_id, deposit_amount, full_amount').eq('tournament_id', tournamentId)
    : { data: [] }

  const teamIds = [...new Set(visible.map(row => row.team_id).filter(Boolean))]
  const { data: teams } = teamIds.length
    ? await admin.from('teams').select('id, name').in('id', teamIds)
    : { data: [] }
  const teamsById = Object.fromEntries((teams || []).map(row => [row.id, row]))
  const payableTeamIds = []
  for (const id of teamIds) {
    const { data: canPay } = await auth.supabase.rpc('can_pay_tournament_team', {
      p_tournament_id: tournamentId,
      p_team_id: id
    })
    if (canPay) payableTeamIds.push(id)
  }

  const kindLabel = (kind) => (kind === 'deposit' ? 'Deposit' : kind === 'balance' ? 'Balance' : 'Full amount')
  const payments = visible.map(row => ({
    id: row.id,
    teamId: row.team_id,
    teamName: teamsById[row.team_id]?.name || 'Team',
    playerName: teamsById[row.team_id]?.name || 'Team',
    eventLabel: kindLabel(row.payment_kind),
    paymentKind: row.payment_kind,
    amountCents: Number(row.amount_cents) || 0,
    currency: 'usd',
    status: row.payment_status,
    paidAt: row.payment_status === 'paid' || row.payment_status === 'refunded' ? (row.updated_at || row.created_at) : null,
    payToken: row.pay_token,
    source: 'tournament'
  }))

  payments.sort((left, right) => String(left.teamName).localeCompare(String(right.teamName)) || String(left.eventLabel).localeCompare(String(right.eventLabel)))

  return {
    status: 200,
    body: {
      configured: refreshed.stripeState.ok,
      connected: Boolean(refreshed.account),
      chargesEnabled: Boolean(refreshed.account?.charges_enabled),
      detailsSubmitted: Boolean(refreshed.account?.details_submitted),
      stripeError: refreshed.stripeError,
      canManageSetup: Boolean(director),
      canRefund: Boolean(director),
      canManageItems: Boolean(director),
      tournamentStaff: Boolean(auth.staff),
      payableTeamIds,
      depositAmount: tournament?.deposit_amount ?? null,
      fullAmount: tournament?.full_amount ?? null,
      balanceDueDate: tournament?.balance_due_date ?? null,
      teamAmounts: overrideRows || [],
      payments
    }
  }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const accessToken = accessTokenFrom(req)
    const result = body.tournamentId
      ? await loadTournamentPaymentStatus({
        accessToken,
        tournamentId: body.tournamentId,
        teamId: body.teamId
      })
      : await loadTeamPaymentStatus({
        accessToken,
        teamId: body.teamId
      })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Assignment payments error:', error)
    res.status(500).json({ error: 'Could not load payments.' })
  }
}
