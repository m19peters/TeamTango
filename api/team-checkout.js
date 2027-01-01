import {
  accessTokenFrom,
  adminClient,
  confirmCheckoutSession,
  getStripe,
  installmentSplit,
  loadTeamCheckoutAccount,
  paidRowsForIntent,
  readJsonBody,
  refundConnectedCharge,
  requestOrigin,
  requireUser,
  teamPaymentMetadata,
  userClient
} from '../lib/stripe-lib.js'

async function loadPaymentForPayer(admin, accessToken, userId, { paymentId, token }) {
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
    .select('id, team_id, player_id, item_id, payment_status, amount_cents, collected_cents, pay_token, installment_count, installments_paid, installment_amount_cents, plan_status, stripe_subscription_id')
    .eq('id', paymentId)
    .maybeSingle()
  if (error || !payment) return { error: { status: 404, body: { error: 'Payment not found.' } } }

  const { data: allowed } = await supabase
    .from('team_player_payments')
    .select('id')
    .eq('id', payment.id)
    .maybeSingle()
  if (!allowed) return { error: { status: 403, body: { error: 'You cannot pay that team amount.' } } }

  const { data: linked } = await supabase
    .from('player_users')
    .select('player_id')
    .eq('player_id', payment.player_id)
    .eq('user_id', userId)
    .maybeSingle()
  if (!linked) return { error: { status: 403, body: { error: 'Only a linked player or guardian can pay that team amount.' } } }

  const { data: roster } = await admin
    .from('team_roster')
    .select('id')
    .eq('team_id', payment.team_id)
    .eq('player_id', payment.player_id)
    .maybeSingle()
  const { data: item } = payment.item_id
    ? await admin.from('team_payment_items').select('id, name, installment_count').eq('id', payment.item_id).maybeSingle()
    : { data: null }
  const { data: team } = await admin.from('teams').select('id, name').eq('id', payment.team_id).maybeSingle()
  const { data: player } = await admin.from('players').select('id, first_name, last_name').eq('id', payment.player_id).maybeSingle()
  return { payment, roster, item, team, player }
}

function remainingCents(payment) {
  const due = Number(payment.amount_cents) || 0
  const collected = Number(payment.collected_cents) || 0
  return Math.max(due - collected, 0)
}

function planIsOpen(payment) {
  return payment.plan_status === 'active' || payment.plan_status === 'past_due'
}

