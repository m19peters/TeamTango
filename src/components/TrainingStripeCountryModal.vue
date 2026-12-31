<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full shadow-2xl p-6">
      <Breadcrumbs
        class="mb-3"
        :parents="[{ label: backLabel, onClick: () => $emit('close') }]"
        current="Connect Stripe"
        testid="modal-breadcrumbs"
      />
      <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-2">Connect Stripe</h3>
      <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Which country is this trainer based in?</p>
      <form class="space-y-4" @submit.prevent="confirm">
        <div>
          <label class="block text-sm font-medium mb-1" for="training-stripe-country">Country</label>
          <select
            id="training-stripe-country"
            v-model="country"
            class="input-field"
            required
            data-testid="training-stripe-country"
          >
            <option v-for="option in countries" :key="option.code" :value="option.code">{{ option.name }}</option>
          </select>
        </div>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1" :disabled="busy" data-testid="training-stripe-country-continue">
            {{ busy ? 'Connecting...' : 'Continue' }}
          </button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import { DEFAULT_STRIPE_CONNECT_COUNTRY, STRIPE_CONNECT_COUNTRIES } from '../data/stripeConnectCountries.js'

defineProps({
  backLabel: { type: String, default: 'Training' },
  busy: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'confirm'])
const countries = STRIPE_CONNECT_COUNTRIES
const country = ref(DEFAULT_STRIPE_CONNECT_COUNTRY)

const confirm = () => {
  emit('confirm', country.value)
}
</script>
