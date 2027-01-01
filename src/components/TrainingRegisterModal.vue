<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <form class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6 space-y-3" @submit.prevent="submit">
      <Breadcrumbs :parents="[{ label: backLabel, onClick: () => $emit('close') }]" current="Register" testid="modal-breadcrumbs" />
      <p class="text-sm text-gray-700 dark:text-gray-200">{{ event.event_date }} {{ event.location }}</p>
      <p class="text-sm font-medium text-gray-900 dark:text-gray-100" data-testid="training-register-cost">Cost: {{ costLabel(event.cost) }}</p>
      <p v-if="full" class="text-sm text-amber-700">This event is full. Registering joins the wait list. A wait-list signup is not charged.</p>
      <p v-else-if="paidEvent && checkoutReady" class="text-sm text-gray-600 dark:text-gray-300">A confirmed spot is charged after you register.</p>
      <p v-else-if="paidEvent" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this trainer can accept charges. The spot can be held unpaid.</p>
      <label v-if="players.length && !addingPlayer" class="block text-sm">Player
        <select v-model="playerId" class="input-field mt-1" data-testid="training-register-player">
          <option v-for="player in players" :key="player.id" :value="player.id">{{ playerDisplayName(player) }}</option>
        </select>
      </label>
      <button v-if="players.length && !addingPlayer" type="button" class="text-sm text-primary-700" data-testid="training-register-another" @click="addingPlayer = true">Register a different player</button>
      <template v-if="!players.length || addingPlayer">
        <label class="block text-sm">First name
          <input v-model="firstName" required class="input-field mt-1" data-testid="training-register-first" />
        </label>
        <label class="block text-sm">Last name
          <input v-model="lastName" required class="input-field mt-1" data-testid="training-register-last" />
        </label>
        <label class="block text-sm">You are the
          <select v-model="relationship" class="input-field mt-1">
            <option value="guardian">Guardian</option>
            <option value="player">Player</option>
          </select>
        </label>
      </template>
      <div class="flex gap-2">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1 inline-flex items-center justify-center" :disabled="saving" :aria-busy="saving" data-testid="training-register-submit">
          <CheckoutOpeningLabel v-if="openingCheckout" />
          <template v-else>{{ saving ? 'Saving...' : submitLabel }}</template>
        </button>
      </div>
    </form>
    <CheckoutOpeningOverlay :show="openingCheckout" />
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import CheckoutOpeningLabel from './CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from './CheckoutOpeningOverlay.vue'
import { useRosterStore } from '../stores/roster.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { costLabel, eventIsFull, playerDisplayName } from '../utils/trainingFormat.js'
import { loadCheckoutStatus } from '../services/trainingPayments.js'

const props = defineProps({
  event: { type: Object, required: true },
  backLabel: { type: String, default: 'Discover' }
})
const emit = defineEmits(['close', 'saved'])

const rosterStore = useRosterStore()
const manage = useTrainingManageStore()
const playerId = ref('')
const firstName = ref('')
const lastName = ref('')
const relationship = ref('guardian')
const saving = ref(false)
const openingCheckout = ref(false)
const addingPlayer = ref(false)
const checkoutReady = ref(false)
const players = computed(() => rosterStore.myPlayers)
const full = computed(() => eventIsFull(props.event))
const paidEvent = computed(() => props.event?.cost != null && Number(props.event.cost) > 0)
const submitLabel = computed(() => {
  if (full.value) return 'Join wait list'
  if (paidEvent.value && checkoutReady.value) return 'Register and pay'
  return 'Register'
})

const submit = async () => {
  saving.value = true
  const result = await manage.register({
    p_event_id: props.event.id,
    p_player_id: addingPlayer.value ? null : (playerId.value || null),
    p_first_name: firstName.value || null,
    p_last_name: lastName.value || null,
    p_relationship: relationship.value
  })
  if (result.error) {
    saving.value = false
    return
  }
  await rosterStore.loadRosterContext()
  if (result.data?.status === 'registered' && paidEvent.value && checkoutReady.value) {
    openingCheckout.value = true
    const checkout = await manage.checkoutRegistration(result.data)
    if (checkout.redirected) return
    openingCheckout.value = false
  }
  saving.value = false
  emit('saved', result.data)
}

onMounted(async () => {
  if (!rosterStore.myPlayers.length) await rosterStore.loadRosterContext()
  if (players.value[0]) playerId.value = players.value[0].id
  if (props.event?.training_id) {
    const status = await loadCheckoutStatus(props.event.training_id)
    checkoutReady.value = status.chargesEnabled
  }
})
</script>
