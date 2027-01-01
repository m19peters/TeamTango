<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Payments" />
      <div class="card space-y-3" data-testid="training-payments-status">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Payments</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading payments...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else-if="membership.isStaff">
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
        <p v-else class="text-sm text-gray-600 dark:text-gray-300">
          A confirmed spot is charged. A wait-list signup is not charged.
        </p>
      </div>

      <div v-if="!loading && !errorMessage" class="space-y-2" data-testid="training-payments-list">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Player payments</h2>
        <div
          v-for="card in playerCards"
          :key="card.playerId"
          class="card !p-3 sm:!p-4 space-y-2"
          :data-testid="`training-player-card-${card.playerId}`"
        >
          <p class="font-medium text-gray-900 dark:text-gray-100" :data-testid="`training-player-name-${card.playerId}`">{{ card.playerName }}</p>
          <table class="w-full table-fixed text-sm" :data-testid="`training-player-table-${card.playerId}`">
            <thead>
              <tr class="text-left text-xs text-gray-500 dark:text-gray-400">
                <th class="py-1 pr-2 font-medium">Item</th>
                <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Paid</th>
                <th class="py-1 px-1 font-medium text-right w-16 sm:w-20">Due</th>
                <th class="py-1 pl-1 w-9"><span class="sr-only">Actions</span></th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="row in card.items"
                :key="row.id"
                class="border-t border-gray-100 dark:border-slate-700 align-top"
                :data-testid="`training-payment-${row.id}`"
              >
                <td class="py-2 pr-2 min-w-0">
                  <p class="font-medium text-gray-900 dark:text-gray-100 break-words">{{ row.eventLabel }}</p>
                  <p v-if="row.amountOverrideCents != null" class="text-[11px] leading-4 text-gray-500">Amount {{ formatDueCents(row.amountCents) }}</p>
                  <p v-if="row.status !== 'unpaid'" class="text-[11px] leading-4 text-gray-500">{{ statusLabel(row.status) }}</p>
                  <p v-if="row.paidAt" class="text-[11px] leading-4 text-gray-500" data-testid="training-payment-time">{{ formatPaymentTime(row.paidAt) }}</p>
                </td>
                <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`training-player-paid-${row.id}`">{{ formatTableCents(paidCents(row)) }}</td>
                <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap" :data-testid="`training-player-due-${row.id}`">{{ formatTableCents(dueCents(row)) }}</td>
                <td class="py-1 pl-1 text-right">
                  <div
                    v-if="hasItemMenu(row)"
                    class="relative row-menu-root inline-flex"
                    @click.stop
                  >
                    <button
                      type="button"
                      class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                      :aria-label="`Actions for ${row.eventLabel}`"
                      :aria-expanded="openMenuId === row.id"
                      aria-haspopup="menu"
                      :data-testid="`training-payment-menu-button-${row.id}`"
                      @click="toggleMenu(row.id, $event)"
                    >
                      <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                        <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                      </svg>
                    </button>
                    <div
                      v-if="openMenuId === row.id"
                      class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                      :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                      role="menu"
                      :data-testid="`training-payment-menu-${row.id}`"
                    >
                      <button
                        v-if="canCopyLink(row)"
                        type="button"
                        class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                        role="menuitem"
                        :data-testid="`training-payment-copy-${row.id}`"
                        @click="copyFromMenu(row)"
                      >
                        Copy link
                      </button>
                      <button
                        v-if="canEditAmount(row)"
                        type="button"
                        class="block w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                        role="menuitem"
                        :data-testid="`training-payment-edit-${row.id}`"
                        @click="openEdit(row)"
                      >
                        Edit
                      </button>
                      <button
                        v-if="canRefund(row)"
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
                </td>
              </tr>
              <tr class="border-t border-gray-200 dark:border-slate-600 font-medium" :data-testid="`training-player-total-${card.playerId}`">
                <td class="py-2 pr-2">Total</td>
                <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.paidCents) }}</td>
                <td class="py-2 px-1 text-right tabular-nums whitespace-nowrap">{{ formatTableCents(card.dueCents) }}</td>
                <td class="py-1 pl-1 text-right">
                  <div
                    v-if="canPayAll(card)"
                    class="relative row-menu-root inline-flex"
                    @click.stop
                  >
                    <button
                      type="button"
                      class="p-1 rounded-md text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
                      :aria-label="`Actions for ${card.playerName} total`"
                      :aria-expanded="openMenuId === `total-${card.playerId}`"
                      aria-haspopup="menu"
                      :data-testid="`training-player-total-menu-button-${card.playerId}`"
                      @click="toggleMenu(`total-${card.playerId}`, $event)"
                    >
                      <svg viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
                        <path stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16" />
                      </svg>
                    </button>
                    <div
                      v-if="openMenuId === `total-${card.playerId}`"
                      class="absolute right-0 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
                      :class="menuOpensUp ? 'bottom-full mb-1' : 'mt-1'"
                      role="menu"
                      :data-testid="`training-player-total-menu-${card.playerId}`"
                    >
                      <button
                        type="button"
                        class="flex w-full items-center gap-2 text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
                        role="menuitem"
                        :data-testid="`training-player-pay-all-${card.playerId}`"
                        :disabled="Boolean(payingId)"
                        :aria-busy="payingId === `all-${card.playerId}`"
                        @click="payAllFromMenu(card)"
                      >
                        <CheckoutOpeningLabel v-if="payingId === `all-${card.playerId}`" />
                        <template v-else>Pay all in full</template>
                      </button>
                    </div>
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <p v-if="!playerCards.length" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="training-payments-empty">
          No payments yet.
        </p>
      </div>
    </div>
    <CheckoutOpeningOverlay :show="Boolean(payingId)" />

    <div v-if="editTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="editCrumbs"
          current="Edit"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Edit amount</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          {{ editTarget.playerName }} · {{ editTarget.eventLabel }}
        </p>
        <label class="block text-sm mb-6">
          Amount for this player
          <input
            v-model="playerAmounts[editTarget.id]"
            class="input-field mt-1"
            type="number"
            min="0"
            step="0.01"
            :data-testid="`training-player-amount-${editTarget.id}`"
          />
        </label>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="editBusy" @click="editTarget = null">Cancel</button>
          <button
            type="button"
            class="btn btn-primary flex-1"
            :disabled="editBusy"
            :data-testid="`training-player-amount-save-${editTarget.id}`"
            @click="savePlayerAmount(editTarget)"
          >
            {{ editBusy ? 'Saving...' : 'Save amount' }}
          </button>
        </div>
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
          {{ refundTarget.playerName }} · {{ formatDueCents(refundTarget.amountCents) }} will be refunded on the trainer Stripe account.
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
import CheckoutOpeningLabel from '../components/CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from '../components/CheckoutOpeningOverlay.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { confirmCheckout, loadCheckoutStatus, loadTrainerPayments, openTrainerDashboard, refundSignup, startCheckout } from '../services/trainingPayments.js'
import { setTrainingRegistrationAmount } from '../services/assignmentPayments.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'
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
const editBusy = ref(false)
const payingId = ref('')
const errorMessage = ref('')
const openMenuId = ref(null)
const menuOpensUp = ref(false)
const refundTarget = ref(null)
const editTarget = ref(null)
const status = reactive({
  connected: false,
  chargesEnabled: false,
  stripeError: '',
  canSetAmount: false,
  canRefund: false,
  payments: []
})
const playerAmounts = reactive({})

const refundCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!refundBusy.value) refundTarget.value = null } }
])
const editCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!editBusy.value) editTarget.value = null } }
])
const playerCards = computed(() => {
  const cards = new Map()
  for (const row of status.payments) {
    const playerId = row.playerId || row.id
    if (!cards.has(playerId)) {
      cards.set(playerId, {
        playerId,
        playerName: row.playerName,
        items: [],
        paidCents: 0,
        dueCents: 0
      })
    }
    const card = cards.get(playerId)
    card.items.push(row)
    card.paidCents += paidCents(row)
    card.dueCents += dueCents(row)
  }
  return [...cards.values()]
    .map(card => ({
      ...card,
      items: [...card.items].sort((left, right) => String(left.eventLabel || '').localeCompare(String(right.eventLabel || '')))
    }))
    .sort((left, right) => String(left.playerName || '').localeCompare(String(right.playerName || '')))
})

const statusLabel = (value) => (value === 'refunded' ? 'Refunded' : value === 'paid' ? 'Paid' : 'Unpaid')
const remainingCents = (row) => Math.max(Number(row?.amountCents) || 0, 0)
const paidCents = (row) => {
  if (row?.status === 'refunded') return 0
  if (row?.status === 'paid') return remainingCents(row)
  return 0
}
const dueCents = (row) => (row?.status === 'unpaid' ? remainingCents(row) : 0)
const canRefund = (row) => (
  membership.isHeadTrainer
  && status.canRefund
  && row?.status === 'paid'
  && row?.eventId
  && row?.playerId
)
const canCopyLink = (row) => row?.status === 'unpaid' && Boolean(row?.registrationId) && remainingCents(row) >= 50
const canEditAmount = (row) => status.canSetAmount && row?.status === 'unpaid' && Boolean(row?.registrationId)
const hasItemMenu = (row) => canCopyLink(row) || canEditAmount(row) || canRefund(row)
const canPaySession = (row) => (
  Boolean(row?.linkedToViewer)
  && row?.status === 'unpaid'
  && remainingCents(row) >= 50
  && status.chargesEnabled
)
const canPayAll = (card) => (card?.items || []).some(row => canPaySession(row))
  && (card?.items || []).filter(row => canPaySession(row)).reduce((sum, row) => sum + remainingCents(row), 0) >= 50

