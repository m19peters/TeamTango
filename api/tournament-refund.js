import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadTournamentCheckoutAccount,
  readJsonBody,
  requireUser,
  userClient
} from './stripe-lib.js'

async function refundOne(admin, payment) {
  if (!payment || payment.payment_status !== 'paid' || !payment.stripe_payment_intent_id) {
    return { refunded: false }
  }
  const stripeState = getStripe()
  if (!stripeState.ok) {
    const failure = new Error('A paid tournament charge needs Stripe to refund the card payment.')
    failure.status = stripeState.status
    throw failure
  }
  const account = await loadTournamentCheckoutAccount(admin, payment.tournament_id)
  if (!account) {
    const failure = new Error('This tournament director has not connected Stripe.')
    failure.status = 409
    throw failure
  }
  const refund = await stripeState.stripe.refunds.create({
    payment_intent: payment.stripe_payment_intent_id
  }, { stripeAccount: account.stripe_account_id })
  await admin
    .from('tournament_payments')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refund.id,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)
  return { refunded: true, refundId: refund.id }
}

export async function refundTournamentPayment({ accessToken, paymentId, tournamentId, teamId, directorOnly = false }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const supabase = userClient(accessToken)
  let payments = []
  if (paymentId) {
    const { data: visible } = await supabase
      .from('tournament_payments')
      .select('id, tournament_id, team_id, payment_status, stripe_payment_intent_id')
      .eq('id', paymentId)
      .maybeSingle()
    if (!visible) return { status: 403, body: { error: 'You cannot refund that payment.' } }
    payments = [visible]
  } else if (tournamentId && teamId) {
    const { data: visible } = await supabase
      .from('tournament_payments')
      .select('id, tournament_id, team_id, payment_status, stripe_payment_intent_id')
      .eq('tournament_id', tournamentId)
      .eq('team_id', teamId)
    payments = visible || []
    if (!payments.length) return { status: 200, body: { refunded: false } }
  } else {
    return { status: 400, body: { error: 'Choose a payment.' } }
  }

  const scopeTournamentId = payments[0].tournament_id
  if (directorOnly) {
    const { data: isDirector, error } = await supabase.rpc('is_tournament_director', { tournament_uuid: scopeTournamentId })
    if (error || !isDirector) {
      return { status: 403, body: { error: 'Only the tournament director can refund.' } }
    }
  } else {
    const { data: isStaff } = await supabase.rpc('is_tournament_staff', { tournament_uuid: scopeTournamentId })
    if (!isStaff) return { status: 403, body: { error: 'Only tournament staff can refund a withdrawn team.' } }
  }

  const refunded = []
  for (const row of payments) {
    const { data: payment } = await admin
      .from('tournament_payments')
      .select('id, tournament_id, payment_status, stripe_payment_intent_id')
      .eq('id', row.id)
      .maybeSingle()
    const result = await refundOne(admin, payment)
    if (result.refunded) refunded.push(result.refundId)
  }
  return { status: 200, body: { refunded: refunded.length > 0, refundIds: refunded } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const result = await refundTournamentPayment({
      accessToken: accessTokenFrom(req),
      paymentId: body.paymentId,
      tournamentId: body.tournamentId,
      teamId: body.teamId,
      directorOnly: Boolean(body.directorOnly)
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Tournament refund error:', error)
    res.status(error.status || 500).json({ error: error.message || 'Could not refund that payment.' })
  }
}
