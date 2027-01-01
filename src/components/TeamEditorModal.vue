<template>
  <ModalShell :title="heading" :parents="crumbs" :current="heading" wide @close="$emit('close')">
    <form class="space-y-4" novalidate @submit.prevent="save">
      <div>
        <FormLabel>Team logo</FormLabel>
        <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" @change="onLogo" />
      </div>
      <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div>
          <FormLabel html-for="team-name" required>Team name</FormLabel>
          <input id="team-name" v-model="form.name" class="input-field" maxlength="100" />
          <FormError :message="errors.name" />
        </div>
        <div>
          <FormLabel html-for="team-sport" required>Sport</FormLabel>
          <select id="team-sport" v-model="form.sport" class="input-field" @change="onSportChanged">
            <option value="">Choose a sport</option>
            <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.name">{{ sport.name }}</option>
          </select>
          <FormError :message="errors.sport" />
        </div>
        <div>
          <FormLabel html-for="team-age" required>Age group</FormLabel>
          <select id="team-age" v-model="form.ageGroup" class="input-field" :disabled="!form.sport">
            <option value="">Choose an age group</option>
            <option v-for="age in ageOptions" :key="age" :value="age">{{ age }}</option>
          </select>
          <FormError :message="errors.ageGroup" />
        </div>
        <div v-if="sportSetsGender(form.sport)">
          <p class="block text-sm font-medium mb-1">Gender</p>
          <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-gender-fixed">{{ genderLabel(sportGender(form.sport)) }}</p>
        </div>
        <div v-else>
          <FormLabel html-for="team-gender" required>Gender</FormLabel>
          <select id="team-gender" v-model="form.gender" class="input-field" :disabled="!form.sport" data-testid="team-gender">
            <option value="">Choose boys, girls, or co-ed</option>
            <option v-for="gender in genderOptions" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
          </select>
          <FormError :message="errors.gender" />
        </div>
        <div>
          <FormLabel html-for="team-level" required>Level</FormLabel>
          <select id="team-level" v-model="form.skillLevel" class="input-field" :disabled="!form.sport">
            <option value="">Choose a level</option>
            <option v-for="level in levelOptions" :key="level" :value="level">{{ level }}</option>
          </select>
          <FormError :message="errors.skillLevel" />
        </div>
        <div>
          <FormLabel html-for="team-rating" required>Rating</FormLabel>
          <input
            id="team-rating"
            v-model="form.rating"
            class="input-field"
            type="number"
            inputmode="decimal"
            :min="TEAM_RATING_MIN"
            :max="TEAM_RATING_MAX"
            :step="TEAM_RATING_STEP"
            :placeholder="TEAM_RATING_RANGE"
            aria-describedby="team-rating-help"
            data-testid="team-rating"
          />
          <p id="team-rating-help" class="mt-1 text-xs text-gray-500 dark:text-gray-400">{{ ratingHelp }}</p>
          <FormError :message="errors.rating" testid="team-rating-error" />
        </div>
        <div>
          <FormLabel html-for="team-phone" required>Phone</FormLabel>
          <input id="team-phone" v-model="form.phone" class="input-field" />
          <FormError :message="errors.phone" />
        </div>
        <div>
          <FormLabel html-for="team-city" required>City</FormLabel>
          <LocationSearch id="team-city" v-model="form.city" require-place placeholder="Search a city" @place="onCityPlace" @unavailable="onPlacesUnavailable" />
          <FormError :message="errors.city" />
        </div>
        <div>
          <FormLabel html-for="team-state" required>State or province</FormLabel>
          <input id="team-state" v-model="form.state" class="input-field" />
          <FormError :message="errors.state" />
        </div>
        <div>
          <FormLabel html-for="team-zip" required>ZIP</FormLabel>
          <input id="team-zip" v-model="form.zip" class="input-field" />
          <FormError :message="errors.zip" />
        </div>
        <div>
          <FormLabel html-for="team-venue" required>Home venue</FormLabel>
          <LocationSearch id="team-venue" v-model="form.homeVenue" require-place placeholder="Search a rink, field, or venue" @place="onVenuePlace" @unavailable="onPlacesUnavailable" />
          <FormError :message="errors.homeVenue" />
        </div>
        <div>
          <FormLabel html-for="team-season" required>Season</FormLabel>
          <input id="team-season" v-model="form.season" class="input-field" />
          <FormError :message="errors.season" />
        </div>
        <div>
          <FormLabel html-for="team-season-year" required>Season year</FormLabel>
          <select id="team-season-year" v-model="form.seasonYear" class="input-field">
            <option v-for="year in seasonYears" :key="year" :value="year">{{ year }}</option>
          </select>
          <FormError :message="errors.seasonYear" />
        </div>
      </div>
      <div>
        <FormLabel html-for="team-description">Team description</FormLabel>
        <textarea id="team-description" v-model="form.description" class="input-field" rows="3"></textarea>
      </div>
      <div v-if="showPublicMessage">
        <FormLabel html-for="team-public-message">Public message</FormLabel>
        <textarea id="team-public-message" v-model="form.publicMessage" class="input-field" rows="3" maxlength="2000" data-testid="team-editor-public-message"></textarea>
      </div>
      <div v-if="showPrivateMessage">
        <FormLabel html-for="team-private-message">Private team message</FormLabel>
        <textarea id="team-private-message" v-model="form.privateMessage" class="input-field" rows="3" maxlength="2000" data-testid="team-editor-private-message"></textarea>
      </div>
      <fieldset class="space-y-2">
        <legend class="text-sm font-medium text-gray-700 dark:text-gray-300">Does this team require a guardian?</legend>
        <label class="flex items-center gap-2 text-sm"><input v-model="form.requiresGuardian" type="radio" :value="true" /> Yes, a guardian is required</label>
        <label class="flex items-center gap-2 text-sm"><input v-model="form.requiresGuardian" type="radio" :value="false" /> No, players can join without a guardian</label>
      </fieldset>
      <FormError :message="summary" testid="team-editor-error" />
      <div class="flex gap-3">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1" :disabled="saving">{{ saving ? 'Saving...' : 'Save team' }}</button>
      </div>
    </form>
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { getSportAgeGroups, getSportLevels, withCurrentValue } from '../data/sportOptions.js'
import {
  TEAM_RATING_ERROR,
  TEAM_RATING_MAX,
  TEAM_RATING_MIN,
  TEAM_RATING_RANGE,
  TEAM_RATING_REQUIRED,
  TEAM_RATING_STEP,
  isValidTeamRating
} from '../data/teamRating.js'
import { allowedSeasonYears } from '../data/seasonOptions.js'
import { genderChoicesForSport, genderLabel, sportGender, sportSetsGender } from '../data/teamGender.js'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from '../stores/notifications.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import LocationSearch from './LocationSearch.vue'

