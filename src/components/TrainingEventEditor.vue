<template>
  <ModalShell
    :title="event ? (canEdit ? 'Edit event' : 'Event') : 'Add event'"
    :parents="[{ label: backLabel }]"
    :current="event ? (canEdit ? 'Edit event' : 'Event') : 'Add event'"
    wide
    @close="$emit('close')"
  >
    <form class="space-y-3" novalidate @submit.prevent="save">
      <template v-if="canEdit">
        <div>
          <FormLabel html-for="training-event-date" required>Date</FormLabel>
          <input id="training-event-date" v-model="form.date" type="date" class="input-field" data-testid="training-event-date" />
          <FormError :message="errors.date" />
        </div>
        <div>
          <FormLabel html-for="training-event-time">Time</FormLabel>
          <input id="training-event-time" v-model="form.time" type="time" class="input-field" data-testid="training-event-time" />
        </div>
        <div>
          <FormLabel html-for="training-event-location" required>Location</FormLabel>
          <LocationSearch
            id="training-event-location"
            v-model="form.location"
            require-place
            placeholder="Search a rink, field, or venue"
            @place="onPlace"
            @unavailable="onPlacesUnavailable"
          />
          <FormError :message="errors.location" />
        </div>
        <fieldset class="space-y-1" data-testid="training-event-age">
          <legend class="text-sm font-medium text-gray-700 dark:text-gray-300">Age <span class="text-red-600 dark:text-red-400" aria-hidden="true">*</span></legend>
          <p class="text-xs text-gray-500 dark:text-gray-400">Choose at least one. Discover matches any age on the event.</p>
          <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1">
            <label v-for="age in ages" :key="age" class="flex items-center gap-2 text-sm">
              <input v-model="form.ageGroups" type="checkbox" :value="age" :data-testid="`training-age-${age}`" />
              {{ age }}
            </label>
          </div>
          <FormError :message="errors.ageGroups" />
        </fieldset>
        <div>
          <FormLabel html-for="training-event-gender" required>Gender</FormLabel>
          <select id="training-event-gender" v-model="form.gender" class="input-field" data-testid="training-event-gender">
            <option value="">Choose a gender</option>
            <option v-for="gender in genders" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
          </select>
          <FormError :message="errors.gender" />
        </div>
        <fieldset class="space-y-1">
          <legend class="text-sm font-medium text-gray-700 dark:text-gray-300">Skill range <span class="text-red-600 dark:text-red-400" aria-hidden="true">*</span></legend>
          <p class="text-xs text-gray-500 dark:text-gray-400">Choose at least one.</p>
          <label v-for="skill in TRAINING_SKILLS" :key="skill" class="flex items-center gap-2 text-sm">
            <input v-model="form.skills" type="checkbox" :value="skill" :data-testid="`training-skill-${skill}`" />
            {{ skill }}
          </label>
          <FormError :message="errors.skills" />
        </fieldset>
        <MoneyField
          id="training-event-cost"
          v-model="form.cost"
          label="Cost"
          testid="training-event-cost"
          :error="errors.cost"
        />
        <p class="text-xs text-gray-500">Leave cost blank for a free event. A free event stays unpaid.</p>
        <div>
          <FormLabel html-for="training-event-max" required>Max players</FormLabel>
          <input id="training-event-max" v-model="form.maxPlayers" type="number" min="1" class="input-field" data-testid="training-event-max" />
          <FormError :message="errors.maxPlayers" />
        </div>
        <fieldset class="space-y-1">
          <legend class="text-sm font-medium text-gray-700 dark:text-gray-300">Trainers <span class="text-red-600 dark:text-red-400" aria-hidden="true">*</span></legend>
          <label v-for="person in staff" :key="person.user_id" class="flex items-center gap-2 text-sm">
            <input v-model="form.trainerIds" type="checkbox" :value="person.user_id" />
            {{ person.display_name }}
          </label>
          <FormError :message="errors.trainers" />
        </fieldset>
        <div>
          <FormLabel html-for="training-event-description">Description</FormLabel>
          <textarea id="training-event-description" v-model="form.description" class="input-field" rows="3" data-testid="training-event-description"></textarea>
        </div>
      </template>

      <div v-if="event" class="space-y-2 pt-2 border-t border-gray-100 dark:border-slate-700">
        <p class="text-sm font-medium">Roster from the master list</p>
        <p class="text-xs text-gray-500">A player does not need to be on a team. Staff can register over the max.</p>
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
        <button v-if="staffPayLink" type="button" class="btn btn-secondary text-xs" data-testid="training-copy-pay-link" @click="copyPayLink">Copy pay link</button>
        <p v-if="!roster.length" class="text-sm text-gray-500">No players on the master roster yet. Add a player on Roster.</p>
      </div>

      <FormError :message="summary || formError" testid="training-event-error" />

      <div class="flex gap-2">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button v-if="canEdit" type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="training-event-save">{{ saving ? 'Saving...' : 'Save event' }}</button>
      </div>
    </form>
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import LocationSearch from './LocationSearch.vue'
import MoneyField from './MoneyField.vue'
import { TRAINING_SKILLS, useTrainingStore } from '../stores/trainings.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { genderChoicesForSport, genderLabel, resolvedTeamGender } from '../data/teamGender.js'
import { getSportAgeGroups, withCurrentValue } from '../data/sportOptions.js'
import { costLabel, eventAgeGroups, paymentStatusLabel, playerDisplayName } from '../utils/trainingFormat.js'
import { parseMoney } from '../utils/money.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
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
const placeId = ref(props.event?.place_id || (props.event?.location ? 'existing' : null))
const placesReady = ref(true)
const canEdit = computed(() => membership.isHeadTrainer)
const staff = computed(() => membership.staff)
const roster = computed(() => manage.roster)
const sportName = computed(() => props.training?.sports?.name || '')
const genders = computed(() => genderChoicesForSport(sportName.value))
const { errors, summary, clearErrors, setError, finish } = useFormErrors()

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
    notificationStore.success('Pay link copied', 'The pay link is on the clipboard.')
  } catch {
    notificationStore.success('Pay link', staffPayLink.value)
  }
}

