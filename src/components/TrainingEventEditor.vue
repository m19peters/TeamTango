<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <form class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[90vh] overflow-y-auto p-6 space-y-3" @submit.prevent="save">
      <Breadcrumbs :parents="[{ label: backLabel, onClick: () => $emit('close') }]" :current="event ? 'Edit event' : 'Add event'" testid="modal-breadcrumbs" />
      <template v-if="canEdit">
        <label class="block text-sm">Date
          <input v-model="form.date" type="date" required class="input-field mt-1" data-testid="training-event-date" />
        </label>
        <label class="block text-sm">Time
          <input v-model="form.time" type="time" class="input-field mt-1" data-testid="training-event-time" />
        </label>
        <label class="block text-sm">Location
          <LocationSearch v-model="form.location" class="mt-1" required @place="onPlace" />
        </label>
        <fieldset class="space-y-1" data-testid="training-event-age">
          <legend class="text-sm">Age</legend>
          <p class="text-xs text-gray-500 dark:text-gray-400">Choose at least one.</p>
          <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1">
            <label v-for="age in ages" :key="age" class="flex items-center gap-2 text-sm">
              <input v-model="form.ageGroups" type="checkbox" :value="age" :data-testid="`training-age-${age}`" />
              {{ age }}
            </label>
          </div>
        </fieldset>
        <label class="block text-sm">Gender
          <select v-model="form.gender" required class="input-field mt-1" data-testid="training-event-gender">
            <option v-for="gender in genders" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
          </select>
        </label>
        <fieldset class="space-y-1">
          <legend class="text-sm">Skill range</legend>
          <p class="text-xs text-gray-500 dark:text-gray-400">Choose at least one.</p>
          <label v-for="skill in TRAINING_SKILLS" :key="skill" class="flex items-center gap-2 text-sm">
            <input v-model="form.skills" type="checkbox" :value="skill" :data-testid="`training-skill-${skill}`" />
            {{ skill }}
          </label>
        </fieldset>
        <label class="block text-sm">Cost
          <input v-model="form.cost" type="number" min="0" step="0.01" class="input-field mt-1" data-testid="training-event-cost" />
        </label>
        <p v-if="event" class="text-xs text-gray-500">{{ costLabel(event.cost) }} · a free event stays unpaid.</p>
        <label class="block text-sm">Max players
          <input v-model="form.maxPlayers" type="number" min="1" required class="input-field mt-1" data-testid="training-event-max" />
        </label>
        <fieldset class="space-y-1">
          <legend class="text-sm">Trainers</legend>
          <label v-for="person in staff" :key="person.user_id" class="flex items-center gap-2 text-sm">
            <input v-model="form.trainerIds" type="checkbox" :value="person.user_id" />
            {{ person.display_name }}
          </label>
        </fieldset>
        <label class="block text-sm">Description
          <textarea v-model="form.description" class="input-field mt-1" rows="3" data-testid="training-event-description"></textarea>
        </label>
      </template>

      <div v-if="event" class="space-y-2 pt-2 border-t border-gray-100 dark:border-slate-700">
        <p class="text-sm font-medium">Roster from the master list</p>
        <div v-for="row in roster" :key="row.player_id" class="flex items-center justify-between gap-2 text-sm">
          <span>{{ playerDisplayName(row.player) }}</span>
          <button
            v-if="registrationStatus(row.player_id) !== 'registered'"
            type="button"
            class="btn btn-secondary text-xs"
            :data-testid="`training-staff-register-${row.player_id}`"
            @click="rosterPlayer(row.player_id)"
          >
            Register
          </button>
          <span v-else class="text-xs text-gray-500">{{ rosterPaymentLabel(row.player_id) }}</span>
        </div>
        <p v-if="staffPayLink" class="text-xs break-all" data-testid="training-staff-pay-link">Pay link: {{ staffPayLink }}</p>
        <button v-if="staffPayLink" type="button" class="btn btn-secondary text-xs" data-testid="training-copy-pay-link" @click="copyPayLink">Copy pay link</button>
        <p v-if="!roster.length" class="text-sm text-gray-500">No players on the master roster yet.</p>
      </div>

      <p v-if="formError" class="text-sm text-red-700 dark:text-red-300" data-testid="training-event-error">{{ formError }}</p>

      <div class="flex gap-2">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button v-if="canEdit" type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="training-event-save">{{ saving ? 'Saving...' : 'Save event' }}</button>
      </div>
    </form>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import LocationSearch from './LocationSearch.vue'
import { TRAINING_SKILLS, useTrainingStore } from '../stores/trainings.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { genderChoicesForSport, genderLabel, resolvedTeamGender } from '../data/teamGender.js'
import { getSportAgeGroups, withCurrentValue } from '../data/sportOptions.js'
import { costLabel, eventAgeGroups, paymentStatusLabel, playerDisplayName } from '../utils/trainingFormat.js'
import { useNotificationStore } from '../stores/notifications.js'

