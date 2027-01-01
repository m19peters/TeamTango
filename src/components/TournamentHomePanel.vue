<template>
  <div class="space-y-4" data-testid="tournament-home-panel">
    <div class="card space-y-3">
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Divisions</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">
        Create divisions closer to the tournament, after teams are registered by age group. Each division belongs to one age group and has its own name.
      </p>
      <p v-if="!manage.divisions.length" class="text-sm text-gray-600 dark:text-gray-300">No divisions yet.</p>
      <div v-for="division in manage.divisions" :key="division.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 border-t border-gray-100 dark:border-slate-700 pt-2">
        <p class="text-sm text-gray-900 dark:text-gray-100">{{ divisionLabel(division) }}</p>
        <button v-if="canManage" type="button" class="btn text-xs bg-red-100 text-red-700" @click="divisionToRemove = division">Remove</button>
      </div>
      <form v-if="canManage" class="grid grid-cols-1 sm:grid-cols-3 gap-2 pt-2" novalidate @submit.prevent="addDivision">
        <div>
          <FormLabel html-for="tournament-division-age" required>Age group</FormLabel>
          <select id="tournament-division-age" v-model="newDivision.ageGroup" class="input-field">
            <option value="">Age group</option>
            <option v-for="age in divisionAgeOptions" :key="age" :value="age">{{ age }}</option>
          </select>
        </div>
        <div>
          <FormLabel html-for="tournament-division-name" required>Division name</FormLabel>
          <input id="tournament-division-name" v-model="newDivision.divisionName" class="input-field" maxlength="80" placeholder="Division name" />
        </div>
        <div class="flex items-end">
          <button type="submit" class="btn btn-primary text-sm w-full">Add division</button>
        </div>
        <FormError :message="divisionError" testid="tournament-division-error" class="sm:col-span-3" />
      </form>
    </div>

    <div class="card space-y-3" data-testid="tournament-registrations">
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Registered teams</h2>
      <p v-if="!registeredTeams.length" class="text-sm text-gray-600 dark:text-gray-300">No teams registered yet.</p>
      <div v-for="row in registeredTeams" :key="row.id" class="space-y-2 border-t border-gray-100 dark:border-slate-700 pt-2 first:border-t-0 first:pt-0">
        <div class="flex flex-col sm:flex-row sm:items-start sm:justify-between gap-2">
          <div>
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ row.teams?.name }}</p>
            <p class="text-xs text-gray-500">{{ row.age_group }} · {{ genderLabel(row.teams?.gender) || 'Gender not set' }} · {{ row.teams?.skill_level || 'Level not set' }} · {{ row.tournament_divisions ? divisionLabel(row.tournament_divisions) : 'Not assigned' }}</p>
            <p v-if="registrationGenderMismatch(tournamentGender, row.teams?.gender)" class="text-xs text-amber-700 dark:text-amber-300">Gender does not match this tournament.</p>
          </div>
          <button v-if="canManage && row.status === 'registered'" type="button" class="btn btn-secondary text-xs" @click="teamToWithdraw = row">Withdraw</button>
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
          <div class="flex-1">
            <p class="text-sm">{{ team.name }} · {{ team.age_group }} {{ genderLabel(team.gender) }} {{ team.skill_level }}</p>
            <p v-if="registrationGenderMismatch(tournamentGender, team.gender)" class="text-xs text-amber-700 dark:text-amber-300">Gender does not match this tournament.</p>
          </div>
          <select v-model="registerAge[team.id]" class="input-field sm:w-40">
            <option value="">Age group</option>
            <option v-for="age in ageChoices(team)" :key="age" :value="age">{{ age }}</option>
          </select>
          <button type="button" class="btn btn-primary text-sm" :disabled="!registerAge[team.id]" @click="register(team)">Register</button>
        </div>
      </form>
    </div>

    <ConfirmDialog
      v-if="divisionToRemove"
      title="Remove division?"
      :message="`${divisionLabel(divisionToRemove)} will be removed. Teams in that division stay registered.`"
      :parents="[{ label: 'Teams', onClick: () => { divisionToRemove = null } }]"
      current="Remove division"
      confirm-label="Remove"
      danger
      confirm-testid="confirm-remove-division"
      @cancel="divisionToRemove = null"
      @confirm="confirmRemoveDivision"
    />
    <ConfirmDialog
      v-if="teamToWithdraw"
      title="Withdraw team?"
      :message="`${teamToWithdraw.teams?.name || 'This team'} will leave this tournament.`"
      :parents="[{ label: 'Teams', onClick: () => { teamToWithdraw = null } }]"
      current="Withdraw team"
      confirm-label="Withdraw"
      danger
      confirm-testid="confirm-withdraw-team"
      @cancel="teamToWithdraw = null"
      @confirm="confirmWithdraw"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { divisionLabel, useTournamentManageStore } from '../stores/tournamentManage.js'