const onPlacesUnavailable = () => {
  placesReady.value = false
  if (form.location && !placeId.value) placeId.value = 'typed'
}

const probePlaces = async () => {
  try {
    const { data } = await supabase.auth.getSession()
    const token = data.session?.access_token
    if (!token) return
    const response = await fetch('/api/places', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`
      },
      body: JSON.stringify({ query: 'rink' })
    })
    if (response.status === 503) onPlacesUnavailable()
  } catch {
    onPlacesUnavailable()
  }
}

const ensureTrainer = () => {
  if (!form.trainerIds.length && staff.value[0]?.user_id) {
    form.trainerIds = [staff.value[0].user_id]
  }
}

const onPlace = (place) => {
  placeId.value = place?.placeId || (placesReady.value ? null : 'typed')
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
  clearErrors()
  ensureTrainer()
  const dateError = requiredText(form.date, 'Date')
  if (dateError) setError('date', dateError)
  const locationError = requiredText(form.location, 'Location')
  if (locationError) setError('location', locationError)
  else if (!placeId.value) {
    await probePlaces()
    if (placesReady.value && form.location.trim() && !placeId.value) {
      setError('location', 'Choose a place from the list.')
    }
  }
  if (!form.ageGroups.length) setError('ageGroups', 'Choose at least one age.')
  const genderError = requiredText(form.gender, 'Gender')
  if (genderError) setError('gender', genderError)
  if (!form.skills.length) setError('skills', 'Choose a skill range.')
  const cost = parseMoney(form.cost, { allowBlank: true })
  if (cost.error) setError('cost', cost.error)
  const max = Number(form.maxPlayers)
  if (!Number.isInteger(max) || max < 1) setError('maxPlayers', 'Max players must be at least 1.')
  ensureTrainer()
  if (!form.trainerIds.length) setError('trainers', 'Choose a trainer.')
  if (!finish()) return
  saving.value = true
  try {
    const coords = await trainingStore.resolveLocation(form.location, placeId.value === 'existing' || placeId.value === 'typed' ? null : placeId.value)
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
      p_cost: cost.value,
      p_max_players: max,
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
  ensureTrainer()
  await probePlaces()
  if (props.event) {
    await Promise.all([
      manage.loadRoster(props.training.id),
      manage.loadRegistrations(props.training.id)
    ])
  }
})

watch(staff, ensureTrainer)
</script>