const props = defineProps({
  team: { type: Object, default: null },
  deferSave: { type: Boolean, default: false },
  title: { type: String, default: '' },
  backLabel: { type: String, default: 'Teams' },
  ancestors: { type: Array, default: () => [] }
})
const emit = defineEmits(['close', 'saved'])
const heading = computed(() => props.title || (props.team ? 'Edit team' : 'Create new team'))
const crumbs = computed(() => [
  ...props.ancestors.map(ancestor => ({
    label: ancestor.label,
    onClick: () => {
      emit('close')
      ancestor.onClick?.()
    }
  })),
  { label: props.backLabel, onClick: () => emit('close') }
])
const teamStore = useTeamStore()
const membership = useTeamMembershipStore()
const notificationStore = useNotificationStore()
const saving = ref(false)
const cityPlaceId = ref(null)
const venuePlaceId = ref(null)
const placesReady = ref(true)
const { errors, summary, clearErrors, setError, finish } = useFormErrors()
const form = reactive({
  name: '',
  sport: '',
  ageGroup: '',
  gender: '',
  skillLevel: '',
  phone: '',
  city: '',
  state: '',
  zip: '',
  homeVenue: '',
  venueAddress: '',
  description: '',
  season: '',
  seasonYear: allowedSeasonYears()[0],
  rating: '',
  requiresGuardian: true,
  publicMessage: '',
  privateMessage: '',
  logo: null,
  deleteLogo: false
})

const seasonYears = computed(() => allowedSeasonYears(props.team?.season_year))
const ageOptions = computed(() => withCurrentValue(getSportAgeGroups(form.sport), form.ageGroup))
const levelOptions = computed(() => withCurrentValue(getSportLevels(form.sport), form.skillLevel))
const genderOptions = computed(() => genderChoicesForSport(form.sport))
const ratingHelp = computed(() => (
  props.team && props.team.listing_status !== 'unofficial' && props.team.rating == null
    ? `Add a rating from ${TEAM_RATING_RANGE} to save this team.`
    : `Rate your team from ${TEAM_RATING_RANGE}.`
))
const showPublicMessage = computed(() => Boolean(props.team) && !props.deferSave)
const showPrivateMessage = computed(() => showPublicMessage.value && membership.canCurateTeamMessages)

const onSportChanged = () => {
  if (!getSportAgeGroups(form.sport).includes(form.ageGroup)) form.ageGroup = ''
  if (!getSportLevels(form.sport).includes(form.skillLevel)) form.skillLevel = ''
  const fixedGender = sportGender(form.sport)
  if (fixedGender) form.gender = fixedGender
  else if (!genderChoicesForSport(form.sport).includes(form.gender)) form.gender = ''
}

const onLogo = (event) => {
  form.logo = event.target.files?.[0] || null
}

const onPlacesUnavailable = () => {
  placesReady.value = false
  if (form.city && !cityPlaceId.value) cityPlaceId.value = 'typed'
  if (form.homeVenue && !venuePlaceId.value) venuePlaceId.value = 'typed'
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
  if (place.zip) form.zip = place.zip
}

