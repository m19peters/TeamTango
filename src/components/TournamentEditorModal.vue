<template>
  <ModalShell :title="heading" :parents="[{ label: backLabel }]" :current="heading" wide @close="$emit('close')">
    <form class="space-y-4" novalidate @submit.prevent="save">
      <div>
        <FormLabel html-for="tournament-name" required>{{ kindTitle }} name</FormLabel>
        <input id="tournament-name" v-model="form.name" class="input-field" maxlength="120" data-testid="tournament-name" />
        <FormError :message="errors.name" />
      </div>
      <div>
        <FormLabel html-for="tournament-sport" required>Sport</FormLabel>
        <select id="tournament-sport" v-model="form.sportId" class="input-field" data-testid="tournament-sport">
          <option value="">Choose a sport</option>
          <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
        </select>
        <FormError :message="errors.sport" />
      </div>
      <div v-if="resolvedKind === 'tournament'" class="space-y-3">
        <div v-if="genderChoices.length === 1">
          <p class="block text-sm font-medium mb-1">Gender</p>
          <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="tournament-gender-fixed">{{ genderLabel(genderChoices[0]) }}</p>
        </div>
        <div v-else>
          <FormLabel html-for="tournament-gender" required>Gender</FormLabel>
          <select id="tournament-gender" v-model="form.gender" class="input-field" data-testid="tournament-gender">
            <option value="">Choose a gender</option>
            <option v-for="gender in genderChoices" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
          </select>
          <FormError :message="errors.gender" />
        </div>
        <div>
          <FormLabel required>Age groups</FormLabel>
          <p class="text-xs text-gray-500 mb-2">Choose the age groups this tournament wants to attract. Divisions are created later.</p>
          <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1" data-testid="tournament-age-groups">
            <label v-for="age in ageOptions" :key="age" class="flex items-center gap-2 text-sm">
              <input v-model="form.ageGroups" type="checkbox" :value="age" />
              {{ age }}
            </label>
          </div>
          <FormError :message="errors.ageGroups" />
        </div>
        <div>
          <FormLabel required>Skill levels</FormLabel>
          <p class="text-xs text-gray-500 mb-2">Choose the skill levels this tournament wants to attract.</p>
          <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1" data-testid="tournament-skill-levels">
            <label v-for="level in levelOptions" :key="level" class="flex items-center gap-2 text-sm">
              <input v-model="form.skillLevels" type="checkbox" :value="level" />
              {{ level }}
            </label>
          </div>
          <FormError :message="errors.skillLevels" />
        </div>
      </div>
      <div class="grid grid-cols-2 gap-3">
        <div>
          <FormLabel html-for="tournament-start" required>Start date</FormLabel>
          <input id="tournament-start" v-model="form.startDate" type="date" class="input-field" data-testid="tournament-start" />
          <FormError :message="errors.startDate" />
        </div>
        <div>
          <FormLabel html-for="tournament-end" required>End date</FormLabel>
          <input id="tournament-end" v-model="form.endDate" type="date" class="input-field" data-testid="tournament-end" />
          <FormError :message="errors.endDate" />
        </div>
      </div>
      <div>
        <FormLabel html-for="tournament-city">City</FormLabel>
        <LocationSearch id="tournament-city" v-model="form.city" require-place placeholder="Search a city" @place="onCityPlace" @unavailable="onPlacesUnavailable" />
        <FormError :message="errors.city" />
      </div>
      <div>
        <FormLabel html-for="tournament-state">State</FormLabel>
        <input id="tournament-state" v-model="form.state" class="input-field" data-testid="tournament-state" />
      </div>
      <div>
        <FormLabel html-for="tournament-venue">Venue</FormLabel>
        <LocationSearch id="tournament-venue" v-model="form.venue" require-place placeholder="Search a rink, field, or venue" @place="onVenuePlace" @unavailable="onPlacesUnavailable" />
        <FormError :message="errors.venue" />
      </div>
      <div>
        <FormLabel html-for="tournament-registration">Registration</FormLabel>
        <textarea id="tournament-registration" v-model="form.registration" class="input-field" rows="2"></textarea>
      </div>
      <div v-if="canSetPayments" class="space-y-3" data-testid="tournament-payment-setup">
        <MoneyField
          id="tournament-deposit"
          v-model="form.depositAmount"
          label="Deposit amount"
          testid="tournament-deposit"
          :error="errors.depositAmount"
        />
        <MoneyField
          id="tournament-full-amount"
          v-model="form.fullAmount"
          label="Full amount"
          testid="tournament-full-amount"
          :error="errors.fullAmount"
        />
        <div>
          <FormLabel html-for="tournament-balance-due">Date the full amount is due</FormLabel>
          <input id="tournament-balance-due" v-model="form.balanceDueDate" class="input-field" type="date" data-testid="tournament-balance-due" />
          <FormError :message="errors.balanceDueDate" />
        </div>
        <p class="text-xs text-gray-500 dark:text-gray-400">A confirmed team pays the deposit first, then the rest by that date. Leave the amounts blank if the tournament is free.</p>
      </div>
      <div>
        <FormLabel html-for="tournament-details">Details</FormLabel>
        <textarea id="tournament-details" v-model="form.details" class="input-field" rows="3"></textarea>
      </div>
      <label class="flex items-center gap-2 text-sm"><input v-model="form.published" type="checkbox" /> Publish this {{ kindNoun }}</label>
      <FormError :message="summary" testid="tournament-editor-error" />
      <div class="flex gap-3">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="tournament-save">{{ saving ? 'Saving...' : `Save ${kindNoun}` }}</button>
      </div>
    </form>
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { getSportAgeGroups, getSportLevels, withCurrentValue } from '../data/sportOptions.js'
import { isTraining } from '../utils/eventKind.js'
import { defaultTournamentGender, genderLabel, tournamentGenderChoices } from '../data/teamGender.js'
import { isTournamentDirector, saveTournamentPaymentSetup } from '../services/assignmentPayments.js'
import { useNotificationStore } from '../stores/notifications.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
import { parseMoney } from '../utils/money.js'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import LocationSearch from './LocationSearch.vue'
import MoneyField from './MoneyField.vue'

