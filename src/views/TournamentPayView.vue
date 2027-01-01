<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-lg mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="[{ label: 'Tournaments', to: '/tournaments' }]" current="Pay" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Pay tournament amount</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading pay link...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else-if="offer">
          <p class="font-medium">{{ offer.tournament_name }}</p>
          <p class="text-sm">{{ offer.team_name }}</p>
          <p class="text-sm" data-testid="tournament-pay-kind">{{ kindLabel(offer.payment_kind) }}</p>
          <p class="text-sm" data-testid="tournament-pay-amount">Amount: {{ formatCents(offer.amount_cents) }}</p>
          <p v-if="offer.balance_due_date" class="text-sm">Full amount due: {{ formatTrainingDate(offer.balance_due_date) }}</p>
          <p class="text-sm" data-testid="tournament-pay-status">{{ offer.payment_status === 'paid' ? 'Paid' : 'Unpaid' }}</p>
          <p v-if="offer.registration_status !== 'registered'" class="text-sm text-amber-700">A team is charged only after it has a confirmed spot.</p>
          <p v-else-if="offer.payment_kind === 'balance' && !offer.deposit_paid" class="text-sm text-amber-700">Pay the deposit before the rest of the tournament amount.</p>
          <p v-else-if="offer.payment_status === 'paid'" class="text-sm text-primary-700">This amount is paid.</p>
          <p v-else-if="!offer.checkout_ready" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this tournament director can accept charges.</p>
          <button
            v-if="canPay"
            type="button"
            class="btn btn-primary inline-flex items-center justify-center"
            data-testid="tournament-pay-submit"
            :disabled="paying"
            :aria-busy="paying"
            @click="pay"
          >
            <CheckoutOpeningLabel v-if="paying" />
            <template v-else>Pay</template>
          </button>
        </template>
      </div>
    </div>
    <CheckoutOpeningOverlay :show="paying" />
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import CheckoutOpeningLabel from '../components/CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from '../components/CheckoutOpeningOverlay.vue'
import {
  canPayTournamentTeam,
  canViewTournamentPayLink,
  confirmTournamentCheckout,
  formatCents,
  loadTournamentPayOffer,
  startTournamentCheckout
} from '../services/assignmentPayments.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'
import { formatTrainingDate } from '../utils/trainingFormat.js'

const route = useRoute()
const loading = ref(true)
const paying = ref(false)
const errorMessage = ref('')
const offer = ref(null)
const teamPayer = ref(false)

const kindLabel = (kind) => (kind === 'deposit' ? 'Deposit' : kind === 'balance' ? 'Balance' : 'Full amount')

const canPay = computed(() => (
  teamPayer.value
  && offer.value?.registration_status === 'registered'
  && offer.value?.payment_status !== 'paid'
  && offer.value?.checkout_ready
  && Number(offer.value?.amount_cents) >= 50
  && (offer.value?.payment_kind !== 'balance' || offer.value?.deposit_paid)
))

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    if (route.query.session_id) {
      await confirmTournamentCheckout({
        sessionId: String(route.query.session_id),
        token: route.params.token
      })
    }
    const loaded = await loadTournamentPayOffer(route.params.token)
    const allowed = loaded
      ? await canViewTournamentPayLink(loaded.tournament_id, loaded.team_id)
      : false
    if (!allowed) {
      offer.value = null
      teamPayer.value = false
      errorMessage.value = 'You cannot open that pay link.'
      return
    }
    offer.value = loaded
    teamPayer.value = await canPayTournamentTeam(loaded.tournament_id, loaded.team_id)
  } catch (error) {
    errorMessage.value = error.message || 'Could not open that pay link.'
    teamPayer.value = false
  } finally {
    loading.value = false
  }
}

const pay = async () => {
  paying.value = true
  let leaving = false
  try {
    const result = await startTournamentCheckout({ token: route.params.token, paymentId: offer.value.payment_id })
    if (leaveForCheckout(result.url)) {
      leaving = true
      return
    }
    await reload()
  } catch (error) {
    errorMessage.value = error.message || 'Could not start checkout.'
  } finally {
    if (!leaving) paying.value = false
  }
}

onMounted(reload)
</script>
