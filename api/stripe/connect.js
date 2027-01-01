import {
  accessTokenFrom,
  adminClient,
  findAdoptableTrainingAccount,
  getStripe,
  loadUserStripeAccount,
  loadUserStripeAccountByStripeId,
  publicStripeError,
  readJsonBody,
  refreshConnectAccount,
  requestOrigin,
  requireUser
} from '../../lib/stripe-lib.js'
import {
  DEFAULT_STRIPE_CONNECT_COUNTRY,
  stripeConnectCountry,
  stripeConnectCurrency
} from '../../src/data/stripeConnectCountries.js'

export function userConnectAccountCreate({ displayName, contactEmail, userId, country }) {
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
    metadata: { user_id: userId }
  }
}

export function trainerConnectAccountCreate(options) {
  return userConnectAccountCreate(options)
}

async function profileDisplayName(admin, user) {
  const { data } = await admin
    .from('user_profiles')
    .select('first_name, last_name')
    .eq('id', user.id)
    .maybeSingle()
  const name = `${data?.first_name || ''} ${data?.last_name || ''}`.trim()
  return name || user.email || 'TeamTango'
}

async function adoptExistingAccount(admin, userId) {
  const own = await loadUserStripeAccount(admin, userId)
  if (own) return own
  const existing = await findAdoptableTrainingAccount(admin, userId)
  if (!existing) return null
  const claimed = await loadUserStripeAccountByStripeId(admin, existing.stripe_account_id)
  if (claimed && claimed.user_id !== userId) return null
  const row = {
    user_id: userId,
    stripe_account_id: existing.stripe_account_id,
    charges_enabled: Boolean(existing.charges_enabled),
    details_submitted: Boolean(existing.details_submitted),
    updated_at: new Date().toISOString()
  }
  const { error } = await admin.from('user_stripe_accounts').upsert(row)
  if (error) throw error
  return row
}

export async function startConnectOnboarding({ accessToken, origin, country }) {
  const stripeState = getStripe()
  if (!stripeState.ok) return { status: stripeState.status, body: { error: stripeState.error } }
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const requestedCountry = typeof country === 'string' ? country.trim().toUpperCase() : ''
  if (country != null && country !== '' && stripeConnectCountry(requestedCountry).code !== requestedCountry) {
    return { status: 400, body: { error: 'Choose a country.' } }
  }
  const identityCountry = requestedCountry || DEFAULT_STRIPE_CONNECT_COUNTRY

  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  let account = await adoptExistingAccount(admin, auth.user.id)
  if (!account) {
    const created = await stripeState.stripe.v2.core.accounts.create(
      userConnectAccountCreate({
        displayName: await profileDisplayName(admin, auth.user),
        contactEmail: auth.user?.email,
        userId: auth.user.id,
        country: identityCountry
      })
    )
    account = await refreshConnectAccount(stripeState.stripe, admin, created.id, { userId: auth.user.id })
  } else {
    account = await refreshConnectAccount(stripeState.stripe, admin, account.stripe_account_id, { userId: auth.user.id })
  }

  const link = await stripeState.stripe.v2.core.accountLinks.create({
    account: account.stripe_account_id,
    use_case: {
      type: 'account_onboarding',
      account_onboarding: {
        refresh_url: `${origin}/profile/stripe-return?refresh=1`,
        return_url: `${origin}/profile/stripe-return`,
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

export async function refreshConnectStatus({ accessToken }) {
  const admin = adminClient()
  if (!admin) return { status: 503, body: { error: 'Payment setup is not configured.' } }

  const auth = await requireUser(accessToken)
  if (auth.error) return auth.error

  const stripeState = getStripe()
  const existing = await adoptExistingAccount(admin, auth.user.id)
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
    account = await refreshConnectAccount(stripeState.stripe, admin, existing.stripe_account_id, { userId: auth.user.id })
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
      origin: requestOrigin(req),
      country: body.country
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe connect error:', error)
    res.status(500).json({ error: publicStripeError(error, 'Could not start Stripe onboarding.') })
  }
}
