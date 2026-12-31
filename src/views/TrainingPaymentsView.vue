<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Payments" />
      <div class="card space-y-3" data-testid="training-payments-status">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Payments</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading payments...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else>
          <p class="text-sm" data-testid="training-payments-connected">
            Stripe connected: {{ status.connected ? 'Yes' : 'No' }}
          </p>
          <p class="text-sm" data-testid="training-payments-charges">
            Charges enabled: {{ status.chargesEnabled ? 'Yes' : 'No' }}
          </p>
          <p v-if="!status.chargesEnabled" class="text-sm text-gray-600 dark:text-gray-300">
            Paid checkout stays off until this Stripe account can accept charges.
          </p>
          <p
            v-if="status.stripeError && status.stripeError !== 'Stripe is not configured.'"
            class="text-sm text-gray-600 dark:text-gray-300"
            data-testid="training-payments-stripe-error"
          >
            {{ status.stripeError }}
          </p>
          <button
            v-if="status.connected"
            type="button"
            class="btn btn-secondary text-sm"
            data-testid="training-payments-dashboard"
            :disabled="dashboardBusy"
            @click="openDashboard"
          >
            {{ dashboardBusy ? 'Opening Stripe...' : 'Open Stripe dashboard' }}
          </button>
        </template>
      </div>

      <div v-if="!loading && !errorMessage" class="space-y-2" data-testid="training-payments-list">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Recent payments</h2>
        <div
          v-for="row in status.payments"
          :key="row.id"
          class="card space-y-1"
          :data-testid="`training-payment-${row.id}`"
        >
          <p class="font-medium">{{ row.playerName }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.eventLabel }}</p>
          <p class="text-sm">{{ formatAmount(row) }} · {{ statusLabel(row.status) }}</p>
          <p class="text-xs text-gray-500">{{ formatPaidAt(row.paidAt) }}</p>
        </div>
        <p v-if="!status.payments.length" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="training-payments-empty">
          No payments yet.
        </p>
      </div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { loadTrainerPayments, openTrainerDashboard } from '../services/trainingPayments.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'

const route = useRoute()
const router = useRouter()
const viewingAsTeamStore = useViewingAsTeamStore()
const membership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const notificationStore = useNotificationStore()
const { assignmentCrumbs } = usePageBreadcrumbs()

const loading = ref(true)
const dashboardBusy = ref(false)
const errorMessage = ref('')
const status = reactive({
  connected: false,
  chargesEnabled: false,
  stripeError: '',
  payments: []
})

const formatAmount = (row) => {
  const amount = Number(row.amountCents || 0) / 100
  const currency = String(row.currency || 'usd').toUpperCase()
  try {
    return new Intl.NumberFormat(undefined, { style: 'currency', currency }).format(amount)
  } catch {
    return `$${amount.toFixed(2)}`
  }
}

const statusLabel = (value) => (value === 'refunded' ? 'Refunded' : 'Paid')

const formatPaidAt = (value) => {
  if (!value) return ''
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value
  return date.toLocaleString()
}

const ensureTraining = async () => {
  const queryId = String(route.query.training || '')
  if (queryId) {
    await trainingStore.loadTraining(queryId)
    viewingAsTeamStore.setViewingAsTraining(queryId)
  }
  if (!viewingAsTeamStore.selectedTrainingId) {
    router.replace('/training')
    return ''
  }
  await membership.load()
  if (!membership.isHeadTrainer) {
    router.replace('/home')
    return ''
  }
  return viewingAsTeamStore.selectedTrainingId
}

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    const trainingId = await ensureTraining()
    if (!trainingId) return
    const result = await loadTrainerPayments(trainingId)
    status.connected = Boolean(result.connected)
    status.chargesEnabled = Boolean(result.chargesEnabled)
    status.stripeError = result.stripeError || ''
    status.payments = result.payments || []
  } catch (error) {
    errorMessage.value = error.message || 'Could not load payments.'
    status.payments = []
  } finally {
    loading.value = false
  }
}

const openDashboard = async () => {
  const trainingId = viewingAsTeamStore.selectedTrainingId
  if (!trainingId) return
  dashboardBusy.value = true
  try {
    const result = await openTrainerDashboard(trainingId)
    if (result.url) window.location.assign(result.url)
  } catch (error) {
    notificationStore.error('Could Not Open Stripe', error.message)
  } finally {
    dashboardBusy.value = false
  }
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, (id) => {
  if (id) reload()
})
</script>
