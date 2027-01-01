<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Payments" />
      <div class="card space-y-3" data-testid="assignment-payments-status">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Payments</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading payments...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else>
          <template v-if="kind === 'team'">
            <p class="text-sm" data-testid="team-amount-due">
              Amount due per roster player: {{ formatMoney(status.amountDue) }}
            </p>
            <p class="text-sm text-gray-600 dark:text-gray-300">
              This amount is private to the team. It is not shown on the public team page.
            </p>
          </template>
          <template v-else>
            <p class="text-sm" data-testid="tournament-deposit-amount">Deposit: {{ formatMoney(status.depositAmount) }}</p>
            <p class="text-sm" data-testid="tournament-full-amount">Full amount: {{ formatMoney(status.fullAmount) }}</p>
            <p class="text-sm" data-testid="tournament-balance-due">
              Full amount due: {{ status.balanceDueDate || 'No date set' }}
            </p>
            <p class="text-sm text-gray-600 dark:text-gray-300">
              A confirmed team pays the deposit first, then the rest by that date.
            </p>
          </template>
          <template v-if="staffViewer">
            <p class="text-sm" data-testid="assignment-payments-connected">
              Stripe connected: {{ status.connected ? 'Yes' : 'No' }}
            </p>
            <p class="text-sm" data-testid="assignment-payments-charges">
              Charges enabled: {{ status.chargesEnabled ? 'Yes' : 'No' }}
            </p>
            <p v-if="!status.chargesEnabled" class="text-sm text-gray-600 dark:text-gray-300">
              Paid checkout stays off until the director Stripe account can accept charges.
            </p>
            <p
              v-if="status.stripeError && status.stripeError !== 'Stripe is not configured.'"
              class="text-sm text-gray-600 dark:text-gray-300"
            >
              {{ status.stripeError }}
            </p>
            <button
              v-if="status.canManageSetup && !status.chargesEnabled"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="assignment-payments-profile-stripe"
              @click="openProfile"
            >
              Connect Stripe on Profile
            </button>
            <button
              v-if="status.canManageSetup && status.connected"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="assignment-payments-dashboard"
              :disabled="dashboardBusy"
              @click="openDashboard"
            >
              {{ dashboardBusy ? 'Opening Stripe...' : 'Open Stripe dashboard' }}
            </button>
          </template>
          <label class="block text-sm">
            Filter
            <select v-model="statusFilter" class="input-field mt-1" data-testid="assignment-payments-filter">
              <option value="all">All</option>
              <option value="unpaid">Unpaid</option>
              <option value="paid">Paid</option>
              <option value="refunded">Refunded</option>
            </select>
          </label>
        </template>
      </div>

      <div v-if="!loading && !errorMessage" class="space-y-2" data-testid="assignment-payments-list">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
          {{ kind === 'team' ? 'Roster payments' : 'Team payments' }}
        </h2>
        <div
          v-for="row in visiblePayments"
          :key="row.id"
          class="card flex items-start justify-between gap-3"
          :data-testid="`assignment-payment-${row.id}`"
        >
          <div class="space-y-1 min-w-0">
            <p class="font-medium">{{ row.playerName }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.eventLabel }}</p>
            <p class="text-sm">{{ formatCents(row.amountCents) }} · {{ statusLabel(row.status) }}</p>
            <p v-if="kind === 'team' && row.onRoster === false" class="text-xs text-gray-500">No longer on the roster</p>
            <p v-if="row.paidAt" class="text-xs text-gray-500">{{ formatPaymentTime(row.paidAt) }}</p>
            <p v-if="payLink(row)" class="text-xs break-all">Pay link: {{ payLink(row) }}</p>
            <div class="flex flex-wrap gap-2 pt-1">
              <button
                v-if="canPay(row)"
                type="button"
                class="btn btn-primary text-xs"
                :data-testid="`assignment-payment-pay-${row.id}`"
                :disabled="payingId === row.id"
                @click="pay(row)"
              >
                {{ payingId === row.id ? 'Opening checkout...' : 'Pay' }}
              </button>
              <button
                v-if="canCopyLink(row)"
                type="button"
                class="btn btn-secondary text-xs"
                @click="copyLink(row)"
              >
                Copy pay link
              </button>
            </div>
          </div>
          <div
            v-if="canRefund(row)"
            class="relative row-menu-root shrink-0"
            @click.stop
          >
            <button
              type="button"
              class="p-1 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
              :aria-label="`Payment actions for ${row.playerName}`"
              :data-testid="`assignment-payment-menu-button-${row.id}`"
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
            >
              <button
                type="button"
                class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                role="menuitem"
                data-testid="assignment-payment-refund"
                :disabled="refundBusy"
                @click="askRefund(row)"
              >
                Refund
              </button>
            </div>
          </div>
        </div>
        <p v-if="!visiblePayments.length" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="assignment-payments-empty">
          {{ emptyLabel }}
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
          {{ refundTarget.playerName }} · {{ formatCents(refundTarget.amountCents) }} will be refunded on the director Stripe account.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" :disabled="refundBusy" @click="refundTarget = null">Cancel</button>
          <button
            type="button"
            class="btn flex-1 bg-red-600 text-white"
            :disabled="refundBusy"
            data-testid="assignment-payment-refund-confirm"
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
import { useRouter } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { openOwnDashboard } from '../services/trainingPayments.js'
import {
  formatCents,
  formatMoney,
  loadTeamCheckoutStatus,
  loadTeamPayments,
  loadTournamentCheckoutStatus,
  loadTournamentPayments,
  refundTeamPayment,
  refundTournamentPayment,
  startTeamCheckout,
  startTournamentCheckout,
  teamPayLinkFor,
  tournamentPayLinkFor
} from '../services/assignmentPayments.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import { formatPaymentTime } from '../utils/trainingFormat.js'

