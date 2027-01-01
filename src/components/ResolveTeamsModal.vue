<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="$emit('close')">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-2xl w-full max-h-[85vh] overflow-y-auto shadow-2xl">
      <div class="p-6 space-y-4">
        <Breadcrumbs
          :parents="current ? [teamsCrumb, listCrumb] : [teamsCrumb]"
          :current="current ? current.name : 'Resolve teams'"
          testid="modal-breadcrumbs"
        />
        <div class="flex items-center justify-between">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Resolve teams</h3>
          <button type="button" class="text-gray-400" @click="$emit('close')">Close</button>
        </div>
        <p class="text-sm text-gray-600 dark:text-gray-300">Resolve one unofficial team at a time. Create team stays off until every unofficial assignment is resolved.</p>

        <div v-if="!current" class="space-y-2">
          <p v-if="!unofficialTeams.length" class="text-sm text-gray-700 dark:text-gray-200">No unofficial teams remain.</p>
          <button
            v-for="team in unofficialTeams"
            :key="team.id"
            type="button"
            class="w-full text-left rounded-lg border border-gray-200 dark:border-slate-600 px-3 py-3"
            :data-testid="`resolve-pick-${team.id}`"
            @click="startResolve(team)"
          >
            <span class="block font-medium text-gray-900 dark:text-gray-100">{{ team.name }}</span>
            <span class="block text-xs text-gray-500">{{ [team.sport?.name, team.age_group, genderLabel(team.gender), seasonLabel(team), 'Unofficial'].filter(Boolean).join(' · ') }}</span>
          </button>
        </div>

        <div v-else class="space-y-4">
          <div>
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ current.name }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ [current.sport?.name, current.season, current.season_year].filter(Boolean).join(' · ') }}</p>
          </div>
          <div>
            <p class="text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Games pointing at this team</p>
            <p v-if="!games.length" class="text-sm text-gray-500">No mapped games yet.</p>
            <p v-for="game in games" :key="game.id" class="text-sm text-gray-700 dark:text-gray-200">
              {{ formatCalendarDate(game.game_date) }} {{ formatClockTime(game.game_time) }} · {{ game.scheduling_team_name }}
            </p>
          </div>
          <fieldset class="space-y-3">
            <legend class="block text-sm font-medium mb-2">How should this team be resolved?</legend>
            <label class="flex items-start gap-2 text-sm text-gray-800 dark:text-gray-100">
              <input v-model="resolveMode" type="radio" value="promote" class="mt-1" data-testid="resolve-mode-promote" @change="choosePromote" />
              <span>Promote this unofficial team to official</span>
            </label>
            <label class="flex items-start gap-2 text-sm text-gray-800 dark:text-gray-100">
              <input
                v-model="resolveMode"
                type="radio"
                value="match"
                class="mt-1"
                data-testid="resolve-mode-match"
                :disabled="!officialChoices.length"
                @change="chooseMatch"
              />
              <span>Match to an official team I already manage</span>
            </label>
            <p v-if="!officialChoices.length" class="text-xs text-gray-500">No official team in this sport and season is available to match.</p>
          </fieldset>
          <div v-if="resolveMode === 'match'">
            <label class="block text-sm font-medium mb-2" for="resolve-target">Existing official team</label>
            <select id="resolve-target" v-model="targetId" class="input-field" data-testid="resolve-target">
              <option disabled value="">Choose an official team</option>
              <option v-for="team in officialChoices" :key="team.id" :value="team.id">{{ team.name }} · {{ team.age_group }} · {{ genderLabel(team.gender) }} · {{ seasonLabel(team) }}</option>
            </select>
            <p class="mt-2 text-xs text-gray-500">Games move onto the chosen team, and this unofficial team is retired.</p>
          </div>
          <div class="flex gap-2">
            <button type="button" class="btn btn-secondary flex-1" @click="current = null">Back</button>
            <button
              type="button"
              class="btn btn-primary flex-1"
              data-testid="resolve-edit-team"
              :disabled="resolveMode === 'match' && !targetId"
              @click="editing = true"
            >
              Edit team options
            </button>
          </div>
        </div>
      </div>
    </div>
    <TeamEditorModal
      v-if="editing && survivingTeam"
      :team="survivingTeam"
      :defer-save="true"
      title="Resolve team"
      :ancestors="[teamsCrumb, listCrumb]"
      :back-label="current.name"
      @close="editing = false"
      @saved="finishResolve"
    />
  </div>
