import {
  accessTokenFrom,
  adminClient,
  confirmCheckoutSession,
  getStripe,
  loadTournamentCheckoutAccount,
  paidRowsForIntent,
  readJsonBody,
  refundConnectedCharge,
  requestOrigin,
  requireUser,
  userClient
} from '../lib/stripe-lib.js'

async function loadPaymentForPayer(admin, accessToken, { paymentId, token }) {
  const supabase = userClient(accessToken)
  if (token) {
    const { data, error } = await supabase.rpc('get_tournament_pay_offer', { p_token: token })
    if (error) return { error: { status: 403, body: { error: error.message } } }
    const offer = Array.isArray(data) ? data[0] : data
    if (!offer) return { error: { status: 404, body: { error: 'Pay link not found.' } } }
    paymentId = offer.payment_id
  }

  const { data: payment, error } = await admin
    .from('tournament_payments')
    .select('id, tournament_id, team_id, registration_id, payment_kind, amount_cents, payment_status, pay_token')
    .eq('id', paymentId)
    .maybeSingle()
  if (error || !payment) return { error: { status: 404, body: { error: 'Payment not found.' } } }

  const { data: allowed } = await supabase
    .from('tournament_payments')
    .select('id')
    .eq('id', payment.id)
    .maybeSingle()
  if (!allowed) return { error: { status: 403, body: { error: 'You cannot pay that tournament charge.' } } }

  const { data: canPay } = await supabase.rpc('can_pay_tournament_team', {
    p_tournament_id: payment.tournament_id,
    p_team_id: payment.team_id
  })
  if (!canPay) return { error: { status: 403, body: { error: 'Only that team\'s director or managers can pay.' } } }

  const { data: registration } = await admin
    .from('tournament_registrations')
    .select('id, status, tournament_id, team_id')
    .eq('id', payment.registration_id)
    .maybeSingle()
  const { data: tournament } = await admin
    .from('tournaments')
    .select('id, name, deposit_amount, full_amount, balance_due_date')
    .eq('id', payment.tournament_id)
    .maybeSingle()
  const { data: team } = await admin.from('teams').select('id, name').eq('id', payment.team_id).maybeSingle()
  return { payment, registration, tournament, team }
}

function kindLabel(kind) {
  if (kind === 'deposit') return 'Deposit'
  if (kind === 'balance') return 'Balance'
  return 'Full amount'
}

export async function createTournamentCheckout({ accessToken, paymentId, token, origin }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const loaded = await loadPaymentForPayer(admin, accessToken, { paymentId, token })
  if (loaded.error) return loaded.error
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const { payment, registration, tournament, team } = loaded

  if (registration?.status !== 'registered') {
    return { status: 400, body: { error: 'A team is charged only after it has a confirmed spot.' } }
  }
  if (payment.payment_status === 'paid') {
    return { status: 200, body: { alreadyPaid: true } }
  }
  if (!(payment.amount_cents >= 50)) {
    return { status: 400, body: { error: 'This tournament has no checkout.' } }
  }

  if (payment.payment_kind === 'balance') {
    const { data: deposit } = await admin
      .from('tournament_payments')
      .select('id, payment_status, amount_cents')
      .eq('registration_id', payment.registration_id)
      .eq('payment_kind', 'deposit')
      .maybeSingle()
    if (deposit && deposit.payment_status !== 'paid' && Number(deposit.amount_cents) >= 50) {
      return { status: 400, body: { error: 'Pay the deposit before the rest of the tournament amount.' } }
    }
  }

  const account = await loadTournamentCheckoutAccount(admin, payment.tournament_id)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this tournament director can accept charges.' } }
  }

  const payPath = payment.pay_token ? `/tournament/pay/${payment.pay_token}` : '/home'
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: payment.amount_cents,
        product_data: {
          name: `${tournament?.name || 'Tournament'} · ${kindLabel(payment.payment_kind)}`,
          description: team?.name || 'Registered team'
        }
      }
    }],
    success_url: `${origin}${payPath}?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}${payPath}?cancelled=1`,
    metadata: {
      kind: 'tournament',
      payment_id: payment.id,
      registration_id: payment.registration_id,
      tournament_id: payment.tournament_id,
      team_id: payment.team_id,
      event_id: payment.tournament_id,
      payment_kind: payment.payment_kind
    },
    payment_intent_data: {
      metadata: {
        kind: 'tournament',
        payment_id: payment.id,
        registration_id: payment.registration_id,
        tournament_id: payment.tournament_id,
        team_id: payment.team_id,
        event_id: payment.tournament_id,
        payment_kind: payment.payment_kind
      }
    }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('tournament_payments')
    .update({
      stripe_checkout_session_id: session.id,
      updated_at: new Date().toISOString()
    })
    .eq('id', payment.id)

  return { status: 200, body: { url: session.url } }
}

