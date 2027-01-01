import {
  accessTokenFrom,
  adminClient,
  confirmCheckoutSession,
  getStripe,
  loadTeamCheckoutAccount,
  readJsonBody,
  requestOrigin,
  requireUser,
  userClient
} from '../lib/stripe-lib.js'

async function loadPaymentForPayer(admin, accessToken, { paymentId, token }) {
  const supabase = userClient(accessToken)
  if (token) {
    const { data, error } = await supabase.rpc('get_team_player_pay_offer', { p_token: token })
    if (error) return { error: { status: 403, body: { error: error.message } } }
    const offer = Array.isArray(data) ? data[0] : data
    if (!offer) return { error: { status: 404, body: { error: 'Pay link not found.' } } }
    paymentId = offer.payment_id
  }

  const { data: payment, error } = await admin
    .from('team_player_payments')
    .select('id, team_id, player_id, item_id, payment_status, amount_cents, pay_token')
    .eq('id', paymentId)
    .maybeSingle()
  if (error || !payment) return { error: { status: 404, body: { error: 'Payment not found.' } } }

  const { data: allowed } = await supabase
    .from('team_player_payments')
    .select('id')
    .eq('id', payment.id)
    .maybeSingle()
  if (!allowed) return { error: { status: 403, body: { error: 'You cannot pay that team amount.' } } }

  const { data: roster } = await admin
    .from('team_roster')
    .select('id')
    .eq('team_id', payment.team_id)
    .eq('player_id', payment.player_id)
    .maybeSingle()
  const { data: item } = payment.item_id
    ? await admin.from('team_payment_items').select('id, name').eq('id', payment.item_id).maybeSingle()
    : { data: null }
  const { data: team } = await admin.from('teams').select('id, name').eq('id', payment.team_id).maybeSingle()
  const { data: player } = await admin.from('players').select('id, first_name, last_name').eq('id', payment.player_id).maybeSingle()
  return { payment, roster, item, team, player }
}

export async function createTeamCheckout({ accessToken, paymentId, token, origin }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const loaded = await loadPaymentForPayer(admin, accessToken, { paymentId, token })
  if (loaded.error) return loaded.error
  const { payment, roster, item, team, player } = loaded

  if (!roster) {
    return { status: 400, body: { error: 'A player is charged only after they have a confirmed roster spot.' } }
  }
  if (payment.payment_status === 'paid') {
    return { status: 200, body: { alreadyPaid: true } }
  }
  const cents = Number(payment.amount_cents) || 0
  if (cents < 50) {
    return { status: 400, body: { error: 'This payment has no amount due.' } }
  }

  const account = await loadTeamCheckoutAccount(admin, payment.team_id)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this team director can accept charges.' } }
  }

  const payPath = payment.pay_token ? `/team/pay/${payment.pay_token}` : '/payments'
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: `${team?.name || 'Team'} · ${item?.name || 'Payment'}`,
          description: `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Roster player'
        }
      }
    }],
    success_url: `${origin}${payPath}?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}${payPath}?cancelled=1`,
    metadata: {
      kind: 'team',
      payment_id: payment.id,
      team_id: payment.team_id,
      player_id: payment.player_id,
      event_id: payment.team_id
    },
    payment_intent_data: {
      metadata: {
        kind: 'team',
        payment_id: payment.id,
        team_id: payment.team_id,
        player_id: payment.player_id,
        event_id: payment.team_id
      }
    }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('team_player_payments')
    .update({
      stripe_checkout_session_id: session.id,
      amount_cents: cents,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { url: session.url } }
}

export async function confirmTeamCheckout({ accessToken, sessionId, token, paymentId }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!sessionId) return { status: 400, body: { error: 'Missing checkout session.' } }

  const loaded = await loadPaymentForPayer(admin, accessToken, { paymentId, token })
  if (loaded.error) return loaded.error
  const account = await loadTeamCheckoutAccount(admin, loaded.payment.team_id)
  if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }

  const result = await confirmCheckoutSession(stripeState.stripe, admin, {
    sessionId,
    accountId: account.stripe_account_id
  })
  if (result.paymentId && result.paymentId !== loaded.payment.id) {
    return { status: 403, body: { error: 'That payment does not match this team amount.' } }
  }
  return { status: 200, body: { paid: Boolean(result.paid) } }
}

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

function wantsTeamRefund(req) {
  const raw = String(req.url || '')
  return raw.includes('refund=1') || raw.includes('/team-refund')
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const accessToken = accessTokenFrom(req)
    if (wantsTeamRefund(req)) {
      const result = await refundTeamPayment({
        accessToken,
        paymentId: body.paymentId,
        directorOnly: Boolean(body.directorOnly)
      })
      res.status(result.status).json(result.body)
      return
    }
    const result = body.sessionId
      ? await confirmTeamCheckout({
        accessToken,
        sessionId: body.sessionId,
        token: body.token,
        paymentId: body.paymentId
      })
      : await createTeamCheckout({
        accessToken,
        paymentId: body.paymentId,
        token: body.token,
        origin: requestOrigin(req)
      })
    res.status(result.status).json(result.body)
  } catch (error) {
    if (wantsTeamRefund(req)) {
      console.error('Team refund error:', error)
      res.status(500).json({ error: 'Could not refund that payment.' })
      return
    }
    console.error('Team checkout error:', error)
    res.status(500).json({ error: 'Could not start checkout.' })
  }
}
