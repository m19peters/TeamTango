<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-lg mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="[{ label: 'Training', to: '/training' }]" current="Pay" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Pay for training</h1>
        <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading pay link...</p>
        <p v-else-if="errorMessage" class="text-sm text-red-700">{{ errorMessage }}</p>
        <template v-else-if="offer">
          <p class="font-medium">{{ offer.training_name }}</p>
          <p class="text-sm">{{ offer.player_name }}</p>
          <p class="text-sm">{{ formatTrainingDate(offer.event_date) }} {{ formatTrainingTime(offer.event_time) }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ offer.location }}</p>
          <p class="text-sm" data-testid="training-pay-cost">Cost: {{ costLabel(offer.cost) }}</p>
          <p class="text-sm" data-testid="training-pay-status">{{ statusLabel(offer.status) }} · {{ offer.payment_status === 'paid' ? 'Paid' : 'Unpaid' }}</p>
          <p v-if="offer.status === 'waitlisted'" class="text-sm text-amber-700">A wait-list signup is not charged.</p>
          <p v-else-if="offer.payment_status === 'paid'" class="text-sm text-primary-700">This signup is paid.</p>
          <p v-else-if="!offer.checkout_ready" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this trainer can accept charges.</p>
          <button
            v-if="canPay"
            type="button"
            class="btn btn-primary inline-flex items-center justify-center"
            data-testid="training-pay-submit"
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
import { costLabel, formatTrainingDate, formatTrainingTime, statusLabel } from '../utils/trainingFormat.js'
import { confirmCheckout, loadPayOffer, startCheckout } from '../services/trainingPayments.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'

const route = useRoute()
const loading = ref(true)
const paying = ref(false)
const errorMessage = ref('')
const offer = ref(null)

const canPay = computed(() => (
  offer.value?.status === 'registered'
  && offer.value?.payment_status !== 'paid'
  && offer.value?.checkout_ready
  && Number(offer.value?.cost) > 0
))

const reload = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    if (route.query.session_id) {
      await confirmCheckout({
        sessionId: String(route.query.session_id),
        token: route.params.token
      })
    }
    offer.value = await loadPayOffer(route.params.token)
  } catch (error) {
    errorMessage.value = error.message || 'Could not open that pay link.'
  } finally {
    loading.value = false
  }
}

const pay = async () => {
  paying.value = true
  let leaving = false
  try {
    const result = await startCheckout({ token: route.params.token, registrationId: offer.value.registration_id })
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
