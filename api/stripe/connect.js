import {
  accessTokenFrom,
  adminClient,
  getStripe,
  loadCheckoutAccount,
  publicStripeError,
  readJsonBody,
  refreshConnectAccount,
  requestOrigin,
  requireUser,
  userClient
} from '../stripe-lib.js'
import {
  DEFAULT_STRIPE_CONNECT_COUNTRY,
  stripeConnectCountry,
  stripeConnectCurrency
} from '../../src/data/stripeConnectCountries.js'

export function trainerConnectAccountCreate({ displayName, contactEmail, trainingId, country }) {
  const identityCountry = stripeConnectCountry(country).code
  return {
    display_name: displayName,
    contact_email: contactEmail || undefined,
    dashboard: 'full',
    identity: {
      country: identityCountry
    },
    configuration: {
      merchant: {
        capabilities: {
          card_payments: { requested: true }
        }
      }
    },
    defaults: {
      currency: stripeConnectCurrency(identityCountry),
      responsibilities: {
        fees_collector: 'stripe',
        losses_collector: 'stripe'
      }
    },
    metadata: { training_id: trainingId }
  }
}

async function requireHeadTrainer(accessToken, trainingId) {
  const auth = await requireUser(accessToken)
  if (auth.error) return auth
  const supabase = userClient(accessToken)
  const { data, error } = await supabase.rpc('is_training_head', { training_uuid: trainingId })
  if (error || !data) {
    return { error: { status: 403, body: { error: 'Only a head trainer can connect Stripe.' } } }
  }
  return auth
}

export async function startConnectOnboarding({ accessToken, trainingId, origin, country }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  if (!trainingId) return { status: 400, body: { error: 'Choose a training.' } }

  const requestedCountry = typeof country === 'string' ? country.trim().toUpperCase() : ''
  if (country != null && country !== '' && stripeConnectCountry(requestedCountry).code !== requestedCountry) {
    return { status: 400, body: { error: 'Choose a country.' } }
  }
  const identityCountry = requestedCountry || DEFAULT_STRIPE_CONNECT_COUNTRY

  const auth = await requireHeadTrainer(accessToken, trainingId)
  if (auth.error) return auth.error

  let account = await loadCheckoutAccount(admin, trainingId)
  if (!account) {
    const { data: training } = await admin
      .from('trainings')
      .select('name')
      .eq('id', trainingId)
      .maybeSingle()
    const created = await stripeState.stripe.v2.core.accounts.create(
      trainerConnectAccountCreate({
        displayName: training?.name || 'Training',
        contactEmail: auth.user?.email,
        trainingId,
        country: identityCountry
      })
    )
    account = await refreshConnectAccount(stripeState.stripe, admin, trainingId, created.id)
  } else {
    account = await refreshConnectAccount(stripeState.stripe, admin, trainingId, account.stripe_account_id)
  }

  const link = await stripeState.stripe.v2.core.accountLinks.create({
    account: account.stripe_account_id,
    use_case: {
      type: 'account_onboarding',
      account_onboarding: {
        refresh_url: `${origin}/training/stripe-return?training=${encodeURIComponent(trainingId)}&refresh=1`,
        return_url: `${origin}/training/stripe-return?training=${encodeURIComponent(trainingId)}`,
        collection_options: { fields: 'eventually_due' }
      }
    }
  })

  return {
    status: 200,
    body: {
      url: link.url,
      chargesEnabled: account.charges_enabled,
      detailsSubmitted: account.details_submitted
    }
  }
}

export async function refreshConnectStatus({ accessToken, trainingId }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }
  if (!trainingId) return { status: 400, body: { error: 'Choose a training.' } }

  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const supabase = userClient(accessToken)
  const { data: staff } = await supabase.rpc('is_training_staff', { training_uuid: trainingId })
  if (!staff) return { status: 403, body: { error: 'Only training staff can view Stripe status.' } }

  const stripeState = getStripe()
  const existing = await loadCheckoutAccount(admin, trainingId)
  if (!existing) {
    return {
      status: 200,
      body: {
        configured: stripeState.ok,
        connected: false,
        chargesEnabled: false,
        detailsSubmitted: false
      }
    }
  }

  let account = existing
  if (stripeState.ok) {
    account = await refreshConnectAccount(stripeState.stripe, admin, trainingId, existing.stripe_account_id)
  }

  return {
    status: 200,
    body: {
      configured: stripeState.ok,
      connected: true,
      chargesEnabled: Boolean(account.charges_enabled),
      detailsSubmitted: Boolean(account.details_submitted)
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
    const result = await startConnectOnboarding({
      accessToken: accessTokenFrom(req),
      trainingId: body.trainingId,
      origin: requestOrigin(req),
      country: body.country
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe connect error:', error)
    res.status(500).json({ error: publicStripeError(error, 'Could not start Stripe onboarding.') })
  }
}
