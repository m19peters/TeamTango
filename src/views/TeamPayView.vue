<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-lg mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="[{ label: 'Teams', to: '/teams' }]" current="Pay" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Pay team amount</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading pay link...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else-if="offer">
          <p class="font-medium">{{ offer.team_name }}</p>
          <p class="text-sm">{{ offer.player_name }}</p>
          <p class="text-sm">{{ offer.item_name }}</p>
          <p class="text-sm" data-testid="team-pay-amount">Amount due: {{ formatCents(offer.payment_status === 'paid' ? 0 : remainingCents) }}</p>
          <p class="text-sm" data-testid="team-pay-status">{{ offer.payment_status === 'paid' ? 'Paid' : 'Unpaid' }}</p>
          <p v-if="planLabel" class="text-sm" data-testid="team-pay-plan">{{ planLabel }}</p>
          <p v-if="!offer.on_roster" class="text-sm text-amber-700">A player is charged only after they have a confirmed roster spot.</p>
          <p v-else-if="offer.payment_status === 'paid'" class="text-sm text-primary-700">This amount is paid.</p>
          <p v-else-if="planOpen" class="text-sm text-gray-600 dark:text-gray-300">This amount is on a monthly plan. Pay the remaining balance in full to stop the remaining monthly charges.</p>
          <p v-else-if="!offer.checkout_ready" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this team director can accept charges.</p>
          <p v-if="showPlanOffer" class="text-sm" data-testid="team-pay-plan-offer">
            Pay in full {{ formatMoney(offer.amount_due) }}, or {{ offer.installment_count }} monthly payments of {{ monthlyLabel }}.
          </p>
          <button
            v-if="canPay"
            type="button"
            class="btn btn-primary inline-flex items-center justify-center"
            data-testid="team-pay-submit"
            :disabled="paying"
            :aria-busy="paying"
            @click="pay(false)"
          >
            <CheckoutOpeningLabel v-if="paying" />
            <template v-else>Pay in full</template>
          </button>
          <button
            v-if="canStartPlan"
            type="button"
            class="btn btn-secondary inline-flex items-center justify-center"
            data-testid="team-pay-plan-submit"
            :disabled="paying"
            :aria-busy="paying"
            @click="pay(true)"
          >
            <CheckoutOpeningLabel v-if="paying" />
            <template v-else>Start {{ offer.installment_count }} monthly payments</template>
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
import { supabase } from '../config/supabase.js'
import { confirmTeamCheckout, formatCents, formatMoney, loadTeamPayOffer, monthlyAmount, startTeamCheckout } from '../services/assignmentPayments.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'

const route = useRoute()
const loading = ref(true)
const paying = ref(false)
const errorMessage = ref('')
const offer = ref(null)
const linkedPayer = ref(false)

const planOpen = computed(() => offer.value?.plan_status === 'active' || offer.value?.plan_status === 'past_due')
const remainingCents = computed(() => Math.max((Number(offer.value?.amount_cents) || 0) - (Number(offer.value?.collected_cents) || 0), 0))
const monthlyLabel = computed(() => {
  const monthly = monthlyAmount(Number(offer.value?.amount_cents || 0) / 100, offer.value?.installment_count)
  return monthly == null ? '' : formatMoney(monthly)
})
const planLabel = computed(() => {
  if (!offer.value || Number(offer.value.amount_cents) < 50) return ''
  if (planOpen.value) {
    return `${offer.value.installments_paid || 0} of ${offer.value.installment_count} paid · ${monthlyLabel.value} a month`
  }
  if (Number(offer.value.installment_count) >= 2 && monthlyLabel.value) {
    return `${offer.value.installment_count} monthly payments of ${monthlyLabel.value}`
  }
  return ''
})
const canPay = computed(() => (
  linkedPayer.value
  && offer.value?.on_roster
  && offer.value?.payment_status !== 'paid'
  && offer.value?.checkout_ready
  && remainingCents.value >= 50
))
const canStartPlan = computed(() => (
  canPay.value
  && !planOpen.value
  && Number(offer.value?.collected_cents || 0) === 0
  && Number(offer.value?.installment_count) >= 2
  && monthlyLabel.value
))
const showPlanOffer = computed(() => (
  linkedPayer.value
  && offer.value?.on_roster
  && offer.value?.payment_status !== 'paid'
  && !planOpen.value
  && !offer.value?.checkout_ready
  && remainingCents.value >= 50
  && Number(offer.value?.installment_count) >= 2
  && monthlyLabel.value
))

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    if (route.query.session_id) {
      await confirmTeamCheckout({
        sessionId: String(route.query.session_id),
        token: route.params.token
      })
    }
    offer.value = await loadTeamPayOffer(route.params.token)
    const { data: sessionData } = await supabase.auth.getSession()
    const userId = sessionData.session?.user?.id
    if (userId && offer.value?.player_id) {
      const { data: linked } = await supabase
        .from('player_users')
        .select('player_id')
        .eq('player_id', offer.value.player_id)
        .eq('user_id', userId)
        .maybeSingle()
      linkedPayer.value = Boolean(linked)
    } else {
      linkedPayer.value = false
    }
    if (!linkedPayer.value) {
      offer.value = null
      errorMessage.value = 'You cannot open that pay link.'
    }
  } catch (error) {
    errorMessage.value = error.message || 'Could not open that pay link.'
  } finally {
    loading.value = false
  }
}

const pay = async (installments = false) => {
  paying.value = true
  let leaving = false
  try {
    const result = await startTeamCheckout({ token: route.params.token, paymentId: offer.value.payment_id, installments })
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
