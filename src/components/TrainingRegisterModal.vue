<template>
  <ModalShell title="Register" :parents="[{ label: backLabel }]" current="Register" @close="$emit('close')">
    <form class="space-y-3" novalidate @submit.prevent="submit">
      <p class="text-sm text-gray-700 dark:text-gray-200">{{ formatTrainingDate(event.event_date) }} {{ formatTrainingTime(event.event_time) }} · {{ event.location }}</p>
      <p class="text-sm font-medium text-gray-900 dark:text-gray-100" data-testid="training-register-cost">Cost: {{ costLabel(event.cost) }}</p>
      <p class="text-xs text-gray-500">A player does not need to be on a team.</p>
      <p v-if="full" class="text-sm text-amber-700">This event is full. Registering joins the wait list. A wait-list signup is not charged.</p>
      <p v-else-if="paidEvent && checkoutReady" class="text-sm text-gray-600 dark:text-gray-300">A confirmed spot is charged after you register.</p>
      <p v-else-if="paidEvent" class="text-sm text-gray-600 dark:text-gray-300">Paid checkout stays off until this trainer can accept charges. The spot can be held unpaid.</p>
      <div v-if="players.length && !addingPlayer">
        <FormLabel html-for="training-register-player" required>Player</FormLabel>
        <select id="training-register-player" v-model="playerId" class="input-field" data-testid="training-register-player">
          <option v-for="player in players" :key="player.id" :value="player.id">{{ playerDisplayName(player) }}</option>
        </select>
        <FormError :message="errors.player" />
      </div>
      <button v-if="players.length && !addingPlayer" type="button" class="text-sm text-primary-700" data-testid="training-register-another" @click="addingPlayer = true">Register a different player</button>
      <template v-if="!players.length || addingPlayer">
        <div>
          <FormLabel html-for="training-register-first" required>First name</FormLabel>
          <input id="training-register-first" v-model="firstName" class="input-field" data-testid="training-register-first" />
          <FormError :message="errors.firstName" />
        </div>
        <div>
          <FormLabel html-for="training-register-last" required>Last name</FormLabel>
          <input id="training-register-last" v-model="lastName" class="input-field" data-testid="training-register-last" />
          <FormError :message="errors.lastName" />
        </div>
        <div>
          <FormLabel html-for="training-register-relationship">You are the</FormLabel>
          <select id="training-register-relationship" v-model="relationship" class="input-field">
            <option value="guardian">Guardian</option>
            <option value="player">Player</option>
          </select>
        </div>
      </template>
      <FormError :message="summary || formError" testid="training-register-error" />
      <div class="flex gap-2">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1 inline-flex items-center justify-center" :disabled="saving" :aria-busy="saving" data-testid="training-register-submit">
          <CheckoutOpeningLabel v-if="openingCheckout" />
          <template v-else>{{ saving ? 'Saving...' : submitLabel }}</template>
        </button>
      </div>
    </form>
    <CheckoutOpeningOverlay :show="openingCheckout" />
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import CheckoutOpeningLabel from './CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from './CheckoutOpeningOverlay.vue'
import { useRosterStore } from '../stores/roster.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { costLabel, eventIsFull, formatTrainingDate, formatTrainingTime, playerDisplayName } from '../utils/trainingFormat.js'
import { loadCheckoutStatus } from '../services/trainingPayments.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'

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
const formError = ref('')
const { errors, summary, clearErrors, setError, finish } = useFormErrors()
const players = computed(() => rosterStore.myPlayers)
const full = computed(() => eventIsFull(props.event))
const paidEvent = computed(() => props.event?.cost != null && Number(props.event.cost) > 0)
const submitLabel = computed(() => {
  if (full.value) return 'Join wait list'
  if (paidEvent.value && checkoutReady.value) return 'Register and pay'
  return 'Register'
})

const submit = async () => {
  formError.value = ''
  clearErrors()
  if (!players.value.length || addingPlayer.value) {
    const firstError = requiredText(firstName.value, 'First name')
    if (firstError) setError('firstName', firstError)
    const lastError = requiredText(lastName.value, 'Last name')
    if (lastError) setError('lastName', lastError)
  } else if (!playerId.value) {
    setError('player', 'Choose a player.')
  }
  if (!finish()) return
  saving.value = true
  const result = await manage.register({
    p_event_id: props.event.id,
    p_player_id: addingPlayer.value || !players.value.length ? null : (playerId.value || null),
    p_first_name: firstName.value || null,
    p_last_name: lastName.value || null,
    p_relationship: relationship.value
  })
  if (result.error) {
    saving.value = false
    formError.value = result.error.message || 'Could not register.'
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
  await rosterStore.loadRosterContext()
  if (players.value[0]) playerId.value = players.value[0].id
  if (props.event?.training_id) {
    const status = await loadCheckoutStatus(props.event.training_id)
    checkoutReady.value = status.chargesEnabled
  }
})
</script>
