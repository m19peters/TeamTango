import {
  adminClient,
  confirmCheckoutSession,
  getStripe,
  markRegistrationRefunded,
  readRawBody,
  refreshConnectAccount
} from '../stripe-lib.js'

export const config = {
  api: {
    bodyParser: false
  }
}

async function accountIdForTraining(admin, trainingId) {
  const { data } = await admin
    .from('training_stripe_accounts')
    .select('stripe_account_id, training_id')
    .eq('training_id', trainingId)
    .maybeSingle()
  return data
}

async function handleEvent(stripe, admin, event) {
  if (event.type === 'account.updated') {
    const account = event.data.object
    const { data: row } = await admin
      .from('training_stripe_accounts')
      .select('training_id, stripe_account_id')
      .eq('stripe_account_id', account.id)
      .maybeSingle()
    if (row) await refreshConnectAccount(stripe, admin, row.training_id, account.id)
    return
  }

  if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded') {
    const session = event.data.object
    const registrationId = session.metadata?.registration_id
    const trainingId = session.metadata?.training_id
    if (!registrationId || !trainingId) return
    const account = await accountIdForTraining(admin, trainingId)
    if (!account) return
    await confirmCheckoutSession(stripe, admin, {
      sessionId: session.id,
      accountId: account.stripe_account_id
    })
    return
  }

  if (event.type === 'charge.refunded') {
    const charge = event.data.object
    const paymentIntentId = typeof charge.payment_intent === 'string' ? charge.payment_intent : charge.payment_intent?.id
    const refundId = charge.refunds?.data?.[0]?.id || null
    await markRegistrationRefunded(admin, { paymentIntentId, refundId })
  }
}

export async function handleStripeWebhook({ rawBody, signature }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const secret = process.env.STRIPE_WEBHOOK_SECRET?.trim()
  if (!secret) return { status: 503, body: { error: 'Stripe webhook is not configured.' } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  let event
  try {
    event = stripeState.stripe.webhooks.constructEvent(rawBody, signature, secret)
  } catch (error) {
    return { status: 400, body: { error: 'Webhook signature is invalid.' } }
  }

  await handleEvent(stripeState.stripe, admin, event)
  return { status: 200, body: { received: true } }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const rawBody = await readRawBody(req)
    const signature = req.headers['stripe-signature']
    const result = await handleStripeWebhook({ rawBody, signature })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe webhook error:', error)
    res.status(500).json({ error: 'Webhook handler failed.' })
  }
}
