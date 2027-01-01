import {
  adminClient,
  confirmCheckoutSession,
  getStripe,
  handleTeamInstallmentInvoice,
  invoiceSubscriptionId,
  loadCheckoutAccount,
  loadTeamCheckoutAccount,
  loadTournamentCheckoutAccount,
  loadUserStripeAccountByStripeId,
  markRegistrationRefunded,
  markTeamPlayerRefunded,
  markTournamentPaymentRefunded,
  readRawBody,
  refreshConnectAccount
} from '../../lib/stripe-lib.js'

export const config = {
  api: {
    bodyParser: false
  }
}

async function handleEvent(stripe, admin, event) {
  if (event.type === 'account.updated') {
    const account = event.data.object
    await refreshConnectAccount(stripe, admin, account.id)
    return
  }

  if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded') {
    const session = event.data.object
    const kind = session.metadata?.kind
    if (kind === 'team') {
      const teamId = session.metadata?.team_id
      if (!session.metadata?.payment_id || !teamId) return
      const account = await loadTeamCheckoutAccount(admin, teamId)
      if (!account) return
      await confirmCheckoutSession(stripe, admin, {
        sessionId: session.id,
        accountId: account.stripe_account_id
      })
      return
    }
    if (kind === 'tournament') {
      const tournamentId = session.metadata?.tournament_id
      if (!session.metadata?.payment_id || !tournamentId) return
      const account = await loadTournamentCheckoutAccount(admin, tournamentId)
      if (!account) return
      await confirmCheckoutSession(stripe, admin, {
        sessionId: session.id,
        accountId: account.stripe_account_id
      })
      return
    }
    const registrationId = session.metadata?.registration_id
    const trainingId = session.metadata?.training_id
    if (!registrationId || !trainingId) return
    const account = await loadCheckoutAccount(admin, trainingId)
    if (!account) return
    await confirmCheckoutSession(stripe, admin, {
      sessionId: session.id,
      accountId: account.stripe_account_id
    })
    return
  }

  if (event.type === 'invoice.paid' || event.type === 'invoice.payment_failed') {
    const invoice = event.data.object
    const subscriptionId = invoiceSubscriptionId(invoice)
    if (!subscriptionId) return
    let accountId = event.account || null
    if (!accountId) {
      const { data: payment } = await admin
        .from('team_player_payments')
        .select('team_id')
        .eq('stripe_subscription_id', subscriptionId)
        .maybeSingle()
      if (payment?.team_id) {
        const account = await loadTeamCheckoutAccount(admin, payment.team_id)
        accountId = account?.stripe_account_id || null
      }
    }
    if (!accountId && invoice.metadata?.team_id) {
      const account = await loadTeamCheckoutAccount(admin, invoice.metadata.team_id)
      accountId = account?.stripe_account_id || null
    }
    if (!accountId) {
      const stored = await loadUserStripeAccountByStripeId(admin, event.account)
      accountId = stored?.stripe_account_id || null
    }
    if (!accountId) return
    await handleTeamInstallmentInvoice(stripe, admin, {
      invoice,
      accountId,
      failed: event.type === 'invoice.payment_failed'
    })
    return
  }

  if (event.type === 'customer.subscription.deleted') {
    const subscription = event.data.object
    if (subscription.metadata?.installments !== '1' && subscription.metadata?.kind !== 'team') return
    await admin
      .from('team_player_payments')
      .update({
        plan_status: 'cancelled',
        updated_at: new Date().toISOString()
      })
      .eq('stripe_subscription_id', subscription.id)
      .in('plan_status', ['active', 'past_due'])
      .neq('payment_status', 'paid')
    return
  }

  if (event.type === 'charge.refunded') {
    const charge = event.data.object
    const paymentIntentId = typeof charge.payment_intent === 'string' ? charge.payment_intent : charge.payment_intent?.id
    const refundId = charge.refunds?.data?.[0]?.id || null
    await markRegistrationRefunded(admin, { paymentIntentId, refundId })
    await markTeamPlayerRefunded(admin, { paymentIntentId, refundId })
    await markTournamentPaymentRefunded(admin, { paymentIntentId, refundId })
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