const props = defineProps({
  tournament: { type: Object, default: null },
  eventKind: { type: String, default: 'tournament' },
  backLabel: { type: String, default: 'Tournaments' }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const notificationStore = useNotificationStore()
const saving = ref(false)
const cityPlaceId = ref(null)
const venuePlaceId = ref(null)
const placesReady = ref(true)
const { errors, summary, clearErrors, setError, finish } = useFormErrors()
const resolvedKind = computed(() => (isTraining(props.tournament) || props.eventKind === 'training' ? 'training' : 'tournament'))
const kindNoun = computed(() => resolvedKind.value)
const heading = computed(() => (props.tournament ? `Edit ${kindNoun.value}` : `Add ${kindNoun.value}`))
const kindTitle = computed(() => (resolvedKind.value === 'training' ? 'Training' : 'Tournament'))
const form = reactive({
  name: '',
  sportId: '',
  startDate: '',
  endDate: '',
  city: '',
  state: '',
  venue: '',
  registration: '',
  details: '',
  published: true,
  eventKind: 'tournament',
  ageGroups: [],
  skillLevels: [],
  gender: '',
  depositAmount: '',
  fullAmount: '',
  balanceDueDate: ''
})
const canSetPayments = ref(!props.tournament && props.eventKind !== 'training')
const sportName = computed(() => teamStore.sports.find(sport => sport.id === form.sportId)?.name || '')
const ageOptions = computed(() => form.ageGroups.reduce((options, age) => withCurrentValue(options, age), getSportAgeGroups(sportName.value)))
const levelOptions = computed(() => form.skillLevels.reduce((options, level) => withCurrentValue(options, level), getSportLevels(sportName.value)))
const genderChoices = computed(() => tournamentGenderChoices(sportName.value))

const onPlacesUnavailable = () => {
  placesReady.value = false
  if (form.city && !cityPlaceId.value) cityPlaceId.value = 'typed'
  if (form.venue && !venuePlaceId.value) venuePlaceId.value = 'typed'
}

const stateFromPlace = (place) => {
  if (place?.state) return place.state
  const parts = String(place?.detail || place?.label || '').split(',').map(part => part.trim()).filter(Boolean)
  if (parts.length >= 2 && /^(USA|United States|Canada)$/i.test(parts[parts.length - 1])) {
    return parts[parts.length - 2]
  }
  return ''
}

const onCityPlace = (place) => {
  cityPlaceId.value = place?.placeId || (placesReady.value ? null : 'typed')
  if (!place?.placeId) return
  if (place.city) form.city = place.city
  else if (place.name) form.city = place.name
  const state = stateFromPlace(place)
  if (state) form.state = state
}

const onVenuePlace = (place) => {
  venuePlaceId.value = place?.placeId || (placesReady.value ? null : 'typed')
  if (!place?.placeId) return
  form.venue = place.name || place.label || form.venue
  if (place.city && !form.city) {
    form.city = place.city
    cityPlaceId.value = cityPlaceId.value || place.placeId
  }
  const state = stateFromPlace(place)
  if (state && !form.state) form.state = state
}

const validate = () => {
  clearErrors()
  const nameError = requiredText(form.name, `${kindTitle.value} name`)
  if (nameError) setError('name', nameError)
  const sportError = requiredText(form.sportId, 'Sport')
  if (sportError) setError('sport', sportError)
  if (resolvedKind.value === 'tournament') {
    if (genderChoices.value.length !== 1 && !form.gender) setError('gender', 'Gender is required.')
    if (!form.ageGroups.length) setError('ageGroups', 'Choose at least one age group.')
    if (!form.skillLevels.length) setError('skillLevels', 'Choose at least one skill level.')
  }
  const startError = requiredText(form.startDate, 'Start date')
  if (startError) setError('startDate', startError)
  const endError = requiredText(form.endDate, 'End date')
  if (endError) setError('endDate', endError)
  else if (form.startDate && form.endDate < form.startDate) setError('endDate', 'End date must be on or after the start date.')
  if (String(form.city || '').trim() && placesReady.value && !cityPlaceId.value) {
    setError('city', 'Choose a city from the place list.')
  }
  if (String(form.venue || '').trim() && placesReady.value && !venuePlaceId.value) {
    setError('venue', 'Choose a venue from the place list.')
  }
  if (canSetPayments.value) {
    const deposit = parseMoney(form.depositAmount, { allowBlank: true })
    if (deposit.error) setError('depositAmount', deposit.error)
    const full = parseMoney(form.fullAmount, { allowBlank: true })
    if (full.error) setError('fullAmount', full.error)
    if (full.value != null && full.value > 0 && !form.balanceDueDate) {
      setError('balanceDueDate', 'Date the full amount is due is required when a full amount is set.')
    }
  }
  return finish()
}

const save = async () => {
  if (!validate()) return
  saving.value = true
  form.eventKind = resolvedKind.value
  if (resolvedKind.value === 'tournament' && genderChoices.value.length === 1) form.gender = genderChoices.value[0]
  const result = await tournamentStore.saveTournament(form, props.tournament?.id || null)
  if (!result.error && canSetPayments.value && result.data?.id) {
    try {
      await saveTournamentPaymentSetup(result.data.id, {
        depositAmount: form.depositAmount,
        fullAmount: form.fullAmount,
        balanceDueDate: form.balanceDueDate
      })
    } catch (error) {
      saving.value = false
      notificationStore.error('Could Not Save Tournament Payments', error.message)
      return
    }
  }
  saving.value = false
  if (!result.error) emit('saved', result.data)
}

onMounted(async () => {
  form.eventKind = resolvedKind.value
  if (!teamStore.sports.length) await teamStore.loadSports()
  canSetPayments.value = resolvedKind.value === 'tournament' && (!props.tournament || await isTournamentDirector(props.tournament.id))
  if (!props.tournament) return
  form.depositAmount = props.tournament.deposit_amount ?? ''
  form.fullAmount = props.tournament.full_amount ?? ''
  form.balanceDueDate = props.tournament.balance_due_date || ''
  form.name = props.tournament.name || ''
  form.sportId = props.tournament.sport_id || ''
  form.startDate = props.tournament.start_date || ''
  form.endDate = props.tournament.end_date || ''
  form.city = props.tournament.city || ''
  form.state = props.tournament.state || ''
  form.venue = props.tournament.venue || ''
  form.registration = props.tournament.registration || ''
  form.details = props.tournament.details || ''
  form.published = props.tournament.published !== false
  form.ageGroups = [...(props.tournament.age_groups || [])]
  form.skillLevels = [...(props.tournament.skill_levels || [])]
  form.gender = props.tournament.gender || ''
  cityPlaceId.value = form.city ? 'existing' : null
  venuePlaceId.value = form.venue ? 'existing' : null
})

watch(() => form.sportId, (next, previous) => {
  if (!previous || next === previous) return
  const ages = getSportAgeGroups(sportName.value)
  const levels = getSportLevels(sportName.value)
  form.ageGroups = form.ageGroups.filter(age => ages.includes(age))
  form.skillLevels = form.skillLevels.filter(level => levels.includes(level))
  const choices = tournamentGenderChoices(sportName.value)
  if (choices.length === 1) form.gender = choices[0]
  else if (!choices.includes(form.gender)) form.gender = defaultTournamentGender(sportName.value)
})
</script>
