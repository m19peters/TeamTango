import { fileURLToPath, URL } from 'node:url'

import { defineConfig, loadEnv } from 'vite'
import vue from '@vitejs/plugin-vue'
import vueDevTools from 'vite-plugin-vue-devtools'
import { loadPlaceDetails, searchPlaces } from './api/places.js'
import { startConnectOnboarding, refreshConnectStatus } from './api/stripe/connect.js'
import { loadTrainerPaymentStatus, createTrainerDashboardLink, createOwnDashboardLink } from './api/stripe/payments.js'
import { loadTeamPaymentStatus, loadTournamentPaymentStatus } from './api/stripe/assignment-payments.js'
import { createTrainingCheckout, confirmTrainingCheckout, createTrainingPayAllCheckout } from './api/training-checkout.js'
import { refundTrainingPayment } from './api/training-refund.js'
import { createTeamCheckout, confirmTeamCheckout, refundTeamPayment, cancelTeamInstallments, createTeamPayAllCheckout } from './api/team-checkout.js'
import { createTournamentCheckout, confirmTournamentCheckout, refundTournamentPayment, createTournamentPayAllCheckout } from './api/tournament-checkout.js'
import { handleStripeWebhook } from './api/stripe/webhook.js'

function applyServerEnv(mode) {
  const env = loadEnv(mode, process.cwd(), '')
  for (const [key, value] of Object.entries(env)) {
    if (process.env[key] == null) process.env[key] = value
  }
}

async function readBuffer(req) {
  const chunks = []
  for await (const chunk of req) chunks.push(chunk)
  return Buffer.concat(chunks)
}

function sendJson(res, status, body) {
  res.statusCode = status
  res.setHeader('Content-Type', 'application/json')
  res.end(JSON.stringify(body))
}

function accessToken(req) {
  const header = req.headers.authorization || ''
  return header.startsWith('Bearer ') ? header.slice(7) : ''
}

function originFrom(req) {
  return req.headers.origin || `http://${req.headers.host || 'localhost:5173'}`
}