export async function createTournamentPayAllCheckout({ accessToken, tournamentId, teamId, origin }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!tournamentId || !teamId) return { status: 400, body: { error: 'Choose a team.' } }

  const supabase = userClient(accessToken)
  const { data: visible } = await supabase
    .from('tournament_payments')
    .select('id')
    .eq('tournament_id', tournamentId)
    .eq('team_id', teamId)
    .limit(1)
  if (!visible?.length) return { status: 403, body: { error: 'You cannot pay that tournament charge.' } }

  const { data: canPay } = await supabase.rpc('can_pay_tournament_team', {
    p_tournament_id: tournamentId,
    p_team_id: teamId
  })
  if (!canPay) {
    return { status: 403, body: { error: 'Only that team\'s director or managers can pay.' } }
  }
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }

  const { data: registration } = await admin
    .from('tournament_registrations')
    .select('id, status, tournament_id, team_id')
    .eq('tournament_id', tournamentId)
    .eq('team_id', teamId)
    .eq('status', 'registered')
    .maybeSingle()
  if (!registration) {
    return { status: 400, body: { error: 'A team is charged only after it has a confirmed spot.' } }
  }

  const { data: rows, error } = await admin
    .from('tournament_payments')
    .select('id, tournament_id, team_id, registration_id, payment_kind, amount_cents, payment_status, pay_token')
    .eq('registration_id', registration.id)
  if (error) throw error

  const unpaid = (rows || []).filter(payment => payment.payment_status === 'unpaid' && Number(payment.amount_cents) >= 50)
  const deposit = (rows || []).find(payment => payment.payment_kind === 'deposit' && Number(payment.amount_cents) >= 50)
  const depositPaid = !deposit || deposit.payment_status === 'paid'
  const included = unpaid.filter(payment => payment.payment_kind !== 'balance' || depositPaid || unpaid.some(item => item.payment_kind === 'deposit'))
  if (included.some(payment => payment.payment_kind === 'balance') && !depositPaid && !included.some(payment => payment.payment_kind === 'deposit')) {
    return { status: 400, body: { error: 'Pay the deposit before the rest of the tournament amount.' } }
  }
  const cents = included.reduce((sum, payment) => sum + (Number(payment.amount_cents) || 0), 0)
  if (!included.length || cents < 50) {
    return { status: 400, body: { error: 'This team has no tournament amount due.' } }
  }

  const account = await loadTournamentCheckoutAccount(admin, tournamentId)
  if (!account?.charges_enabled) {
    return { status: 409, body: { error: 'Paid checkout stays off until this tournament director can accept charges.' } }
  }

  const { data: tournament } = await admin.from('tournaments').select('id, name').eq('id', tournamentId).maybeSingle()
  const { data: team } = await admin.from('teams').select('id, name').eq('id', teamId).maybeSingle()
  const paymentIds = included.map(payment => payment.id)
  const metadata = {
    kind: 'tournament',
    pay_all: '1',
    payment_id: paymentIds[0],
    payment_ids: paymentIds.join(','),
    registration_id: registration.id,
    tournament_id: tournamentId,
    team_id: teamId,
    event_id: tournamentId
  }
  const session = await stripeState.stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{
      quantity: 1,
      price_data: {
        currency: 'usd',
        unit_amount: cents,
        product_data: {
          name: `${tournament?.name || 'Tournament'} · Pay all in full`,
          description: team?.name || 'Registered team'
        }
      }
    }],
    success_url: `${origin}/payments?paid=1&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}/payments?cancelled=1`,
    metadata,
    payment_intent_data: { metadata }
  }, { stripeAccount: account.stripe_account_id })

  await admin
    .from('tournament_payments')
    .update({
      stripe_checkout_session_id: session.id,
      updated_at: new Date().toISOString()
    })
    .in('id', paymentIds)

  return { status: 200, body: { url: session.url } }
}

