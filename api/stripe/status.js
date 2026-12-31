import { accessTokenFrom, publicStripeError, readJsonBody } from '../stripe-lib.js'
import { refreshConnectStatus } from './connect.js'

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Use POST.' })
    return
  }
  try {
    const body = await readJsonBody(req)
    const result = await refreshConnectStatus({
      accessToken: accessTokenFrom(req),
      trainingId: body.trainingId
    })
    res.status(result.status).json(result.body)
  } catch (error) {
    console.error('Stripe status error:', error)
    res.status(500).json({ error: publicStripeError(error, 'Could not refresh Stripe status.') })
  }
}
