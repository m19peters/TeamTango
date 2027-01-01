import { accessTokenFrom, publicStripeError, readJsonBody, requestOrigin } from '../../lib/stripe-lib.js'
import { createOwnDashboardLink, createTrainerDashboardLink } from './payments.js'

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const result = body.trainingId
      ? await createTrainerDashboardLink({
        accessToken: accessTokenFrom(req),
        trainingId: body.trainingId,
        origin: requestOrigin(req)
      })
      : await createOwnDashboardLink({
        accessToken: accessTokenFrom(req),
        origin: requestOrigin(req)
      })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe dashboard error:', error)
    res.status(500).json({ error: publicStripeError(error, 'Could not open the Stripe dashboard.') })
  }
}