import { getSportAgeGroups } from '../data/sportOptions.js'
import { genderLabel, registrationGenderMismatch } from '../data/teamGender.js'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import ConfirmDialog from './ConfirmDialog.vue'

const props = defineProps({
  tournamentId: { type: String, required: true },
  tournamentName: { type: String, default: 'Tournament' },
  sportName: { type: String, default: '' },
  ageGroups: { type: Array, default: () => [] },
  tournamentGender: { type: String, default: '' },
  canManage: { type: Boolean, default: false }
})

const manage = useTournamentManageStore()
const newDivision = reactive({ ageGroup: '', divisionName: '' })
const divisionError = ref('')
const divisionToRemove = ref(null)
const teamToWithdraw = ref(null)
const teamQuery = ref('')
const lookupRows = ref([])
const registerAge = reactive({})

const ageOptions = computed(() => getSportAgeGroups(props.sportName))
const registeredTeams = computed(() => manage.registrations)
const divisionAgeOptions = computed(() => {
  const advertised = (props.ageGroups || []).filter(Boolean)
  const registeredAges = manage.registrations.map(row => row.age_group).filter(Boolean)
  const base = advertised.length ? advertised : ageOptions.value
  return [...new Set([...base, ...registeredAges])]
})

const ageChoices = (row) => {
  const current = row.age_group || row.ageGroup
  const advertised = (props.ageGroups || []).filter(Boolean)
  const base = advertised.length ? advertised : ageOptions.value
  return [...new Set([current, ...base, ...ageOptions.value].filter(Boolean))]
}

const divisionsFor = (row) => manage.divisions.filter(division => division.age_group === row.age_group)

const reload = async () => {
  await Promise.all([
    manage.loadDivisions(props.tournamentId),
    manage.loadRegistrations(props.tournamentId)
  ])
}

const addDivision = async () => {
  divisionError.value = ''
  if (!newDivision.ageGroup) {
    divisionError.value = 'Age group is required.'
    return
  }
  if (!String(newDivision.divisionName || '').trim()) {
    divisionError.value = 'Division name is required.'
    return
  }
  const result = await manage.addDivision(props.tournamentId, newDivision)
  if (result.error) {
    divisionError.value = result.error.message || 'Could not add this division.'
    return
  }
  newDivision.ageGroup = ''
  newDivision.divisionName = ''
}

const confirmRemoveDivision = async () => {
  if (!divisionToRemove.value) return
  await manage.removeDivision(props.tournamentId, divisionToRemove.value.id)
  divisionToRemove.value = null
}

const searchTeams = async () => {
  const result = await manage.lookupTeam(props.tournamentId, teamQuery.value)
  lookupRows.value = result.data
  for (const team of result.data) {
    if (!registerAge[team.id]) registerAge[team.id] = team.age_group || ''
  }
}

const register = async (team) => {
  await manage.registerTeam(props.tournamentId, team.id, registerAge[team.id])
}

const changeAge = async (row, ageGroup) => {
  if (!ageGroup || ageGroup === row.age_group) return
  await manage.setRegistrationAge(props.tournamentId, row.team_id, ageGroup)
}

const changeDivision = async (row, divisionId) => {
  await manage.assignDivision(props.tournamentId, row.team_id, divisionId || null)
}

const confirmWithdraw = async () => {
  if (!teamToWithdraw.value) return
  await manage.withdrawTeam(props.tournamentId, teamToWithdraw.value.team_id)
  teamToWithdraw.value = null
}

onMounted(reload)
watch(() => props.tournamentId, reload)
</script>
