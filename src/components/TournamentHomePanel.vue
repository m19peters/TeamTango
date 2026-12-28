<template>
  <div class="space-y-4" data-testid="tournament-home-panel">
    <div class="card space-y-3">
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Divisions</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">
        Create divisions closer to the tournament, after teams are registered by age group. A team's level is shown so it is not placed in the wrong division.
      </p>
      <p v-if="!manage.divisions.length" class="text-sm text-gray-600 dark:text-gray-300">No divisions yet.</p>
      <div v-for="division in manage.divisions" :key="division.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 border-t border-gray-100 dark:border-slate-700 pt-2">
        <p class="text-sm text-gray-900 dark:text-gray-100">{{ divisionLabel(division) }}</p>
        <div v-if="canManage" class="flex flex-wrap gap-2">
          <button v-if="!division.division_name" type="button" class="btn btn-secondary text-xs" @click="startSplit(division)">Split</button>
          <button type="button" class="btn text-xs bg-red-100 text-red-700" @click="removeDivision(division)">Remove</button>
        </div>
      </div>
      <form v-if="canManage" class="grid grid-cols-1 sm:grid-cols-3 gap-2 pt-2" @submit.prevent="addDivision">
        <select v-model="newDivision.ageGroup" class="input-field" required>
          <option value="">Age group</option>
          <option v-for="age in ageOptions" :key="age" :value="age">{{ age }}</option>
        </select>
        <select v-model="newDivision.skillLevel" class="input-field" required>
          <option value="">Level</option>
          <option v-for="level in levelOptions" :key="level" :value="level">{{ level }}</option>
        </select>
        <button type="submit" class="btn btn-primary text-sm">Add division</button>
      </form>
    </div>

    <div v-if="splitTarget" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6 space-y-3">
        <Breadcrumbs :parents="[{ label: tournamentName, onClick: () => { splitTarget = null } }]" current="Split division" testid="modal-breadcrumbs" />
        <p class="text-sm">Split {{ divisionLabel(splitTarget) }} into named divisions.</p>
        <input v-model="splitNames" class="input-field" placeholder="Blue, Red" />
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary flex-1" @click="splitTarget = null">Cancel</button>
          <button type="button" class="btn btn-primary flex-1" @click="confirmSplit">Split</button>
        </div>
      </div>
    </div>

    <div class="card space-y-3" data-testid="tournament-registrations">
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Registered teams</h2>
      <p v-if="!registeredTeams.length" class="text-sm text-gray-600 dark:text-gray-300">No teams registered yet.</p>
      <div v-for="row in registeredTeams" :key="row.id" class="space-y-2 border-t border-gray-100 dark:border-slate-700 pt-2 first:border-t-0 first:pt-0">
        <div class="flex flex-col sm:flex-row sm:items-start sm:justify-between gap-2">
          <div>
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ row.teams?.name }}</p>
            <p class="text-xs text-gray-500">{{ row.age_group }} · {{ row.teams?.skill_level || 'Level not set' }} · {{ row.tournament_divisions ? divisionLabel(row.tournament_divisions) : 'Not assigned' }}</p>
          </div>
          <button v-if="canManage && row.status === 'registered'" type="button" class="btn btn-secondary text-xs" @click="withdraw(row)">Withdraw</button>
          <p v-else-if="row.status === 'withdrawn'" class="text-xs text-gray-500">Withdrawn</p>
        </div>
        <div v-if="canManage && row.status === 'registered'" class="grid grid-cols-1 sm:grid-cols-2 gap-2">
          <select class="input-field" :value="row.age_group" @change="changeAge(row, $event.target.value)">
            <option v-for="age in ageChoices(row)" :key="age" :value="age">{{ age }}</option>
          </select>
          <select class="input-field" :value="row.division_id || ''" @change="changeDivision(row, $event.target.value)">
            <option value="">Not assigned</option>
            <option v-for="division in divisionsFor(row)" :key="division.id" :value="division.id">{{ divisionLabel(division) }}</option>
          </select>
        </div>
      </div>

      <form v-if="canManage" class="space-y-2 pt-2" @submit.prevent="searchTeams">
        <p class="text-sm font-medium">Add a team</p>
        <div class="flex flex-col sm:flex-row gap-2">
          <input v-model="teamQuery" class="input-field" placeholder="Team name or Team ID" />
          <button type="submit" class="btn btn-secondary text-sm">Search</button>
        </div>
        <div v-for="team in lookupRows" :key="team.id" class="flex flex-col sm:flex-row sm:items-center gap-2">
          <p class="text-sm flex-1">{{ team.name }} · {{ team.age_group }} {{ team.skill_level }}</p>
          <select v-model="registerAge[team.id]" class="input-field sm:w-40">
            <option value="">Age group</option>
            <option v-for="age in ageChoices(team)" :key="age" :value="age">{{ age }}</option>
          </select>
          <button type="button" class="btn btn-primary text-sm" :disabled="!registerAge[team.id]" @click="register(team)">Register</button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { divisionLabel, useTournamentManageStore } from '../stores/tournamentManage.js'
