<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-2xl w-full max-h-[85vh] overflow-y-auto shadow-2xl">
      <div class="p-6">
        <Breadcrumbs class="mb-3" :parents="crumbs" :current="heading" testid="modal-breadcrumbs" />
        <div class="flex items-center justify-between mb-6">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ heading }}</h3>
          <button type="button" class="text-gray-400" @click="$emit('close')">Close</button>
        </div>
        <form class="space-y-4" @submit.prevent="save">
          <div>
            <label class="block text-sm font-medium mb-2">Team logo</label>
            <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" @change="onLogo" />
          </div>
          <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label class="block text-sm font-medium mb-1" for="team-name">Team name</label>
              <input id="team-name" v-model="form.name" class="input-field" required maxlength="100" />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-sport">Sport</label>
              <select id="team-sport" v-model="form.sport" class="input-field" required @change="onSportChanged">
                <option value="">Choose a sport</option>
                <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.name">{{ sport.name }}</option>
              </select>
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-age">Age group</label>
              <select id="team-age" v-model="form.ageGroup" class="input-field" required :disabled="!form.sport">
                <option value="">Choose an age group</option>
                <option v-for="age in ageOptions" :key="age" :value="age">{{ age }}</option>
              </select>
            </div>
            <div v-if="sportSetsGender(form.sport)">
              <p class="block text-sm font-medium mb-1">Gender</p>
              <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-gender-fixed">{{ genderLabel(sportGender(form.sport)) }}</p>
            </div>
            <div v-else>
              <label class="block text-sm font-medium mb-1" for="team-gender">Gender</label>
              <select id="team-gender" v-model="form.gender" class="input-field" required :disabled="!form.sport" data-testid="team-gender">
                <option value="">Choose boys, girls, or co-ed</option>
                <option v-for="gender in genderOptions" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
              </select>
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-level">Level</label>
              <select id="team-level" v-model="form.skillLevel" class="input-field" required :disabled="!form.sport">
                <option value="">Choose a level</option>
                <option v-for="level in levelOptions" :key="level" :value="level">{{ level }}</option>
              </select>
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-rating">Rating</label>
              <input
                id="team-rating"
                v-model="form.rating"
                class="input-field"
                type="number"
                required
                inputmode="decimal"
                :min="TEAM_RATING_MIN"
                :max="TEAM_RATING_MAX"
                :step="TEAM_RATING_STEP"
                :placeholder="TEAM_RATING_RANGE"
                aria-describedby="team-rating-help"
                :aria-invalid="!ratingValid"
                data-testid="team-rating"
              />
              <p v-if="ratingValid" id="team-rating-help" class="mt-1 text-xs text-gray-500 dark:text-gray-400">{{ ratingHelp }}</p>
              <p v-else id="team-rating-help" class="mt-1 text-xs text-red-600 dark:text-red-400" role="alert" data-testid="team-rating-error">{{ TEAM_RATING_ERROR }}</p>
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-phone">Phone</label>
              <input id="team-phone" v-model="form.phone" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-city">City</label>
              <input id="team-city" v-model="form.city" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-state">State or province</label>
              <input id="team-state" v-model="form.state" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-zip">ZIP</label>
              <input id="team-zip" v-model="form.zip" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-venue">Home venue</label>
              <input id="team-venue" v-model="form.homeVenue" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-season">Season</label>
              <input id="team-season" v-model="form.season" class="input-field" required />
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="team-season-year">Season year</label>
              <select id="team-season-year" v-model="form.seasonYear" class="input-field" required>
                <option v-for="year in seasonYears" :key="year" :value="year">{{ year }}</option>
              </select>
            </div>
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="team-venue-address">Home venue address</label>
            <textarea id="team-venue-address" v-model="form.venueAddress" class="input-field" rows="2"></textarea>
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="team-description">Team description</label>
            <textarea id="team-description" v-model="form.description" class="input-field" rows="3"></textarea>
          </div>
          <div v-if="canSetDues">
            <label class="block text-sm font-medium mb-1" for="team-amount-due">Amount due per roster player</label>
            <input
              id="team-amount-due"
              v-model="form.amountDue"
              class="input-field"
              type="number"
              min="0"
              step="0.01"
              inputmode="decimal"
              data-testid="team-amount-due"
            />
            <p class="mt-1 text-xs text-gray-500 dark:text-gray-400">
              Private to this team. Roster players and guardians see it on the team payments page. Leave blank if nothing is due.
            </p>
          </div>
          <div v-if="showPublicMessage">
            <label class="block text-sm font-medium mb-1" for="team-public-message">Public message</label>
            <textarea id="team-public-message" v-model="form.publicMessage" class="input-field" rows="3" maxlength="2000" data-testid="team-editor-public-message"></textarea>
          </div>
          <fieldset class="space-y-2">
            <legend class="text-sm font-medium text-gray-700 dark:text-gray-300">Does this team require a guardian?</legend>
            <label class="flex items-center gap-2 text-sm"><input v-model="form.requiresGuardian" type="radio" :value="true" /> Yes, a guardian is required</label>
            <label class="flex items-center gap-2 text-sm"><input v-model="form.requiresGuardian" type="radio" :value="false" /> No, players can join without a guardian</label>
          </fieldset>
          <div class="flex gap-3">
            <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
            <button type="submit" class="btn btn-primary flex-1" :disabled="saving">{{ saving ? 'Saving...' : 'Save team' }}</button>
          </div>
        </form>
      </div>
    </div>
  </div>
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
  TEAM_RATING_STEP,
  isValidTeamRating
} from '../data/teamRating.js'
import { allowedSeasonYears } from '../data/seasonOptions.js'
import { genderChoicesForSport, genderLabel, sportGender, sportSetsGender } from '../data/teamGender.js'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from '../stores/notifications.js'
import { isTeamDirector, loadTeamDues, saveTeamDues } from '../services/assignmentPayments.js'
import Breadcrumbs from './Breadcrumbs.vue'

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
const notificationStore = useNotificationStore()
const saving = ref(false)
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
  amountDue: '',
  logo: null,
  deleteLogo: false
})
const canSetDues = ref(!props.team && !props.deferSave)