export async function createTeamCheckout({ accessToken, paymentId, token, origin, installments = false }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const loaded = await loadPaymentForPayer(admin, accessToken, auth.user.id, { paymentId, token })
  if (loaded.error) return loaded.error
  const { payment, roster, item, team, player } = loaded

  if (!roster) {
    return { status: 400, body: { error: 'A player is charged only after they have a confirmed roster spot.' } }
  }
  if (payment.payment_status === 'paid') {
    return { status: 200, body: { alreadyPaid: true } }
  }
  if (planIsOpen(payment)) {
    return { status: 400, body: { error: 'This amount is already on a monthly plan.' } }
  }
  const cents = remainingCents(payment)
  if (cents < 50) {
    return { status: 400, body: { error: 'This payment has no amount due.' } }
  }

  const account = await loadTeamCheckoutAccount(admin, payment.team_id)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this team director can accept charges.' } }
  }

  const payPath = payment.pay_token ? `/team/pay/${payment.pay_token}` : '/payments'
  const metadata = teamPaymentMetadata(payment)
  const productName = `${team?.name || 'Team'} · ${item?.name || 'Payment'}`
  const playerLabel = `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Roster player'

  if (installments) {
    const count = Number(item?.installment_count) || 0
    const split = installmentSplit(Number(payment.amount_cents) || 0, count)
    if (!split) {
      return { status: 400, body: { error: 'This item has no monthly plan.' } }
    }
    if ((Number(payment.collected_cents) || 0) > 0) {
      return { status: 400, body: { error: 'Pay the remaining amount in full.' } }
    }
    const session = await stripeState.stripe.checkout.sessions.create({
      mode: 'subscription',
      payment_method_collection: 'always',
      line_items: [{
        quantity: 1,
        price_data: {
          currency: 'usd',
          unit_amount: split.monthly,
          recurring: { interval: 'month' },
          product_data: {
            name: `${productName} · monthly`,
            description: playerLabel
          }
        }
      }],
      success_url: `${origin}${payPath}?paid=1&session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${origin}${payPath}?cancelled=1`,
      metadata: { ...metadata, installments: '1', installment_count: String(split.count) },
      subscription_data: {
        metadata: { ...metadata, installments: '1', installment_count: String(split.count) }
      }
    }, { stripeAccount: account.stripe_account_id })

    await admin
      .from('team_player_payments')
      .update({
        stripe_checkout_session_id: session.id,
        installment_count: split.count,
        installment_amount_cents: split.monthly,
        updated_at: new Date().toISOString()
      })
      .eq('id', payment.id)

    return { status: 200, body: { url: session.url } }
  }

  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: productName,
          description: playerLabel
        }
      }
    }],
    success_url: `${origin}${payPath}?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}${payPath}?cancelled=1`,
    metadata,
    payment_intent_data: { metadata }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('team_player_payments')
    .update({
      stripe_checkout_session_id: session.id,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { url: session.url } }
}

export async function createTeamPayAllCheckout({ accessToken, teamId, playerId, origin }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!teamId || !playerId) return { status: 400, body: { error: 'Choose a player.' } }

  const supabase = userClient(accessToken)
  const { data: linked } = await supabase
    .from('player_users')
    .select('player_id')
    .eq('player_id', playerId)
    .eq('user_id', auth.user.id)
    .maybeSingle()
  if (!linked) return { status: 403, body: { error: 'Only a linked player or guardian can pay that team amount.' } }

  const { data: roster } = await admin
    .from('team_roster')
    .select('id')
    .eq('team_id', teamId)
    .eq('player_id', playerId)
    .maybeSingle()
  if (!roster) {
    return { status: 400, body: { error: 'A player is charged only after they have a confirmed roster spot.' } }
  }

  const { data: rows, error } = await admin
    .from('team_player_payments')
    .select('id, team_id, player_id, item_id, payment_status, amount_cents, collected_cents, pay_token, plan_status')
    .eq('team_id', teamId)
    .eq('player_id', playerId)
  if (error) throw error

  const included = (rows || []).filter(payment => (
    payment.payment_status === 'unpaid'
    && !planIsOpen(payment)
    && remainingCents(payment) >= 50
  ))
  const cents = included.reduce((sum, payment) => sum + remainingCents(payment), 0)
  if (!included.length || cents < 50) {
    return { status: 400, body: { error: 'This player has no amount due that can be paid in full.' } }
  }

  const account = await loadTeamCheckoutAccount(admin, teamId)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this team director can accept charges.' } }
  }

  const { data: team } = await admin.from('teams').select('id, name').eq('id', teamId).maybeSingle()
  const { data: player } = await admin.from('players').select('id, first_name, last_name').eq('id', playerId).maybeSingle()
  const paymentIds = included.map(payment => payment.id)
  const metadata = {
    kind: 'team',
    pay_all: '1',
    payment_id: paymentIds[0],
    payment_ids: paymentIds.join(','),
    team_id: teamId,
    player_id: playerId
  }
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: `${team?.name || 'Team'} · Pay all in full`,
          description: `${player?.first_name || ''} ${player?.last_name || ''}`.trim() || 'Roster player'
        }
      }
    }],
    success_url: `${origin}/payments?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}/payments?cancelled=1`,
    metadata,
    payment_intent_data: { metadata }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('team_player_payments')
    .update({
      stripe_checkout_session_id: session.id,
      updated_at: new Date().toISOString()
    })
    .in('id', paymentIds)

  return { status: 200, body: { url: session.url } }
}

export async function confirmTeamCheckout({ accessToken, sessionId, token, paymentId, teamId }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!sessionId) return { status: 400, body: { error: 'Missing checkout session.' } }

  if (!paymentId && !token) {
    const resolvedTeamId = teamId
    if (!resolvedTeamId) return { status: 400, body: { error: 'Choose a team.' } }
    const account = await loadTeamCheckoutAccount(admin, resolvedTeamId)
    if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }
    const result = await confirmCheckoutSession(stripeState.stripe, admin, {
      sessionId,
      accountId: account.stripe_account_id
    })
    return { status: 200, body: { paid: Boolean(result.paid) } }
  }

  const loaded = await loadPaymentForPayer(admin, accessToken, auth.user.id, { paymentId, token })
  if (loaded.error) return loaded.error
  const account = await loadTeamCheckoutAccount(admin, loaded.payment.team_id)
  if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }

  const result = await confirmCheckoutSession(stripeState.stripe, admin, {
    sessionId,
    accountId: account.stripe_account_id
  })
  if (!result.payAll && result.paymentId && result.paymentId !== loaded.payment.id) {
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
    .select('id, payment_status, stripe_payment_intent_id, team_id, stripe_subscription_id, plan_status, amount_cents, collected_cents')
    .eq('id', visible.id)
    .maybeSingle()

  if (!payment || payment.payment_status !== 'paid') {
    return { status: 200, body: { refunded: false } }
  }

  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: 'A paid team amount needs Stripe to refund the card payment.' } }

  const account = await loadTeamCheckoutAccount(admin, payment.team_id)
  if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }

  const { data: charges } = await admin
    .from('team_player_installment_charges')
    .select('stripe_payment_intent_id')
    .eq('payment_id', payment.id)
  const intentIds = [...new Set([
    ...(charges || []).map(row => row.stripe_payment_intent_id),
    payment.stripe_payment_intent_id
  ].filter(Boolean))]
  if (!intentIds.length) {
    return { status: 200, body: { refunded: false } }
  }

  let refundId = null
  for (const intentId of intentIds) {
    const siblings = await paidRowsForIntent(admin, 'team_player_payments', intentId)
    const refund = await refundConnectedCharge(stripeState.stripe, account.stripe_account_id, {
      paymentIntentId: intentId,
      amountCents: Number(payment.collected_cents || payment.amount_cents) || 0,
      paidSiblingCount: siblings.length
    })
    refundId = refund.id
  }

  await admin
    .from('team_player_payments')
    .update({
      payment_status: 'refunded',
      stripe_refund_id: refundId,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { refunded: true, refundId } }
}

export async function cancelTeamInstallments({ accessToken, paymentId }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!paymentId) return { status: 400, body: { error: 'Choose a payment.' } }

  const supabase = userClient(accessToken)
  const { data: visible } = await supabase
    .from('team_player_payments')
    .select('id, team_id, player_id, plan_status, stripe_subscription_id, payment_status')
    .eq('id', paymentId)
    .maybeSingle()
  if (!visible) return { status: 403, body: { error: 'You cannot cancel that plan.' } }

  const { data: isDirector, error: directorError } = await supabase.rpc('is_team_director', { team_uuid: visible.team_id })
  if (directorError || !isDirector) {
    return { status: 403, body: { error: 'Only the team director can cancel remaining installments.' } }
  }

  const { data: payment } = await admin
    .from('team_player_payments')
    .select('id, team_id, plan_status, stripe_subscription_id, payment_status')
    .eq('id', visible.id)
    .maybeSingle()
  if (!payment || !planIsOpen(payment)) {
    return { status: 400, body: { error: 'That player has no remaining installments.' } }
  }

  if (payment.stripe_subscription_id) {
    const stripeState = getStripe()
    if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
    const account = await loadTeamCheckoutAccount(admin, payment.team_id)
    if (!account) return { status: 409, body: { error: 'This team director has not connected Stripe.' } }
    try {
      await stripeState.stripe.subscriptions.cancel(payment.stripe_subscription_id, {}, { stripeAccount: account.stripe_account_id })
    } catch (error) {
      const message = error?.raw?.message || error?.message || ''
      if (!/no such subscription|canceled/i.test(message)) throw error
    }
  }

  await admin
    .from('team_player_payments')
    .update({
      plan_status: 'cancelled',
      payment_status: payment.payment_status === 'paid' ? 'paid' : 'unpaid',
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { cancelled: true } }
}

function wantsTeamRefund(req) {
  const raw = String(req.url || '')
  return raw.includes('refund=1') || raw.includes('/team-refund')
}

function wantsCancelInstallments(req, body) {
  const raw = String(req.url || '')
  return Boolean(body?.cancelInstallments) || raw.includes('cancel_installments=1') || raw.includes('/team-installment-cancel')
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
    if (wantsCancelInstallments(req, body)) {
      const result = await cancelTeamInstallments({
        accessToken,
        paymentId: body.paymentId
      })
      res.status(result.status).json(result.body)
      return
    }
    const result = body.sessionId
      ? await confirmTeamCheckout({
        accessToken,
        sessionId: body.sessionId,
        token: body.token,
        paymentId: body.paymentId,
        teamId: body.teamId
      })
      : body.payAll
        ? await createTeamPayAllCheckout({
          accessToken,
          teamId: body.teamId,
          playerId: body.playerId,
          origin: requestOrigin(req)
        })
        : await createTeamCheckout({
          accessToken,
          paymentId: body.paymentId,
          token: body.token,
          origin: requestOrigin(req),
          installments: Boolean(body.installments)
        })
    res.status(result.status).json(result.body)
  } catch (error) {
    if (wantsTeamRefund(req)) {
      console.error('Team refund error:', error)
      res.status(500).json({ error: 'Could not refund that payment.' })
      return
    }
    if (wantsCancelInstallments(req, {})) {
      console.error('Team installment cancel error:', error)
      res.status(500).json({ error: 'Could not cancel remaining installments.' })
      return
    }
    console.error('Team checkout error:', error)
    res.status(500).json({ error: 'Could not start checkout.' })
  }
}
