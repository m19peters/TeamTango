<template>
  <ModalShell
    title="Connect Stripe"
    current="Connect Stripe"
    :parents="[{ label: backLabel, onClick: () => $emit('close') }]"
    @close="$emit('close')"
  >
    <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Which country are you based in?</p>
    <form class="space-y-4" novalidate @submit.prevent="confirm">
      <div>
        <FormLabel html-for="profile-stripe-country" required>Country</FormLabel>
        <select
          id="profile-stripe-country"
          v-model="country"
          class="input-field"
          data-testid="profile-stripe-country"
        >
          <option value="">Choose a country</option>
          <option v-for="option in countries" :key="option.code" :value="option.code">{{ option.name }}</option>
        </select>
        <FormError :message="countryError" testid="profile-stripe-country-error" />
      </div>
      <div class="flex gap-3">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1" :disabled="busy" data-testid="profile-stripe-country-continue">
          {{ busy ? 'Connecting...' : 'Continue' }}
        </button>
      </div>
    </form>
  </ModalShell>
</template>

<script setup>
import { ref } from 'vue'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import { DEFAULT_STRIPE_CONNECT_COUNTRY, STRIPE_CONNECT_COUNTRIES } from '../data/stripeConnectCountries.js'

defineProps({
  backLabel: { type: String, default: 'Profile' },
  busy: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'confirm'])
const countries = STRIPE_CONNECT_COUNTRIES
const country = ref(DEFAULT_STRIPE_CONNECT_COUNTRY)
const countryError = ref('')

const confirm = () => {
  if (!country.value) {
    countryError.value = 'Country is required.'
    return
  }
  countryError.value = ''
  emit('confirm', country.value)
}
</script>
