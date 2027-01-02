<template>
  <div class="card space-y-3" data-testid="profile-stripe-setup">
    <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Stripe</h2>
    <p class="text-sm text-gray-600 dark:text-gray-300">
      One Stripe account on your profile is shared by every training, team, and tournament you head or direct.
    </p>
    <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Checking Stripe...</p>
    <template v-else>
      <p class="text-sm" data-testid="profile-stripe-connected">
        Stripe connected: {{ status.connected ? 'Yes' : 'No' }}
      </p>
      <p class="text-sm" data-testid="profile-stripe-charges">
        Charges enabled: {{ status.chargesEnabled ? 'Yes' : 'No' }}
      </p>
      <p v-if="!status.configured" class="text-sm text-gray-600 dark:text-gray-300" data-testid="profile-stripe-unconfigured">
        {{ status.connected ? 'Stripe keys are not available on this server. The saved account is still connected.' : 'Stripe is not configured on this server.' }}
      </p>
      <p v-else-if="!status.chargesEnabled" class="text-sm text-gray-600 dark:text-gray-300">
        Paid checkout stays off until this Stripe account can accept charges.
      </p>
      <div class="flex flex-wrap gap-2">
        <button
          v-if="!status.chargesEnabled"
          type="button"
          class="btn btn-secondary text-sm"
          data-testid="profile-stripe-connect"
          :disabled="busy"
          @click="openConnect"
        >
          {{ busy ? 'Connecting...' : (status.connected ? 'Continue Stripe setup' : 'Connect Stripe') }}
        </button>
        <button
          v-if="status.connected"
          type="button"
          class="btn btn-secondary text-sm"
          data-testid="profile-stripe-dashboard"
          :disabled="dashboardBusy"
          @click="openDashboard"
        >
          {{ dashboardBusy ? 'Opening Stripe...' : 'Open Stripe dashboard' }}
        </button>
      </div>
    </template>

    <TrainingStripeCountryModal
      v-if="countryOpen"
      back-label="Profile"
      :busy="busy"
      @close="countryOpen = false"
      @confirm="connect"
    />
  </div>
</template>

<script setup>
import { onMounted, reactive, ref } from 'vue'
import TrainingStripeCountryModal from './TrainingStripeCountryModal.vue'
import { openOwnDashboard, refreshConnect, startConnect } from '../services/trainingPayments.js'
import { useNotificationStore } from '../stores/notifications.js'

const notificationStore = useNotificationStore()
const loading = ref(true)
const busy = ref(false)
const dashboardBusy = ref(false)
const countryOpen = ref(false)
const status = reactive({
  configured: true,
  connected: false,
  chargesEnabled: false
})

const applyStatus = (result) => {
  status.configured = result.configured !== false
  status.connected = Boolean(result.connected)
  status.chargesEnabled = Boolean(result.chargesEnabled)
}

const reload = async () => {
  loading.value = true
  try {
    applyStatus(await refreshConnect())
  } catch (error) {
    status.configured = error.status !== 503
    if (error.status !== 503) {
      notificationStore.error('Could Not Load Stripe', error.message)
    }
  } finally {
    loading.value = false
  }
}

const openConnect = async () => {
  if (status.connected) {
    busy.value = true
    try {
      const result = await startConnect()
      if (result.url) window.location.assign(result.url)
    } catch (error) {
      status.configured = error.status !== 503
      notificationStore.error('Could Not Connect Stripe', error.message)
    } finally {
      busy.value = false
    }
    return
  }
  countryOpen.value = true
}

const connect = async (country) => {
  busy.value = true
  try {
    const result = await startConnect(country)
    if (result.url) window.location.assign(result.url)
  } catch (error) {
    status.configured = error.status !== 503
    notificationStore.error('Could Not Connect Stripe', error.message)
  } finally {
    busy.value = false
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

onMounted(reload)
</script>