const router = useRouter()
const viewingAsTeamStore = useViewingAsTeamStore()
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const notificationStore = useNotificationStore()
const { assignmentCrumbs, openProfile } = usePageBreadcrumbs()

const loading = ref(true)
const dashboardBusy = ref(false)
const refundBusy = ref(false)
const payingId = ref('')
const errorMessage = ref('')
const openMenuId = ref(null)
const refundTarget = ref(null)
const statusFilter = ref('all')
const links = reactive({})
const status = reactive({
  connected: false,
  chargesEnabled: false,
  stripeError: '',
  canManageSetup: false,
  canRefund: false,
  amountDue: null,
  depositAmount: null,
  fullAmount: null,
  balanceDueDate: null,
  payments: []
})

const kind = computed(() => viewingAsTeamStore.currentKind)
const staffViewer = computed(() => (
  kind.value === 'team' ? teamMembership.isStaff : tournamentMembership.isTournamentStaff
))
const refundCrumbs = computed(() => [
  ...assignmentCrumbs.value,
  { label: 'Payments', onClick: () => { if (!refundBusy.value) refundTarget.value = null } }
])
const visiblePayments = computed(() => {
  const rows = status.payments.filter(row => {
    if (kind.value === 'team' && row.status === 'unpaid' && !(Number(status.amountDue) > 0)) return false
    if (statusFilter.value === 'all') return true
    return row.status === statusFilter.value
  })
  return rows
})
const emptyLabel = computed(() => {
  if (kind.value === 'team' && !(Number(status.amountDue) > 0)) return 'No amount is due for this team.'
  return 'No payments yet.'
})

const statusLabel = (value) => {
  if (value === 'paid') return 'Paid'
  if (value === 'refunded') return 'Refunded'
  return 'Unpaid'
}

const canRefund = (row) => status.canRefund && row?.status === 'paid'
const canPay = (row) => (
  row?.status === 'unpaid'
  && Number(row.amountCents) >= 50
  && (kind.value !== 'team' || row.onRoster !== false)
  && status.chargesEnabled
)
const canCopyLink = (row) => canPay(row) || (row?.status === 'unpaid' && Number(row.amountCents) >= 50 && (kind.value !== 'team' || row.onRoster !== false))
const payLink = (row) => links[row.id] || ''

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

const ensureLinks = async (rows) => {
  for (const row of rows) {
    if (row.status !== 'unpaid' || !(Number(row.amountCents) >= 50)) continue
    if (kind.value === 'team' && row.onRoster === false) continue
    const link = kind.value === 'team'
      ? await teamPayLinkFor(row.id)
      : await tournamentPayLinkFor(row.id)
    if (link) links[row.id] = link
  }
}

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    if (kind.value === 'team') {
      await teamMembership.load()
      const teamId = viewingAsTeamStore.selectedTeamId
      if (!teamId) {
        router.replace('/teams')
        return
      }
      const result = await loadTeamPayments(teamId)
      const checkout = teamMembership.isStaff ? result : await loadTeamCheckoutStatus(teamId)
      Object.assign(status, {
        connected: Boolean(checkout.connected),
        chargesEnabled: Boolean(checkout.chargesEnabled),
        stripeError: result.stripeError || '',
        canManageSetup: Boolean(result.canManageSetup),
        canRefund: Boolean(result.canRefund),
        amountDue: result.amountDue,
        payments: result.payments || []
      })
    } else if (kind.value === 'tournament') {
      await tournamentMembership.load()
      const tournamentId = viewingAsTeamStore.selectedTournamentId
      if (!tournamentId) {
        router.replace('/tournaments')
        return
      }
      const result = await loadTournamentPayments(tournamentId)
      const checkout = tournamentMembership.isTournamentStaff ? result : await loadTournamentCheckoutStatus(tournamentId)
      Object.assign(status, {
        connected: Boolean(checkout.connected),
        chargesEnabled: Boolean(checkout.chargesEnabled),
        stripeError: result.stripeError || '',
        canManageSetup: Boolean(result.canManageSetup),
        canRefund: Boolean(result.canRefund),
        depositAmount: result.depositAmount,
        fullAmount: result.fullAmount,
        balanceDueDate: result.balanceDueDate,
        payments: result.payments || []
      })
    } else {
      router.replace('/home')
      return
    }
    await ensureLinks(status.payments)
  } catch (error) {
    errorMessage.value = error.message || 'Could not load payments.'
    status.payments = []
  } finally {
    loading.value = false
  }
}

const pay = async (row) => {
  payingId.value = row.id
  try {
    const result = kind.value === 'team'
      ? await startTeamCheckout({ paymentId: row.id })
      : await startTournamentCheckout({ paymentId: row.id })
    if (result.url) window.location.assign(result.url)
    else await reload()
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    payingId.value = ''
  }
}

const copyLink = async (row) => {
  const link = links[row.id] || (kind.value === 'team' ? await teamPayLinkFor(row.id) : await tournamentPayLinkFor(row.id))
  if (!link) return
  links[row.id] = link
  try {
    await navigator.clipboard.writeText(link)
    notificationStore.success('Pay link copied', link)
  } catch {
    notificationStore.success('Pay link', link)
  }
}

const confirmRefund = async () => {
  const row = refundTarget.value
  if (!row?.id) return
  refundBusy.value = true
  try {
    const result = kind.value === 'team'
      ? await refundTeamPayment(row.id)
      : await refundTournamentPayment(row.id)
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
  dashboardBusy.value = true
  try {
    const result = await openOwnDashboard()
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
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], () => reload())
</script>