const formatDueCents = (cents) => {
  const amount = Number(cents || 0) / 100
  if (!Number.isFinite(amount) || amount <= 0) return 'Free'
  return `$${amount.toFixed(2).replace(/\.00$/, '')}`
}
const formatTableCents = (cents) => {
  const amount = Number(cents || 0) / 100
  if (!Number.isFinite(amount) || amount <= 0) return '$0'
  return `$${amount.toFixed(2).replace(/\.00$/, '')}`
}

const toggleMenu = (rowId, event) => {
  if (openMenuId.value === rowId) {
    openMenuId.value = null
    return
  }
  const rect = event?.currentTarget?.getBoundingClientRect?.()
  menuOpensUp.value = Boolean(rect && window.innerHeight - rect.bottom < 200)
  openMenuId.value = rowId
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}

const askRefund = (row) => {
  openMenuId.value = null
  refundTarget.value = row
}
const openEdit = (row) => {
  openMenuId.value = null
  if (playerAmounts[row.id] == null) {
    playerAmounts[row.id] = row.amountDue == null ? '' : String(row.amountDue)
  }
  editTarget.value = row
}
const copyFromMenu = async (row) => {
  openMenuId.value = null
  await copyLink(row)
}
const payAllFromMenu = async (card) => {
  openMenuId.value = null
  await payAll(card)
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
  if (!membership.isStaff && !membership.isPlayerSide) {
    router.replace('/home')
    return ''
  }
  return viewingAsTeamStore.selectedTrainingId
}

const confirmReturnedCheckout = async (trainingId) => {
  const sessionId = String(route.query.session_id || '')
  if (!sessionId || !trainingId) return
  try {
    await confirmCheckout({ sessionId, trainingId })
  } catch {
    // The webhook can still mark the sessions paid if this confirm call fails.
  }
}

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    const trainingId = await ensureTraining()
    if (!trainingId) return
    await confirmReturnedCheckout(trainingId)
    if (membership.isStaff) {
      const result = await loadTrainerPayments(trainingId)
      status.connected = Boolean(result.connected)
      status.chargesEnabled = Boolean(result.chargesEnabled)
      status.stripeError = result.stripeError || ''
      status.canSetAmount = Boolean(result.canSetAmount)
      status.canRefund = Boolean(result.canRefund)
      status.payments = result.payments || []
    } else {
      const [result, checkout] = await Promise.all([
        loadTrainerPayments(trainingId),
        loadCheckoutStatus(trainingId)
      ])
      status.connected = Boolean(checkout.connected)
      status.chargesEnabled = Boolean(checkout.chargesEnabled)
      status.stripeError = result.stripeError || ''
      status.canSetAmount = false
      status.canRefund = false
      status.payments = result.payments || []
    }
    for (const row of status.payments) {
      playerAmounts[row.id] = row.amountDue == null ? String((Number(row.amountCents) || 0) / 100) : String(row.amountDue)
    }
  } catch (error) {
    errorMessage.value = error.message || 'Could not load payments.'
    status.payments = []
  } finally {
    loading.value = false
  }
}

const copyLink = async (row) => {
  if (!row?.payToken) return
  const link = `${window.location.origin}/training/pay/${row.payToken}`
  try {
    await navigator.clipboard.writeText(link)
    notificationStore.success('Pay link copied', 'The pay link is on the clipboard.')
  } catch {
    notificationStore.error('Could Not Copy Link', 'The pay link could not be copied.')
  }
}

const savePlayerAmount = async (row) => {
  editBusy.value = true
  try {
    await setTrainingRegistrationAmount(row.registrationId, playerAmounts[row.id])
    notificationStore.success('Amount saved', `${row.playerName} now owes ${formatDueCents(Math.round(Number(playerAmounts[row.id] || 0) * 100))}.`)
    editTarget.value = null
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Amount', error.message)
  } finally {
    editBusy.value = false
  }
}

const payAll = async (card) => {
  payingId.value = `all-${card.playerId}`
  let leaving = false
  try {
    const result = await startCheckout({
      payAll: true,
      trainingId: viewingAsTeamStore.selectedTrainingId,
      playerId: card.playerId
    })
    if (leaveForCheckout(result.url)) {
      leaving = true
      return
    }
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    if (!leaving) payingId.value = ''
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