const seasonYears = computed(() => allowedSeasonYears(props.team?.season_year))
const ageOptions = computed(() => withCurrentValue(getSportAgeGroups(form.sport), form.ageGroup))
const levelOptions = computed(() => withCurrentValue(getSportLevels(form.sport), form.skillLevel))
const genderOptions = computed(() => genderChoicesForSport(form.sport))
const ratingValid = computed(() => isValidTeamRating(form.rating))
const ratingHelp = computed(() => (
  props.team && props.team.listing_status !== 'unofficial' && props.team.rating == null
    ? `Add a rating from ${TEAM_RATING_RANGE} to save this team.`
    : `Rate your team from ${TEAM_RATING_RANGE}.`
))
const showPublicMessage = computed(() => Boolean(props.team) && !props.deferSave)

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

const save = async () => {
  saving.value = true
  const sport = teamStore.getSportByName(form.sport)
  const payload = {
    ...form,
    gender: sportGender(form.sport) || form.gender,
    sport_id: sport?.id
  }
  delete payload.amountDue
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
      private_text: ''
    })
    if (error) {
      saving.value = false
      notificationStore.error('Could Not Save Public Message', error.message)
      return
    }
  }
  if (!result.error && canSetDues.value && result.data?.id) {
    try {
      await saveTeamDues(result.data.id, form.amountDue)
    } catch (error) {
      saving.value = false
      notificationStore.error('Could Not Save Amount Due', error.message)
      return
    }
  }
  saving.value = false
  if (!result.error) emit('saved', result.data)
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
  canSetDues.value = !props.deferSave && await isTeamDirector(props.team.id)
  if (canSetDues.value) {
    try {
      const amount = await loadTeamDues(props.team.id)
      form.amountDue = amount == null ? '' : String(amount)
    } catch (error) {
      console.error('Error loading team amount due:', error)
    }
  }
  if (!showPublicMessage.value) return
  const { data, error } = await supabase.rpc('get_team_page_messages', { team_uuid: props.team.id })
  if (error) {
    console.error('Error loading team messages:', error)
    return
  }
  const row = Array.isArray(data) ? data[0] : data
  form.publicMessage = row?.public_message || ''
})
</script>
