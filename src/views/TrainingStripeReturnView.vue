<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-lg mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="[{ label: 'Profile', to: '/profile' }]" current="Stripe" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Stripe</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ message }}</p>
        <button type="button" class="btn btn-primary" data-testid="profile-stripe-continue" @click="continueOnboarding">
          {{ chargesEnabled ? 'Back to profile' : 'Continue Stripe setup' }}
        </button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { refreshConnect, startConnect } from '../services/trainingPayments.js'

const route = useRoute()
const router = useRouter()
const message = ref('Checking Stripe...')
const chargesEnabled = ref(false)

const continueOnboarding = async () => {
  if (chargesEnabled.value) {
    router.push('/profile')
    return
  }
  const result = await startConnect()
  if (result.url) window.location.assign(result.url)
}

onMounted(async () => {
  try {
    if (route.query.refresh) {
      const result = await startConnect()
      if (result.url) {
        window.location.assign(result.url)
        return
      }
    }
    const status = await refreshConnect()
    chargesEnabled.value = Boolean(status.chargesEnabled)
    message.value = chargesEnabled.value
      ? 'This account can accept charges. Paid checkout is on for the trainings, teams, and tournaments you head or direct.'
      : 'Stripe onboarding is not finished. Paid checkout stays off until this account can accept charges.'
  } catch (error) {
    message.value = error.message || 'Could not refresh Stripe.'
  }
})
</script>
