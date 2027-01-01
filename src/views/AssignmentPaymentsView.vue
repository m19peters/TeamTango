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
            <p class="text-sm text-gray-600 dark:text-gray-300">
              Payment items are private to the team. They are not shown on the public team page.
            </p>
            <div v-if="status.canManageItems" class="space-y-2" data-testid="team-payment-items">
              <h2 class="text-sm font-medium">Payment items</h2>
              <div v-for="item in status.items" :key="item.id" class="flex flex-wrap items-end gap-2">
                <label class="text-sm">
                  Name
                  <input v-model="itemDrafts[item.id].name" class="input-field mt-1" :data-testid="`team-item-name-${item.id}`" />
                </label>
                <label class="text-sm">
                  Usual amount
                  <input v-model="itemDrafts[item.id].usualAmount" class="input-field mt-1" type="number" min="0" step="0.01" :data-testid="`team-item-amount-${item.id}`" />
                </label>
                <label class="text-sm">
                  Monthly payments
                  <input v-model="itemDrafts[item.id].installmentCount" class="input-field mt-1" type="number" min="2" max="24" step="1" placeholder="Pay in full" :data-testid="`team-item-installments-${item.id}`" />
                </label>
                <button type="button" class="btn btn-secondary text-xs" :data-testid="`team-item-save-${item.id}`" @click="saveItem(item.id)">Save item</button>
                <button type="button" class="btn btn-secondary text-xs" :data-testid="`team-item-remove-${item.id}`" @click="removeItem(item.id)">Remove</button>
                <p v-if="itemPlanLabel(item)" class="w-full text-xs text-gray-600 dark:text-gray-300" :data-testid="`team-item-plan-${item.id}`">{{ itemPlanLabel(item) }}</p>
              </div>
              <div class="flex flex-wrap items-end gap-2">
                <label class="text-sm">
                  Name
                  <input v-model="newItem.name" class="input-field mt-1" data-testid="team-item-new-name" />
                </label>
                <label class="text-sm">
                  Usual amount
                  <input v-model="newItem.usualAmount" class="input-field mt-1" type="number" min="0" step="0.01" data-testid="team-item-new-amount" />
                </label>
                <label class="text-sm">
                  Monthly payments
                  <input v-model="newItem.installmentCount" class="input-field mt-1" type="number" min="2" max="24" step="1" placeholder="Pay in full" data-testid="team-item-new-installments" />
                </label>
                <button type="button" class="btn btn-primary text-xs" data-testid="team-item-add" @click="addItem">Add item</button>
              </div>
            </div>
            <ul v-else class="text-sm space-y-1" data-testid="team-payment-items-view">
              <li v-for="item in status.items" :key="item.id">
                {{ item.name }}: {{ formatDue(item.usualAmount) }} usual
                <span v-if="itemPlanLabel(item)"> · {{ itemPlanLabel(item) }}</span>
              </li>
            </ul>
          </template>
          <template v-else>
            <p class="text-sm" data-testid="tournament-deposit-amount">Deposit: {{ formatMoney(status.depositAmount) }}</p>
            <p class="text-sm" data-testid="tournament-full-amount">Full amount: {{ formatMoney(status.fullAmount) }}</p>
            <p class="text-sm" data-testid="tournament-balance-due">
              Full amount due: {{ status.balanceDueDate ? formatTrainingDate(status.balanceDueDate) : 'No date set' }}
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
            <p class="text-sm">{{ formatDueCents(row.amountCents) }} · {{ statusLabel(row.status) }}</p>
            <p v-if="row.amountOverride != null" class="text-xs text-gray-500">Usual amount: {{ formatDue(row.usualAmount) }}</p>
            <p v-if="kind === 'team' && playerPlanLabel(row)" class="text-xs text-gray-600 dark:text-gray-300" :data-testid="`team-player-plan-${row.id}`">{{ playerPlanLabel(row) }}</p>
            <p v-if="kind === 'team' && row.onRoster === false" class="text-xs text-gray-500">No longer on the roster</p>
            <div v-if="kind === 'team' && status.canManageItems && row.status === 'unpaid'" class="flex flex-wrap items-end gap-2 pt-1">
              <label class="text-sm">
                Amount for this player
                <input v-model="playerAmounts[row.id]" class="input-field mt-1" type="number" min="0" step="0.01" :data-testid="`team-player-amount-${row.id}`" />
              </label>
              <button type="button" class="btn btn-secondary text-xs" :data-testid="`team-player-amount-save-${row.id}`" @click="savePlayerAmount(row)">Save amount</button>
            </div>
            <div v-if="kind === 'tournament' && status.canManageItems && row.paymentKind !== 'balance'" class="flex flex-wrap items-end gap-2 pt-1">
              <label class="text-sm">
                Deposit for this team
                <input v-model="teamAmountDrafts[row.teamId].depositAmount" class="input-field mt-1" type="number" min="0" step="0.01" :data-testid="`tournament-team-deposit-${row.teamId}`" />
              </label>
              <label class="text-sm">
                Full amount for this team
                <input v-model="teamAmountDrafts[row.teamId].fullAmount" class="input-field mt-1" type="number" min="0" step="0.01" :data-testid="`tournament-team-full-${row.teamId}`" />
              </label>
              <button type="button" class="btn btn-secondary text-xs" :data-testid="`tournament-team-amount-save-${row.teamId}`" @click="saveTeamAmount(row.teamId)">Save team amount</button>
            </div>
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
                {{ payingId === row.id ? 'Opening checkout...' : (kind === 'team' ? 'Pay in full' : 'Pay') }}
              </button>
              <button
                v-if="canStartPlan(row)"
                type="button"
                class="btn btn-secondary text-xs"
                :data-testid="`assignment-payment-plan-${row.id}`"
                :disabled="payingId === row.id"
                @click="pay(row, true)"
              >
                {{ payingId === row.id ? 'Opening checkout...' : `Start ${row.installmentCount} monthly payments` }}
              </button>
              <p
                v-else-if="showPlanOffer(row)"
                class="text-xs text-gray-600 dark:text-gray-300"
                :data-testid="`assignment-payment-plan-offer-${row.id}`"
              >
                Pay in full {{ formatDueCents(remainingCents(row)) }}, or {{ row.installmentCount }} monthly payments of {{ formatDueCents(playerMonthlyCents(row)) }}.
              </p>
              <button
                v-if="canCancelPlan(row)"
                type="button"
                class="btn btn-secondary text-xs"
                :data-testid="`assignment-payment-cancel-plan-${row.id}`"
                :disabled="cancelBusy"
                @click="cancelPlan(row)"
              >
                {{ cancelBusy ? 'Cancelling...' : 'Cancel remaining installments' }}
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
  cancelTeamInstallments,
  formatCents,
  formatMoney,
  loadTeamCheckoutStatus,
  loadTeamPayments,
  loadTournamentCheckoutStatus,
  loadTournamentPayments,
  refundTeamPayment,
  refundTournamentPayment,
  saveTeamPaymentItem,
  deleteTeamPaymentItem,
  setTeamPlayerItemAmount,
  setTournamentTeamAmounts,
  monthlyAmount,
  startTeamCheckout,
  startTournamentCheckout,
  teamPayLinkFor,
  tournamentPayLinkFor
} from '../services/assignmentPayments.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import { formatPaymentTime, formatTrainingDate } from '../utils/trainingFormat.js'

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
const cancelBusy = ref(false)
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
  canManageItems: false,
  canCancelPlan: false,
  depositAmount: null,
  fullAmount: null,
  balanceDueDate: null,
  items: [],
  teamAmounts: [],
  payments: []
})
const newItem = reactive({ name: '', usualAmount: '', installmentCount: '' })
const itemDrafts = reactive({})
const playerAmounts = reactive({})
const teamAmountDrafts = reactive({})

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
    if (statusFilter.value === 'all') return true
    return row.status === statusFilter.value
  })
  return rows
})
const emptyLabel = computed(() => {
  if (kind.value === 'team' && !status.items.length) return 'No payment items yet.'
  return 'No payments yet.'
})

