import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadTeamCheckoutAccount,
  readJsonBody,
  requireUser,
  userClient
} from './stripe-lib.js'

export async function refundTeamPayment({ accessToken, paymentId, directorOnly = false }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!paymentId) return { status: 400, body: { error: 'Choose a payment.' } }

  const supabase = userClient(accessToken)
  const { data: visible } = await supabase
    .from('team_player_payments')
    .select('id, payment_status, stripe_payment_intent_id, team_id, player_id')
    .eq('id', paymentId)
    .maybeSingle()
  if (!visible) return { status: 403, body: { error: 'You cannot refund that payment.' } }

  if (directorOnly) {
    const { data: isDirector, error: directorError } = await supabase.rpc('is_team_director', { team_uuid: visible.team_id })
    if (directorError || !isDirector) {
      return { status: 403, body: { error: 'Only the team director can refund.' } }
    }
  }

  const { data: payment } = await admin
    .from('team_player_payments')
    .select('id, payment_status, stripe_payment_intent_id, team_id')
    .eq('id', visible.id)
    .maybeSingle()

  if (!payment || payment.payment_status !== 'paid' || !payment.stripe_payment_intent_id) {
    return { status: 200, body: { refunded: false } }
  }

  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: 'A paid team amount needs Stripe to refund the card payment.' } }

  const account = await loadTeamCheckoutAccount(admin, payment.team_id)
  if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }

  const refund = await stripeState.stripe.refunds.create({
    payment_intent: payment.stripe_payment_intent_id
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('team_player_payments')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refund.id,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { refunded: true, refundId: refund.id } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const result = await refundTeamPayment({
      accessToken: accessTokenFrom(req),
      paymentId: body.paymentId,
      directorOnly: Boolean(body.directorOnly)
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Team refund error:', error)
    res.status(500).json({ error: 'Could not refund that payment.' })
  }
}
