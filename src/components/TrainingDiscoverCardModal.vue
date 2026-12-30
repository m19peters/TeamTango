<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[90vh] overflow-y-auto p-6 space-y-3">
      <Breadcrumbs :parents="[{ label: backLabel, onClick: () => $emit('close') }]" :current="training.name" testid="modal-breadcrumbs" />
      <div class="flex items-start justify-between gap-3">
        <div>
          <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ training.name }}</h3>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ training.sport_name }}</p>
        </div>
        <FollowButton kind="training" :target-id="training.id" />
      </div>
      <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
        <select v-model="filters.age" class="input-field">
          <option value="">All ages</option>
          <option v-for="age in ages" :key="age" :value="age">{{ age }}</option>
        </select>
        <select v-model="filters.gender" class="input-field">
          <option value="">All genders</option>
          <option value="boys">boys</option>
          <option value="girls">girls</option>
        </select>
        <select v-model="filters.skill" class="input-field">
          <option value="">All skills</option>
          <option v-for="skill in TRAINING_SKILLS" :key="skill" :value="skill">{{ skill }}</option>
        </select>
        <input v-model="filters.date" type="date" class="input-field" />
      </div>
      <TrainingEventCard v-for="event in visibleEvents" :key="event.id" :event="event" show-meta :testid="`discover-event-${event.id}`">
        <template #actions>
          <div class="flex flex-col gap-2">
            <button
              type="button"
              class="btn btn-primary text-xs"
              :data-testid="`training-register-${event.id}`"
              @click="registerEvent = event"
            >
              Register
            </button>
            <button
              v-if="event.my_status"
              type="button"
              class="btn btn-secondary text-xs"
              @click="cancel(event)"
            >
              Cancel signup
            </button>
          </div>
        </template>
      </TrainingEventCard>
      <p v-if="!visibleEvents.length" class="text-sm text-gray-500">No upcoming events match these filters.</p>
    </div>
    <TrainingRegisterModal
      v-if="registerEvent"
      :event="registerEvent"
      :back-label="training.name"
      @close="registerEvent = null"
      @saved="onRegistered"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import FollowButton from './FollowButton.vue'
import TrainingEventCard from './TrainingEventCard.vue'
import TrainingRegisterModal from './TrainingRegisterModal.vue'
import { TRAINING_SKILLS } from '../stores/trainings.js'
import { eventAgeGroups } from '../utils/trainingFormat.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useFollowStore } from '../stores/follows.js'
import { useRosterStore } from '../stores/roster.js'

const props = defineProps({
  training: { type: Object, required: true },
  backLabel: { type: String, default: 'Discover' }
})
defineEmits(['close'])

const manage = useTrainingManageStore()
const membership = useTrainingMembershipStore()
const followStore = useFollowStore()
const rosterStore = useRosterStore()
const events = ref([])
const registerEvent = ref(null)
const filters = reactive({ age: '', gender: '', skill: '', date: '' })

const ages = computed(() => [...new Set(events.value.flatMap(event => eventAgeGroups(event)))])
const visibleEvents = computed(() => events.value.filter((event) => {
  if (filters.age && !eventAgeGroups(event).includes(filters.age)) return false
  if (filters.gender === 'girls' && event.gender !== 'girls') return false
  if (filters.gender === 'boys' && event.gender === 'girls') return false
  if (filters.skill && !(event.skill_levels || []).includes(filters.skill)) return false
  if (filters.date && event.event_date !== filters.date) return false
  return true
}))

const reload = async () => {
  events.value = await manage.loadEvents(props.training.id, true)
}

const cancel = async (event) => {
  if (!rosterStore.myPlayers.length) await rosterStore.loadRosterContext()
  for (const player of rosterStore.myPlayers) {
    await manage.cancelRegistration(event.id, player.id)
  }
  await reload()
}

const onRegistered = async () => {
  registerEvent.value = null
  await membership.load()
  await followStore.loadFollows()
  await reload()
}

onMounted(reload)
</script>