const statusLabel = (value) => {
  if (value === 'paid') return 'Paid'
  if (value === 'refunded') return 'Refunded'
  return 'Unpaid'
}

const canRefund = (row) => status.canRefund && row?.status === 'paid'
const remainingCents = (row) => Math.max((Number(row?.amountCents) || 0) - (Number(row?.collectedCents) || 0), 0)
const planOpen = (row) => row?.planStatus === 'active' || row?.planStatus === 'past_due'
const familyPayer = computed(() => kind.value === 'team' && !staffViewer.value)
const canPay = (row) => (
  row?.status === 'unpaid'
  && remainingCents(row) >= 50
  && (kind.value !== 'team' || familyPayer.value)
  && (kind.value !== 'team' || row.onRoster !== false)
  && (kind.value !== 'team' || !planOpen(row))
  && status.chargesEnabled
)
const playerMonthlyCents = (row) => {
  if (row?.installmentAmountCents) return Number(row.installmentAmountCents)
  const monthly = monthlyAmount(Number(row?.amountCents || 0) / 100, row?.installmentCount)
  return monthly == null ? 0 : Math.round(monthly * 100)
}
const canStartPlan = (row) => (
  familyPayer.value
  && row?.status === 'unpaid'
  && row?.onRoster !== false
  && !planOpen(row)
  && Number(row?.collectedCents || 0) === 0
  && Number(row?.installmentCount) >= 2
  && playerMonthlyCents(row) >= 50
  && remainingCents(row) >= 50
  && status.chargesEnabled
)
const showPlanOffer = (row) => (
  familyPayer.value
  && row?.status === 'unpaid'
  && row?.onRoster !== false
  && !planOpen(row)
  && Number(row?.installmentCount) >= 2
  && remainingCents(row) >= 50
  && playerMonthlyCents(row) >= 50
  && !status.chargesEnabled
)
const canCancelPlan = (row) => status.canCancelPlan && planOpen(row)
const itemPlanLabel = (item) => {
  const monthly = monthlyAmount(item?.usualAmount, item?.installmentCount)
  if (monthly == null) return ''
  return `${item.installmentCount} monthly payments of ${formatDue(monthly)}`
}
const playerPlanLabel = (row) => {
  if (row?.status === 'paid' && row?.planStatus === 'complete') {
    return `Paid in ${row.installmentCount} monthly payments`
  }
  if (planOpen(row)) {
    const monthly = formatDueCents(playerMonthlyCents(row))
    const progress = `${row.installmentsPaid || 0} of ${row.installmentCount} paid · ${monthly} a month`
    if (row.planStatus === 'past_due') return `${progress} · Installment unpaid`
    return `${progress} · Plan active`
  }
  if (row?.planStatus === 'cancelled' && Number(row.collectedCents) > 0) {
    return `Plan cancelled · ${formatDueCents(row.collectedCents)} paid · ${formatDueCents(remainingCents(row))} remaining`
  }
  if (Number(row?.amountCents) < 50) return ''
  const monthly = monthlyAmount(Number(row?.amountCents || 0) / 100, row?.installmentCount)
  if (monthly == null) return ''
  return `${row.installmentCount} monthly payments of ${formatDue(monthly)}`
}
const canCopyLink = (row) => canPay(row) || (row?.status === 'unpaid' && Number(row.amountCents) >= 50 && (kind.value !== 'team' || row.onRoster !== false))
const payLink = (row) => links[row.id] || ''

