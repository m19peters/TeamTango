<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <form class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6 space-y-3" @submit.prevent="submit">
      <Breadcrumbs :parents="[{ label: backLabel, onClick: () => $emit('close') }]" current="Register" testid="modal-breadcrumbs" />
      <p class="text-sm text-gray-700 dark:text-gray-200">{{ event.event_date }} {{ event.location }}</p>
      <p v-if="full" class="text-sm text-amber-700">This event is full. Registering joins the wait list.</p>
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
        <button type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="training-register-submit">{{ saving ? 'Saving...' : 'Register' }}</button>
      </div>
    </form>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import { useRosterStore } from '../stores/roster.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { eventIsFull, playerDisplayName } from '../utils/trainingFormat.js'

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
const addingPlayer = ref(false)
const players = computed(() => rosterStore.myPlayers)
const full = computed(() => eventIsFull(props.event))

const submit = async () => {
  saving.value = true
  const result = await manage.register({
    p_event_id: props.event.id,
    p_player_id: addingPlayer.value ? null : (playerId.value || null),
    p_first_name: firstName.value || null,
    p_last_name: lastName.value || null,
    p_relationship: relationship.value
  })
  saving.value = false
  if (!result.error) {
    await rosterStore.loadRosterContext()
    emit('saved', result.data)
  }
}

onMounted(async () => {
  if (!rosterStore.myPlayers.length) await rosterStore.loadRosterContext()
  if (players.value[0]) playerId.value = players.value[0].id
})
</script>