export async function confirmTournamentCheckout({ accessToken, sessionId, token, paymentId, tournamentId }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error
  if (!sessionId) return { status: 400, body: { error: 'Missing checkout session.' } }

  if (!paymentId && !token) {
    if (!tournamentId) return { status: 400, body: { error: 'Choose a tournament.' } }
    const account = await loadTournamentCheckoutAccount(admin, tournamentId)
    if (!account) return { status: 409, body: { error: 'This tournament director has not connected Stripe.' } }
    const result = await confirmCheckoutSession(stripeState.stripe, admin, {
      sessionId,
      accountId: account.stripe_account_id
    })
    return { status: 200, body: { paid: Boolean(result.paid) } }
  }

  const loaded = await loadPaymentForPayer(admin, accessToken, { paymentId, token })
  if (loaded.error) return loaded.error
  const account = await loadTournamentCheckoutAccount(admin, loaded.payment.tournament_id)
  if (!account) return { status: 409, body: { error: 'This tournament director has not connected Stripe.' } }

  const result = await confirmCheckoutSession(stripeState.stripe, admin, {
    sessionId,
    accountId: account.stripe_account_id
  })
  if (!result.payAll && result.paymentId && result.paymentId !== loaded.payment.id) {
    return { status: 403, body: { error: 'That payment does not match this tournament charge.' } }
  }
  return { status: 200, body: { paid: Boolean(result.paid) } }
}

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
  const siblings = await paidRowsForIntent(admin, 'tournament_payments', payment.stripe_payment_intent_id)
  const refund = await refundConnectedCharge(stripeState.stripe, account.stripe_account_id, {
    paymentIntentId: payment.stripe_payment_intent_id,
    amountCents: Number(payment.amount_cents) || 0,
    paidSiblingCount: siblings.length
  })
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
      .select('id, tournament_id, payment_status, stripe_payment_intent_id, amount_cents')
      .eq('id', row.id)
      .maybeSingle()
    const result = await refundOne(admin, payment)
    if (result.refunded) refunded.push(result.refundId)
  }
  return { status: 200, body: { refunded: refunded.length > 0, refundIds: refunded } }
}

function wantsTournamentRefund(req) {
  const raw = String(req.url || '')
  return raw.includes('refund=1') || raw.includes('/tournament-refund')
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const accessToken = accessTokenFrom(req)
    if (wantsTournamentRefund(req)) {
      const result = await refundTournamentPayment({
        accessToken,
        paymentId: body.paymentId,
        tournamentId: body.tournamentId,
        teamId: body.teamId,
        directorOnly: Boolean(body.directorOnly)
      })
      res.status(result.status).json(result.body)
      return
    }
    const result = body.sessionId
      ? await confirmTournamentCheckout({
        accessToken,
        sessionId: body.sessionId,
        token: body.token,
        paymentId: body.paymentId,
        tournamentId: body.tournamentId
      })
      : body.payAll
        ? await createTournamentPayAllCheckout({
          accessToken,
          tournamentId: body.tournamentId,
          teamId: body.teamId,
          origin: requestOrigin(req)
        })
        : await createTournamentCheckout({
          accessToken,
          paymentId: body.paymentId,
          token: body.token,
          origin: requestOrigin(req)
        })
    res.status(result.status).json(result.body)
  } catch (error) {
    if (wantsTournamentRefund(req)) {
      console.error('Tournament refund error:', error)
      res.status(error.status || 500).json({ error: error.message || 'Could not refund that payment.' })
      return
    }
    console.error('Tournament checkout error:', error)
    res.status(500).json({ error: 'Could not start checkout.' })
  }
}
