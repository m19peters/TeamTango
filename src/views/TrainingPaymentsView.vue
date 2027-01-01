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
            v-if="membership.isHeadTrainer && !status.chargesEnabled"
            type="button"
            class="btn btn-secondary text-sm"
            data-testid="training-payments-profile-stripe"
            @click="openProfile"
          >
            Connect Stripe on Profile
          </button>
          <button
            v-if="membership.isHeadTrainer && status.connected"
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
          class="card flex items-start justify-between gap-3"
          :data-testid="`training-payment-${row.id}`"
        >
          <div class="space-y-1 min-w-0">
            <p class="font-medium">{{ row.playerName }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.eventLabel }}</p>
            <p class="text-sm">{{ formatAmount(row) }} · {{ statusLabel(row.status) }}</p>
            <p v-if="row.paidAt" class="text-xs text-gray-500" data-testid="training-payment-time">{{ formatPaymentTime(row.paidAt) }}</p>
            <button
              v-if="canCopyLink(row)"
              type="button"
              class="btn btn-secondary text-xs"
              :data-testid="`training-payment-copy-${row.id}`"
              @click="copyLink(row)"
            >
              Copy pay link
            </button>
            <div v-if="status.canSetAmount && row.status === 'unpaid' && row.registrationId" class="flex flex-wrap items-end gap-2 pt-1">
              <label class="text-sm">
                Amount for this player
                <input v-model="playerAmounts[row.id]" class="input-field mt-1" type="number" min="0" step="0.01" :data-testid="`training-player-amount-${row.id}`" />
              </label>
              <button type="button" class="btn btn-secondary text-xs" :data-testid="`training-player-amount-save-${row.id}`" @click="savePlayerAmount(row)">Save amount</button>
            </div>
          </div>
          <div
            v-if="canRefund(row)"
            class="relative row-menu-root shrink-0"
            :data-testid="`training-payment-menu-${row.id}`"
            @click.stop
          >
            <button
              type="button"
              class="p-1 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
              :aria-label="`Payment actions for ${row.playerName}`"
              :aria-expanded="openMenuId === row.id"
              aria-haspopup="menu"
              :data-testid="`training-payment-menu-button-${row.id}`"
              @click="toggleMenu(row.id)"
            >
              <svg viewBox="0 0 24 24" class="w-5 h-5" fill="currentColor" aria-hidden="true">
                <circle cx="6" cy="12" r="1.6" />
                <circle cx="12" cy="12" r="1.6" />
                <circle cx="18" cy="12" r="1.6" />
              </svg>
            </button>
            <div
              v-if="openMenuId === row.id"
              class="absolute right-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
              role="menu"
              :data-testid="`training-payment-menu-panel-${row.id}`"
            >
              <button
                type="button"
                class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                role="menuitem"
                data-testid="training-payment-refund"
                :disabled="refundBusy"
                @click="askRefund(row)"
              >
                Refund
              </button>
            </div>
          </div>
        </div>
        <p v-if="!status.payments.length" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="training-payments-empty">
          No payments yet.
        </p>
      </div>
    </div>

    <div v-if="refundTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="refundCrumbs"
          current="Refund"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Refund this payment?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ refundTarget.playerName }} · {{ formatAmount(refundTarget) }} will be refunded on the trainer Stripe account.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="refundBusy" @click="refundTarget = null">Cancel</button>
          <button
            type="button"
            class="btn flex-1 bg-red-600 text-white"
            :disabled="refundBusy"
            data-testid="training-payment-refund-confirm"
            @click="confirmRefund"
          >
            {{ refundBusy ? 'Refunding...' : 'Refund' }}
          </button>
        </div>
      </div>
    </div>

  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { loadTrainerPayments, openTrainerDashboard, payLinkFor, refundSignup } from '../services/trainingPayments.js'
import { setTrainingRegistrationAmount } from '../services/assignmentPayments.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import { formatPaymentTime } from '../utils/trainingFormat.js'

const route = useRoute()
const router = useRouter()
const viewingAsTeamStore = useViewingAsTeamStore()
const membership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const notificationStore = useNotificationStore()
const { assignmentCrumbs, openProfile } = usePageBreadcrumbs()

const loading = ref(true)
const dashboardBusy = ref(false)
const refundBusy = ref(false)
const errorMessage = ref('')
const openMenuId = ref(null)
const refundTarget = ref(null)
const status = reactive({
  connected: false,
  chargesEnabled: false,
  stripeError: '',
  canSetAmount: false,
  payments: []
})
const playerAmounts = reactive({})

const refundCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!refundBusy.value) refundTarget.value = null } }
])

const formatAmount = (row) => {
  const amount = Number(row.amountCents || 0) / 100
  const currency = String(row.currency || 'usd').toUpperCase()
  try {
    return new Intl.NumberFormat(undefined, { style: 'currency', currency }).format(amount)
  } catch {
    return `$${amount.toFixed(2)}`
  }
}

const statusLabel = (value) => (value === 'refunded' ? 'Refunded' : value === 'paid' ? 'Paid' : 'Unpaid')

const canRefund = (row) => (
  membership.isHeadTrainer
  && row?.status === 'paid'
  && row?.eventId
  && row?.playerId
)
const canCopyLink = (row) => row?.status === 'unpaid' && Boolean(row?.registrationId)

const toggleMenu = (rowId) => {
  openMenuId.value = openMenuId.value === rowId ? null : rowId
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}

const askRefund = (row) => {
  openMenuId.value = null
  refundTarget.value = row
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
  if (!membership.isStaff) {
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
    status.canSetAmount = Boolean(result.canSetAmount)
    status.payments = result.payments || []
    for (const row of status.payments) {
      playerAmounts[row.id] = String((Number(row.amountCents) || 0) / 100)
    }
  } catch (error) {
    errorMessage.value = error.message || 'Could not load payments.'
    status.payments = []
  } finally {
    loading.value = false
  }
}

const copyLink = async (row) => {
  if (!row?.registrationId) return
  const link = await payLinkFor(row.registrationId)
  if (!link) return
  try {
    await navigator.clipboard.writeText(link)
    notificationStore.success('Pay link copied', 'The pay link is on the clipboard.')
  } catch {
    notificationStore.success('Pay link', link)
  }
}

const savePlayerAmount = async (row) => {
  try {
    await setTrainingRegistrationAmount(row.registrationId, playerAmounts[row.id])
    notificationStore.success('Amount saved', `${row.playerName} now owes ${formatAmount({ amountCents: Math.round(Number(playerAmounts[row.id] || 0) * 100) })}.`)
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Amount', error.message)
  }
}

const confirmRefund = async () => {
  const row = refundTarget.value
  if (!row?.eventId || !row?.playerId) return
  refundBusy.value = true
  try {
    const result = await refundSignup({ eventId: row.eventId, playerId: row.playerId, headOnly: true })
    if (!result.refunded) {
      notificationStore.error('Could Not Refund', 'This payment could not be refunded.')
      return
    }
    notificationStore.success('Refunded', `${row.playerName} was refunded.`)
    refundTarget.value = null
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Refund', error.message)
  } finally {
    refundBusy.value = false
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

onMounted(() => {
  document.addEventListener('click', onDocumentClick)
  reload()
})
onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
watch(() => viewingAsTeamStore.selectedTrainingId, (id) => {
  if (id) reload()
})
</script>