import { useFeedStore } from '../stores/feeds.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  tournamentId: { type: String, required: true },
  tournamentName: { type: String, default: 'Tournament' },
  sportName: { type: String, default: '' },
  canManage: { type: Boolean, default: false }
})

const manage = useTournamentManageStore()
const feedStore = useFeedStore()
const newDivision = reactive({ ageGroup: '', skillLevel: '' })
const splitTarget = ref(null)
const splitNames = ref('Blue, Red')
const teamQuery = ref('')
const lookupRows = ref([])
const registerAge = reactive({})

const ageOptions = computed(() => getSportAgeGroups(props.sportName))
const levelOptions = computed(() => getSportLevels(props.sportName))
const registeredTeams = computed(() => manage.registrations)

const ageChoices = (row) => {
  const current = row.age_group || row.ageGroup
  return [...new Set([current, ...ageOptions.value].filter(Boolean))]
}

const divisionsFor = (row) => manage.divisions.filter(division => division.age_group === row.age_group)

const reload = async () => {
  await Promise.all([
    manage.loadDivisions(props.tournamentId),
    manage.loadRegistrations(props.tournamentId)
  ])
}

const addDivision = async () => {
  const result = await manage.addDivision(props.tournamentId, newDivision)
  if (!result.error) {
    newDivision.ageGroup = ''
    newDivision.skillLevel = ''
  }
}

const startSplit = (division) => {
  splitTarget.value = division
  splitNames.value = 'Blue, Red'
}

const confirmSplit = async () => {
  const names = splitNames.value.split(',').map(part => part.trim()).filter(Boolean)
  const result = await manage.splitDivision(props.tournamentId, splitTarget.value.id, names)
  if (!result.error) splitTarget.value = null
}

const removeDivision = async (division) => {
  await manage.removeDivision(props.tournamentId, division.id)
}

const searchTeams = async () => {
  const result = await manage.lookupTeam(props.tournamentId, teamQuery.value)
  lookupRows.value = result.data
  for (const team of result.data) {
    if (!registerAge[team.id]) registerAge[team.id] = team.age_group || ''
  }
}

const register = async (team) => {
  const result = await manage.registerTeam(props.tournamentId, team.id, registerAge[team.id])
  if (!result.error) await feedStore.loadTournamentFeed(props.tournamentId)
}

const changeAge = async (row, ageGroup) => {
  if (!ageGroup || ageGroup === row.age_group) return
  await manage.setRegistrationAge(props.tournamentId, row.team_id, ageGroup)
}

const changeDivision = async (row, divisionId) => {
  await manage.assignDivision(props.tournamentId, row.team_id, divisionId || null)
}

const withdraw = async (row) => {
  await manage.withdrawTeam(props.tournamentId, row.team_id)
}

onMounted(reload)
watch(() => props.tournamentId, reload)
</script>