const onVenuePlace = (place) => {
  venuePlaceId.value = place?.placeId || (placesReady.value ? null : 'typed')
  if (!place?.placeId) {
    if (!placesReady.value) form.venueAddress = form.homeVenue
    return
  }
  form.homeVenue = place.name || place.label || form.homeVenue
  form.venueAddress = place.address || place.label || form.homeVenue
  if (place.city && !form.city) {
    form.city = place.city
    cityPlaceId.value = cityPlaceId.value || place.placeId
  }
  const state = stateFromPlace(place)
  if (state && !form.state) form.state = state
  if (place.zip && !form.zip) form.zip = place.zip
}

const validate = () => {
  clearErrors()
  const nameError = requiredText(form.name, 'Team name')
  if (nameError) setError('name', nameError)
  const sportError = requiredText(form.sport, 'Sport')
  if (sportError) setError('sport', sportError)
  const ageError = requiredText(form.ageGroup, 'Age group')
  if (ageError) setError('ageGroup', ageError)
  if (!sportSetsGender(form.sport) && !form.gender) setError('gender', 'Gender is required.')
  const levelError = requiredText(form.skillLevel, 'Level')
  if (levelError) setError('skillLevel', levelError)
  if (form.rating === '' || form.rating == null) setError('rating', TEAM_RATING_REQUIRED)
  else if (!isValidTeamRating(form.rating)) setError('rating', TEAM_RATING_ERROR)
  const phoneError = requiredText(form.phone, 'Phone')
  if (phoneError) setError('phone', phoneError)
  const cityError = requiredText(form.city, 'City')
  if (cityError) setError('city', cityError)
  else if (!cityPlaceId.value && placesReady.value) setError('city', 'Choose a city from the place list.')
  const stateError = requiredText(form.state, 'State or province')
  if (stateError) setError('state', stateError)
  const zipError = requiredText(form.zip, 'ZIP')
  if (zipError) setError('zip', zipError)
  const venueError = requiredText(form.homeVenue, 'Home venue')
  if (venueError) setError('homeVenue', venueError)
  else if (!venuePlaceId.value && placesReady.value) setError('homeVenue', 'Choose a home venue from the place list.')
  const seasonError = requiredText(form.season, 'Season')
  if (seasonError) setError('season', seasonError)
  if (!allowedSeasonYears(props.team?.season_year).includes(Number(form.seasonYear))) {
    setError('seasonYear', 'Season year must be the current year or next year.')
  }
  return finish()
}

const save = async () => {
  if (!validate()) return
  saving.value = true
  const sport = teamStore.getSportByName(form.sport)
  const venueUnchanged = props.team && form.homeVenue === (props.team.home_venue || '')
  const payload = {
    ...form,
    venueAddress: form.venueAddress || (venueUnchanged ? (props.team.venue_address || '') : form.homeVenue),
    gender: sportGender(form.sport) || form.gender,
    sport_id: sport?.id
  }
  if (props.deferSave) {
    saving.value = false
    emit('saved', payload)
    return
  }
  const result = props.team
    ? await teamStore.updateTeam(props.team.id, payload)
    : await teamStore.createTeam(payload)
  if (!result.error && showPublicMessage.value) {
    const { error } = await supabase.rpc('save_team_page_messages', {
      team_uuid: props.team.id,
      public_text: form.publicMessage,
      private_text: form.privateMessage
    })
    if (error) {
      saving.value = false
      notificationStore.error('Could Not Save Team Message', error.message)
      summary.value = error.message
      return
    }
  }
  saving.value = false
  if (result.error) {
    summary.value = result.error.message || 'Could not save this team.'
    return
  }
  emit('saved', result.data)
}

onMounted(async () => {
  if (!teamStore.sports.length) await teamStore.loadSports()
  if (!props.team) return
  form.name = props.team.name || ''
  form.sport = props.team.sport?.name || ''
  form.ageGroup = props.team.age_group || ''
  form.gender = sportGender(form.sport) || props.team.gender || ''
  form.skillLevel = props.team.skill_level || ''
  form.phone = props.team.phone || ''
  form.city = props.team.city || ''
  form.state = props.team.state || ''
  form.zip = props.team.zip || ''
  form.homeVenue = props.team.home_venue || ''
  form.venueAddress = props.team.venue_address || ''
  form.description = props.team.description || ''
  form.season = props.team.season || ''
  form.seasonYear = props.team.season_year || allowedSeasonYears()[0]
  form.rating = props.team.rating ?? ''
  form.requiresGuardian = props.team.requires_guardian !== false
  cityPlaceId.value = form.city ? 'existing' : null
  venuePlaceId.value = form.homeVenue ? 'existing' : null
  if (!showPublicMessage.value) return
  const { data, error } = await supabase.rpc('get_team_page_messages', { team_uuid: props.team.id })
  if (error) {
    console.error('Error loading team messages:', error)
    return
  }
  const row = Array.isArray(data) ? data[0] : data
  form.publicMessage = row?.public_message || ''
  form.privateMessage = row?.private_message || ''
})
</script>