const formatDue = (amount) => {
  if (amount == null || amount === '') return 'Free'
  const value = Number(amount)
  if (!Number.isFinite(value) || value <= 0) return 'Free'
  return formatMoney(value)
}
const formatDueCents = (cents) => formatDue(Number(cents || 0) / 100)

const syncDrafts = () => {
  for (const item of status.items) {
    itemDrafts[item.id] = {
      name: item.name,
      usualAmount: item.usualAmount == null ? '' : String(item.usualAmount),
      installmentCount: item.installmentCount == null ? '' : String(item.installmentCount)
    }
  }
  for (const row of status.payments) {
    playerAmounts[row.id] = row.amountDue == null ? '' : String(row.amountDue)
    if (row.teamId && !teamAmountDrafts[row.teamId]) {
      const override = status.teamAmounts.find(item => item.team_id === row.teamId)
      teamAmountDrafts[row.teamId] = {
        depositAmount: override?.deposit_amount == null ? '' : String(override.deposit_amount),
        fullAmount: override?.full_amount == null ? '' : String(override.full_amount)
      }
    }
  }
}

const addItem = async () => {
  try {
    await saveTeamPaymentItem(viewingAsTeamStore.selectedTeamId, { name: newItem.name, usualAmount: newItem.usualAmount, installmentCount: newItem.installmentCount })
    newItem.name = ''
    newItem.usualAmount = ''
    newItem.installmentCount = ''
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Add Item', error.message)
  }
}

const saveItem = async (itemId) => {
  try {
    const draft = itemDrafts[itemId]
    await saveTeamPaymentItem(viewingAsTeamStore.selectedTeamId, { itemId, name: draft.name, usualAmount: draft.usualAmount, installmentCount: draft.installmentCount })
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Item', error.message)
  }
}

const removeItem = async (itemId) => {
  try {
    await deleteTeamPaymentItem(itemId)
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Remove Item', error.message)
  }
}

const savePlayerAmount = async (row) => {
  try {
    await setTeamPlayerItemAmount(row.itemId, row.playerId, playerAmounts[row.id])
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Amount', error.message)
  }
}

const saveTeamAmount = async (teamId) => {
  try {
    const draft = teamAmountDrafts[teamId] || {}
    await setTournamentTeamAmounts(viewingAsTeamStore.selectedTournamentId, teamId, draft)
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Save Team Amount', error.message)
  }
}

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
        canManageItems: Boolean(result.canManageItems),
        canCancelPlan: Boolean(result.canCancelPlan),
        items: result.items || [],
        payments: result.payments || []
      })
      syncDrafts()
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
        canManageItems: Boolean(result.canManageItems),
        depositAmount: result.depositAmount,
        fullAmount: result.fullAmount,
        balanceDueDate: result.balanceDueDate,
        teamAmounts: result.teamAmounts || [],
        payments: result.payments || []
      })
      syncDrafts()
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

const pay = async (row, installments = false) => {
  payingId.value = row.id
  try {
    const result = kind.value === 'team'
      ? await startTeamCheckout({ paymentId: row.id, installments })
      : await startTournamentCheckout({ paymentId: row.id })
    if (result.url) window.location.assign(result.url)
    else await reload()
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    payingId.value = ''
  }
}

const cancelPlan = async (row) => {
  cancelBusy.value = true
  try {
    await cancelTeamInstallments(row.id)
    notificationStore.success('Installments cancelled', `${row.playerName} has no remaining monthly charges.`)
    await reload()
  } catch (error) {
    notificationStore.error('Could Not Cancel Installments', error.message)
  } finally {
    cancelBusy.value = false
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
