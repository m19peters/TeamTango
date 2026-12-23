<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-center justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Assignments</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Choose a team or tournament to open it.</p>
        </div>
        <button type="button" class="btn btn-secondary text-sm" @click="showHidden = !showHidden">
          {{ showHidden ? 'Hide hidden' : 'Show hidden' }}
        </button>
      </div>

      <div class="flex flex-wrap gap-2">
        <button type="button" class="btn btn-primary text-sm" @click="openCreateTeam = true">Create team</button>
        <button type="button" class="btn btn-secondary text-sm" @click="openCreateTournament = true">Create tournament</button>
        <button type="button" class="btn btn-secondary text-sm" @click="showJoin = !showJoin">Join with team ID</button>
      </div>

      <form v-if="showJoin" class="card space-y-3" @submit.prevent="submitJoin">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Join a team</h2>
        <input v-model="joinForm.code" class="input-field" maxlength="12" placeholder="Team ID" required />
        <select v-model="joinForm.role" class="input-field">
          <option value="guardian">Guardian</option>
          <option value="player">Player</option>
        </select>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <input v-model="joinForm.firstName" class="input-field" maxlength="100" placeholder="Player first name" />
          <input v-model="joinForm.lastName" class="input-field" maxlength="100" placeholder="Player last name" />
        </div>
        <p class="text-sm text-gray-600 dark:text-gray-300">Staff approve the request before the team opens.</p>
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary" @click="showJoin = false">Cancel</button>
          <button type="submit" class="btn btn-primary" :disabled="joining">{{ joining ? 'Sending...' : 'Request to join' }}</button>
        </div>
      </form>

      <p v-if="assignmentStore.loading" class="text-gray-600 dark:text-gray-300">Loading assignments...</p>

      <button
        v-for="item in visibleAssignments"
        :key="item.key"
        type="button"
        class="w-full text-left bg-white dark:bg-slate-800 rounded-2xl border border-gray-200 dark:border-slate-700 px-4 py-4 flex items-center gap-4"
        @click="openAssignment(item)"
      >
        <div class="w-14 h-14 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
          <img v-if="item.logo" :src="item.logo" :alt="`${item.name} logo`" class="w-full h-full object-cover" />
          <span v-else>{{ item.name.charAt(0).toUpperCase() }}</span>
        </div>
        <div class="min-w-0 flex-1">
          <p class="text-lg font-semibold text-gray-900 dark:text-gray-100 truncate">{{ item.name }}</p>
          <p class="text-sm text-gray-500 dark:text-gray-400 truncate">{{ item.subtitle }}</p>
        </div>
        <span class="text-gray-400">›</span>
      </button>

      <div v-if="!assignmentStore.loading && visibleAssignments.length === 0" class="text-center py-10">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No assignments yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Create a team, create a tournament, or join with a team ID.</p>
      </div>
    </div>

    <TeamEditorModal v-if="openCreateTeam" @close="openCreateTeam = false" @saved="onCreated" />
    <TournamentEditorModal v-if="openCreateTournament" @close="openCreateTournament = false" @saved="onCreated" />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useAssignmentStore } from '../stores/assignments.js'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useRosterStore } from '../stores/roster.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import { seasonLabel } from '../data/seasonOptions.js'

const router = useRouter()
const assignmentStore = useAssignmentStore()
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const rosterStore = useRosterStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const showHidden = ref(false)
const showJoin = ref(false)
const joining = ref(false)
const openCreateTeam = ref(false)
const openCreateTournament = ref(false)
const rosterRows = ref([])
const rosterCounts = ref({})
const joinForm = reactive({
  code: '',
  role: 'guardian',
  firstName: '',
  lastName: ''
})

const playersOnTeam = (teamId) => {
  const playerIds = new Set(rosterRows.value.filter(row => row.team_id === teamId).map(row => row.player_id))
  return rosterStore.myPlayers.filter(player => playerIds.has(player.id)).map(player => rosterStore.playerName(player))
}

const assignments = computed(() => {
  const items = []
  const seenTeams = new Set()

  for (const team of teamStore.userTeams) {
    seenTeams.add(team.id)
    items.push({
      key: `team:${team.id}`,
      kind: 'team',
      id: team.id,
      name: team.name,
      logo: team.logo_url,
      subtitle: [assignmentStore.roleForTeam(team.id) || 'staff', team.sport?.name, team.age_group, team.skill_level, seasonLabel(team), rosterCounts.value[team.id] != null ? `${rosterCounts.value[team.id]} ${rosterCounts.value[team.id] === 1 ? 'player' : 'players'}` : ''].filter(Boolean).join(' · ')
    })
  }

  for (const team of rosterStore.rosterTeams) {
    if (seenTeams.has(team.id)) continue
    const players = playersOnTeam(team.id)
    items.push({
      key: `team:${team.id}`,
      kind: 'team',
      id: team.id,
      name: team.name,
      logo: team.logo_url,
      subtitle: [players.length ? players.join(', ') : (assignmentStore.roleForTeam(team.id) || 'roster'), team.sport?.name, team.age_group, seasonLabel(team)].filter(Boolean).join(' · ')
    })
  }

  for (const tournament of tournamentStore.tournaments) {
    items.push({
      key: `tournament:${tournament.id}`,
      kind: 'tournament',
      id: tournament.id,
      name: tournament.name,
      logo: null,
      subtitle: `${assignmentStore.roleForTournament(tournament.id) || 'staff'} · tournament`
    })
  }

  return items
})

const visibleAssignments = computed(() => {
  return assignments.value.filter(item => showHidden.value || !assignmentStore.isHidden(item.kind, item.id))
})

const openAssignment = (item) => {
  if (item.kind === 'tournament') {
    viewingAsTeamStore.setViewingAsTournament(item.id)
  } else {
    viewingAsTeamStore.setViewingAsTeam(item.id)
  }
  router.push('/home')
}

const submitJoin = async () => {
  joining.value = true
  await assignmentStore.requestJoin({
    code: joinForm.code,
    role: joinForm.role,
    firstName: joinForm.firstName,
    lastName: joinForm.lastName
  })
  joining.value = false
}

const onCreated = async () => {
  openCreateTeam.value = false
  openCreateTournament.value = false
  await assignmentStore.loadAll()
}

onMounted(async () => {
  await assignmentStore.loadAll()
  const { supabase } = await import('../config/supabase.js')
  const staffTeamIds = teamStore.userTeams.map(team => team.id)
  if (staffTeamIds.length) {
    const { data: staffRoster } = await supabase.from('team_roster').select('team_id').in('team_id', staffTeamIds)
    const counts = {}
    for (const row of staffRoster || []) counts[row.team_id] = (counts[row.team_id] || 0) + 1
    for (const teamId of staffTeamIds) counts[teamId] = counts[teamId] || 0
    rosterCounts.value = counts
  }
  const playerIds = rosterStore.myPlayers.map(player => player.id)
  if (!playerIds.length) return
  const { data } = await supabase.from('team_roster').select('team_id, player_id').in('player_id', playerIds)
  rosterRows.value = data || []
})
</script>
