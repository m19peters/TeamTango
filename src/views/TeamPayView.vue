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
          <p class="text-sm" data-testid="team-pay-amount">Amount due: {{ formatMoney(offer.amount_due) }}</p>
          <p class="text-sm" data-testid="team-pay-status">{{ offer.payment_status === 'paid' ? 'Paid' : 'Unpaid' }}</p>
          <p v-if="!offer.on_roster" class="text-sm text-amber-700">A player is charged only after they have a confirmed roster spot.</p>
          <p v-else-if="offer.payment_status === 'paid'" class="text-sm text-primary-700">This amount is paid.</p>
          <p v-else-if="!offer.checkout_ready" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this team director can accept charges.</p>
          <button
            v-if="canPay"
            type="button"
            class="btn btn-primary"
            data-testid="team-pay-submit"
            :disabled="paying"
            @click="pay"
          >
            {{ paying ? 'Opening checkout...' : 'Pay' }}
          </button>
        </template>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { confirmTeamCheckout, formatMoney, loadTeamPayOffer, startTeamCheckout } from '../services/assignmentPayments.js'

const route = useRoute()
const loading = ref(true)
const paying = ref(false)
const errorMessage = ref('')
const offer = ref(null)

const canPay = computed(() => (
  offer.value?.on_roster
  && offer.value?.payment_status !== 'paid'
  && offer.value?.checkout_ready
  && Number(offer.value?.amount_cents) >= 50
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
  } catch (error) {
    errorMessage.value = error.message || 'Could not open that pay link.'
  } finally {
    loading.value = false
  }
}

const pay = async () => {
  paying.value = true
  try {
    const result = await startTeamCheckout({ token: route.params.token, paymentId: offer.value.payment_id })
    if (result.url) window.location.assign(result.url)
    else await reload()
  } catch (error) {
    errorMessage.value = error.message || 'Could not start checkout.'
  } finally {
    paying.value = false
  }
}

onMounted(reload)
</script>