function apiPlugin() {
  return {
    name: 'team-tango-api',
    configureServer(server) {
      server.middlewares.use(async (req, res, next) => {
        const url = req.url?.split('?')[0] || ''
        if (!url.startsWith('/api/')) {
          next()
          return
        }

        try {
          if (url === '/api/places') {
            if (req.method !== 'POST') {
              sendJson(res, 405, { error: 'Use POST.' })
              return
            }
            const body = JSON.parse((await readBuffer(req)).toString('utf8') || '{}')
            const result = body.placeId
              ? await loadPlaceDetails({ placeId: body.placeId, accessToken: accessToken(req) })
              : await searchPlaces({ query: body.query, accessToken: accessToken(req) })
            sendJson(res, result.status, result.body)
            return
          }

          if (url === '/api/stripe/webhook') {
            if (req.method !== 'POST') {
              sendJson(res, 405, { error: 'Use POST.' })
              return
            }
            const rawBody = await readBuffer(req)
            const result = await handleStripeWebhook({
              rawBody,
              signature: req.headers['stripe-signature']
            })
            sendJson(res, result.status, result.body)
            return
          }

          if (req.method !== 'POST') {
            sendJson(res, 405, { error: 'Use POST.' })
            return
          }

          const body = JSON.parse((await readBuffer(req)).toString('utf8') || '{}')
          const token = accessToken(req)
          let result = null
          if (url === '/api/stripe/connect') {
            result = await startConnectOnboarding({
              accessToken: token,
              origin: originFrom(req),
              country: body.country
            })
          } else if (url === '/api/stripe/status') {
            result = await refreshConnectStatus({ accessToken: token })
          } else if (url === '/api/stripe/payments') {
            result = await loadTrainerPaymentStatus({ accessToken: token, trainingId: body.trainingId })
          } else if (url === '/api/stripe/dashboard') {
            result = body.trainingId
              ? await createTrainerDashboardLink({
                accessToken: token,
                trainingId: body.trainingId,
                origin: originFrom(req)
              })
              : await createOwnDashboardLink({
                accessToken: token,
                origin: originFrom(req)
              })
          } else if (url === '/api/training-checkout') {
            result = body.sessionId
              ? await confirmTrainingCheckout({
                accessToken: token,
                sessionId: body.sessionId,
                token: body.token,
                registrationId: body.registrationId,
                trainingId: body.trainingId
              })
              : body.payAll
                ? await createTrainingPayAllCheckout({
                  accessToken: token,
                  trainingId: body.trainingId,
                  playerId: body.playerId,
                  origin: originFrom(req)
                })
                : await createTrainingCheckout({
                  accessToken: token,
                  registrationId: body.registrationId,
                  token: body.token,
                  origin: originFrom(req)
                })
          } else if (url === '/api/training-refund') {
            result = await refundTrainingPayment({
              accessToken: token,
              eventId: body.eventId,
              playerId: body.playerId,
              headOnly: Boolean(body.headOnly)
            })
          } else if (url === '/api/stripe/assignment-payments') {
            result = body.tournamentId
              ? await loadTournamentPaymentStatus({
                accessToken: token,
                tournamentId: body.tournamentId,
                teamId: body.teamId
              })
              : await loadTeamPaymentStatus({
                accessToken: token,
                teamId: body.teamId
              })
          } else if (url === '/api/team-checkout') {
            result = body.cancelInstallments
              ? await cancelTeamInstallments({
                accessToken: token,
                paymentId: body.paymentId
              })
              : body.sessionId
                ? await confirmTeamCheckout({
                  accessToken: token,
                  sessionId: body.sessionId,
                  token: body.token,
                  paymentId: body.paymentId,
                  teamId: body.teamId
                })
                : body.payAll
                  ? await createTeamPayAllCheckout({
                    accessToken: token,
                    teamId: body.teamId,
                    playerId: body.playerId,
                    origin: originFrom(req)
                  })
                  : await createTeamCheckout({
                    accessToken: token,
                    paymentId: body.paymentId,
                    token: body.token,
                    origin: originFrom(req),
                    installments: Boolean(body.installments)
                  })
          } else if (url === '/api/team-refund') {
            result = await refundTeamPayment({
              accessToken: token,
              paymentId: body.paymentId,
              directorOnly: Boolean(body.directorOnly)
            })
          } else if (url === '/api/tournament-checkout') {
            result = body.sessionId
              ? await confirmTournamentCheckout({
                accessToken: token,
                sessionId: body.sessionId,
                token: body.token,
                paymentId: body.paymentId,
                tournamentId: body.tournamentId
              })
              : body.payAll
                ? await createTournamentPayAllCheckout({
                  accessToken: token,
                  tournamentId: body.tournamentId,
                  teamId: body.teamId,
                  origin: originFrom(req)
                })
                : await createTournamentCheckout({
                  accessToken: token,
                  paymentId: body.paymentId,
                  token: body.token,
                  origin: originFrom(req)
                })
          } else if (url === '/api/tournament-refund') {
            result = await refundTournamentPayment({
              accessToken: token,
              paymentId: body.paymentId,
              tournamentId: body.tournamentId,
              teamId: body.teamId,
              directorOnly: Boolean(body.directorOnly)
            })
          }

          if (!result) {
            next()
            return
          }
          sendJson(res, result.status, result.body)
        } catch (error) {
          console.error('Local API error:', error)
          sendJson(res, 500, { error: 'Request failed.' })
        }
      })
    }
  }
}

// https://vite.dev/config/
export default defineConfig(({ mode }) => {
  applyServerEnv(mode)
  return {
    plugins: [
      vue(),
      vueDevTools(),
      apiPlugin(),
    ],
    resolve: {
      alias: {
        '@': fileURLToPath(new URL('./src', import.meta.url))
      },
    },
    build: {
      target: 'esnext',
      minify: 'esbuild',
      rollupOptions: {
        output: {
          manualChunks: undefined,
        },
      },
    },
    optimizeDeps: {
      include: ['@supabase/supabase-js'],
    },
    define: {
      global: 'globalThis',
    },
  }
})
