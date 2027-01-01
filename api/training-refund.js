import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadCheckoutAccount,
  paidRowsForIntent,
  readJsonBody,
  refundConnectedCharge,
  requireUser,
  userClient
} from '../lib/stripe-lib.js'

export async function refundTrainingPayment({ accessToken, eventId, playerId, headOnly = false }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!eventId || !playerId) return { status: 400, body: { error: 'Choose a signup.' } }

  const supabase = userClient(accessToken)
  const { data: visible } = await supabase
    .from('training_registrations')
    .select('id, payment_status, stripe_payment_intent_id, training_id, status')
    .eq('event_id', eventId)
    .eq('player_id', playerId)
    .maybeSingle()
  if (!visible) return { status: 403, body: { error: 'You cannot cancel that signup.' } }

  if (headOnly) {
    const { data: isHead, error: headError } = await supabase.rpc('is_training_head', { training_uuid: visible.training_id })
    if (headError || !isHead) {
      return { status: 403, body: { error: 'Only the head trainer can refund.' } }
    }
  }

  const { data: registration } = await admin
    .from('training_registrations')
    .select('id, payment_status, stripe_payment_intent_id, training_id, status, amount_cents')
    .eq('id', visible.id)
    .maybeSingle()

  if (!registration || registration.payment_status !== 'paid' || !registration.stripe_payment_intent_id) {
    return { status: 200, body: { refunded: false } }
  }

  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: 'A paid signup needs Stripe to refund the card payment.' } }

  const account = await loadCheckoutAccount(admin, registration.training_id)
  if (!account) return { status: 409, body: { error: 'This trainer has not connected Stripe.' } }

  const siblings = await paidRowsForIntent(admin, 'training_registrations', registration.stripe_payment_intent_id)
  const refund = await refundConnectedCharge(stripeState.stripe, account.stripe_account_id, {
    paymentIntentId: registration.stripe_payment_intent_id,
    amountCents: Number(registration.amount_cents) || 0,
    paidSiblingCount: siblings.length
  })

  await admin
    .from('training_registrations')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refund.id,
      updated_at: new Date().toISOString()
    })
    .eq('id', registration.id)

  return { status: 200, body: { refunded: true, refundId: refund.id } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const result = await refundTrainingPayment({
      accessToken: accessTokenFrom(req),
      eventId: body.eventId,
      playerId: body.playerId,
      headOnly: Boolean(body.headOnly)
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Training refund error:', error)
    res.status(500).json({ error: 'Could not refund that payment.' })
  }
}