</template>

<script setup>
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useTeamStore } from '../stores/teams.js'
import { useNotificationStore } from '../stores/notifications.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { genderLabel, resolvedTeamGender } from '../data/teamGender.js'
import { normalizeTeamRating } from '../data/teamRating.js'
import TeamEditorModal from './TeamEditorModal.vue'
import Breadcrumbs from './Breadcrumbs.vue'
import { formatClockTime } from '../utils/clockTime.js'
import { formatCalendarDate } from '../utils/calendarDate.js'

const props = defineProps({
  unofficialTeams: { type: Array, default: () => [] },
  officialTeams: { type: Array, default: () => [] }
})
const emit = defineEmits(['close', 'resolved'])

const teamStore = useTeamStore()
const notificationStore = useNotificationStore()
const current = ref(null)
const games = ref([])
const targetId = ref('')
const resolveMode = ref('promote')
const editing = ref(false)
const saving = ref(false)
const teamsCrumb = { label: 'Teams', onClick: () => emit('close') }
const listCrumb = { label: 'Resolve teams', onClick: () => { current.value = null } }

const officialChoices = computed(() => {
  if (!current.value) return []
  return props.officialTeams.filter(team => (
    team.listing_status !== 'unofficial'
    && team.sport_id === current.value.sport_id
    && team.season === current.value.season
    && String(team.season_year) === String(current.value.season_year)
  ))
})

const survivingTeam = computed(() => {
  if (!current.value) return null
  if (resolveMode.value !== 'match' || targetId.value === current.value.id) return current.value
  return props.officialTeams.find(team => team.id === targetId.value) || current.value
})

const choosePromote = () => {
  if (!current.value) return
  targetId.value = current.value.id
}

const chooseMatch = () => {
  if (!officialChoices.value.length) {
    resolveMode.value = 'promote'
    choosePromote()
    return
  }
  if (!officialChoices.value.some(team => team.id === targetId.value)) {
    targetId.value = ''
  }
}

const startResolve = async (team) => {
  current.value = team
  resolveMode.value = 'promote'
  targetId.value = team.id
  const { data, error } = await supabase.rpc('list_unofficial_team_games', { p_team_id: team.id })
  if (error) {
    notificationStore.error('Could Not Load Games', error.message)
    games.value = []
    return
  }
  games.value = data || []
}

const finishResolve = async (payload) => {
  if (!current.value || saving.value) return
  if (resolveMode.value === 'match' && !targetId.value) {
    notificationStore.error('Could Not Resolve Team', 'Choose an official team to match.')
    return
  }
  let rating
  try {
    rating = normalizeTeamRating(payload.rating)
  } catch (error) {
    notificationStore.error('Could Not Resolve Team', error.message)
    return
  }
  saving.value = true
  const sportName = payload.sport
  const sport = teamStore.getSportByName(sportName)
  const { error } = await supabase.rpc('resolve_unofficial_team', {
    p_stub_id: current.value.id,
    p_target_id: resolveMode.value === 'match' ? targetId.value : current.value.id,
    p_name: payload.name,
    p_sport_id: sport?.id || payload.sport_id,
    p_age_group: payload.ageGroup,
    p_skill_level: payload.skillLevel,
    p_phone: payload.phone,
    p_city: payload.city,
    p_state: payload.state,
    p_zip: payload.zip,
    p_home_venue: payload.homeVenue,
    p_venue_address: payload.venueAddress || null,
    p_description: payload.description || null,
    p_season: payload.season,
    p_season_year: Number(payload.seasonYear),
    p_sport_details: null,
    p_rating: rating,
    p_requires_guardian: payload.requiresGuardian !== false,
    p_gender: resolvedTeamGender(sportName, payload.gender) || null
  })
  saving.value = false
  if (error) {
    notificationStore.error('Could Not Resolve Team', error.message)
    return
  }
  notificationStore.success('Team Resolved', 'The unofficial team is resolved.')
  editing.value = false
  current.value = null
  emit('resolved')
}
</script>
