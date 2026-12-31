<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-lg mx-auto px-4 py-6 space-y-4">
      <Breadcrumbs :parents="[{ label: 'Training', to: '/training' }]" current="Stripe" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Stripe</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ message }}</p>
        <button type="button" class="btn btn-primary" data-testid="training-stripe-continue" @click="continueOnboarding">
          {{ chargesEnabled ? 'Back to training' : 'Continue Stripe setup' }}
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
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingStore } from '../stores/trainings.js'

const route = useRoute()
const router = useRouter()
const viewingAsTeamStore = useViewingAsTeamStore()
const trainingStore = useTrainingStore()
const message = ref('Checking Stripe...')
const chargesEnabled = ref(false)
const trainingId = String(route.query.training || '')

const openTraining = async () => {
  if (!trainingId) {
    router.push('/training')
    return
  }
  await trainingStore.loadTraining(trainingId)
  viewingAsTeamStore.setViewingAsTraining(trainingId)
  router.push('/home')
}

const continueOnboarding = async () => {
  if (chargesEnabled.value || !trainingId) {
    await openTraining()
    return
  }
  const result = await startConnect(trainingId)
  if (result.url) window.location.assign(result.url)
}

onMounted(async () => {
  if (!trainingId) {
    message.value = 'Training not found.'
    return
  }
  try {
    if (route.query.refresh) {
      const result = await startConnect(trainingId)
      if (result.url) {
        window.location.assign(result.url)
        return
      }
    }
    const status = await refreshConnect(trainingId)
    chargesEnabled.value = Boolean(status.chargesEnabled)
    message.value = chargesEnabled.value
      ? 'This trainer can accept charges. Paid checkout is on.'
      : 'Stripe onboarding is not finished. Paid checkout stays off until this account can accept charges.'
  } catch (error) {
    message.value = error.message || 'Could not refresh Stripe.'
  }
})
</script>