const props = defineProps({
  training: { type: Object, required: true },
  event: { type: Object, default: null },
  backLabel: { type: String, default: 'Calendar' }
})
const emit = defineEmits(['close', 'saved'])

const trainingStore = useTrainingStore()
const manage = useTrainingManageStore()
const membership = useTrainingMembershipStore()
const notificationStore = useNotificationStore()
const saving = ref(false)
const staffPayLink = ref('')
const formError = ref('')
const placeId = ref(props.event?.place_id || null)
const canEdit = computed(() => membership.isHeadTrainer)
const staff = computed(() => membership.staff)
const roster = computed(() => manage.roster)
const sportName = computed(() => props.training?.sports?.name || '')
const genders = computed(() => genderChoicesForSport(sportName.value))

const form = reactive({
  date: props.event?.event_date || '',
  time: props.event?.event_time ? String(props.event.event_time).slice(0, 5) : '',
  location: props.event?.location || '',
  ageGroups: eventAgeGroups(props.event),
  gender: props.event?.gender || resolvedTeamGender(sportName.value, '') || genders.value[0] || 'coed',
  skills: [...(props.event?.skill_levels || [])],
  cost: props.event?.cost ?? '',
  maxPlayers: props.event?.max_players || 1,
  trainerIds: [...(props.event?.trainer_ids || [])],
  description: props.event?.description || ''
})

const ages = computed(() => {
  let options = getSportAgeGroups(sportName.value)
  for (const age of form.ageGroups) options = withCurrentValue(options, age)
  return options
})

const registrationRow = (playerId) => manage.registrations.find(row => row.event_id === props.event?.id && row.player_id === playerId && row.status !== 'cancelled')
const registrationStatus = (playerId) => registrationRow(playerId)?.status
const rosterPaymentLabel = (playerId) => {
  const row = registrationRow(playerId)
  if (!row) return 'Registered'
  const paid = paymentStatusLabel({ ...row, event: props.event })
  return paid ? `Registered · ${paid}` : 'Registered'
}

const copyPayLink = async () => {
  if (!staffPayLink.value) return
  try {
    await navigator.clipboard.writeText(staffPayLink.value)
    notificationStore.success('Pay link copied', staffPayLink.value)
  } catch {
    notificationStore.success('Pay link', staffPayLink.value)
  }
}

const onPlace = (place) => {
  placeId.value = place.placeId
}

const rosterPlayer = async (playerId) => {
  const result = await manage.staffRegister(props.event.id, playerId)
  if (!result.error) {
    staffPayLink.value = result.payLink || ''
    if (result.payLink) notificationStore.success('Registered', 'Send the family this pay link.')
    await manage.loadRegistrations(props.training.id)
    await manage.loadEvents(props.training.id)
  }
}

const save = async () => {
  formError.value = ''
  if (!form.location.trim()) {
    formError.value = 'Location is required.'
    return
  }
  if (!form.ageGroups.length) {
    formError.value = 'Choose an age.'
    return
  }
  if (!form.skills.length) {
    formError.value = 'Choose a skill range.'
    return
  }
  if (!form.trainerIds.length) {
    formError.value = 'Choose a trainer.'
    return
  }
  saving.value = true
  try {
    const coords = await trainingStore.resolveLocation(form.location, placeId.value)
    const result = await manage.saveEvent({
      p_training_id: props.training.id,
      p_event_id: props.event?.id || null,
      p_event_date: form.date,
      p_event_time: form.time || null,
      p_location: form.location,
      p_place_id: coords.placeId,
      p_latitude: coords.latitude,
      p_longitude: coords.longitude,
      p_age_group: form.ageGroups[0],
      p_age_groups: form.ageGroups,
      p_gender: form.gender,
      p_skill_levels: form.skills,
      p_cost: form.cost === '' ? null : Number(form.cost),
      p_max_players: Number(form.maxPlayers),
      p_description: form.description,
      p_trainer_ids: form.trainerIds
    })
    if (result.error) {
      formError.value = result.error.message || 'Could not save event.'
      return
    }
    emit('saved')
  } catch (error) {
    formError.value = error.message || 'Could not save event.'
  } finally {
    saving.value = false
  }
}

onMounted(async () => {
  await membership.loadStaff(props.training.id)
  if (!form.trainerIds.length && staff.value[0]) form.trainerIds = [staff.value[0].user_id]
  if (props.event) {
    await Promise.all([
      manage.loadRoster(props.training.id),
      manage.loadRegistrations(props.training.id)
    ])
  }
})
</script>
