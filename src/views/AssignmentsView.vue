<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-center justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Teams</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Choose a team, tournament, or training to open it.</p>
        </div>
        <button type="button" class="btn btn-secondary text-sm whitespace-nowrap shrink-0" @click="showHidden = !showHidden">
          {{ showHidden ? 'Hide hidden' : 'Show hidden' }}
        </button>
      </div>

      <div v-if="unofficialTeams.length" class="card space-y-3 border-amber-300 bg-amber-50 dark:bg-amber-950/30" data-testid="unofficial-warning">
        <p class="text-sm text-amber-900 dark:text-amber-100">
          You have {{ unofficialTeams.length === 1 ? 'an unofficial team' : 'unofficial teams' }} to resolve before creating another team.
        </p>
        <button type="button" class="btn btn-primary text-sm" data-testid="resolve-teams" @click="openResolve = true">Resolve teams</button>
      </div>

      <div class="flex flex-wrap items-start gap-2">
        <div class="relative add-menu-root">
          <button
            type="button"
            class="btn btn-primary text-sm"
            data-testid="teams-add"
            :aria-expanded="showAddMenu"
            aria-haspopup="menu"
            @click="showAddMenu = !showAddMenu"
          >
            Add
          </button>
          <div
            v-if="showAddMenu"
            class="absolute left-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg z-20 py-1"
            role="menu"
          >
            <button
              type="button"
              class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700 disabled:opacity-50 disabled:cursor-not-allowed"
              role="menuitem"
              data-testid="create-team"
              :disabled="unofficialTeams.length > 0"
              @click="chooseAdd('team')"
            >
              New team
            </button>
            <button
              type="button"
              class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
              role="menuitem"
              data-testid="create-tournament"
              @click="chooseAdd('tournament')"
            >
              New tournament
            </button>
            <button
              type="button"
              class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
              role="menuitem"
              data-testid="create-training"
              @click="chooseAdd('training')"
            >
              New training
            </button>
            <button
              type="button"
              class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
              role="menuitem"
              data-testid="add-by-id"
              @click="chooseAdd('join')"
            >
              Add by id
            </button>
          </div>
        </div>
      </div>

      <form v-if="showJoin" class="card space-y-3" @submit.prevent="submitJoin">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Join a team</h2>
        <div>
          <label class="block text-sm font-medium mb-1" for="join-team-id">Team ID</label>
          <input id="join-team-id" v-model="joinForm.code" class="input-field" maxlength="12" required />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="join-role">Role</label>
          <select id="join-role" v-model="joinForm.role" class="input-field">
            <option value="guardian">Guardian</option>
            <option value="player">Player</option>
          </select>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label class="block text-sm font-medium mb-1" for="join-first-name">Player first name</label>
            <input id="join-first-name" v-model="joinForm.firstName" class="input-field" maxlength="100" />
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="join-last-name">Player last name</label>
            <input id="join-last-name" v-model="joinForm.lastName" class="input-field" maxlength="100" />
          </div>
        </div>
        <p class="text-sm text-gray-600 dark:text-gray-300">Staff approve the request before the team opens.</p>
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary" @click="showJoin = false">Cancel</button>
          <button type="submit" class="btn btn-primary" :disabled="joining">{{ joining ? 'Sending...' : 'Request to join' }}</button>
        </div>
      </form>

      <p v-if="assignmentStore.loading" class="text-gray-600 dark:text-gray-300">Loading teams...</p>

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
          <p v-for="line in item.lines" :key="line" class="text-sm text-gray-500 dark:text-gray-400 truncate">{{ line }}</p>
          <p v-if="item.unofficial" class="text-xs font-medium text-amber-700 dark:text-amber-300">Unofficial</p>
        </div>
        <span v-if="feedStore.assignmentUnread(item.kind, item.id)" class="min-w-[18px] h-5 px-1 rounded-full bg-red-500 text-white text-[10px] leading-5 text-center">{{ feedStore.assignmentUnread(item.kind, item.id) }}</span>
        <span class="text-gray-400">›</span>
      </button>

      <div v-if="!assignmentStore.loading && visibleAssignments.length === 0" class="text-center py-10">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No teams yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Use Add to create a team, tournament, or training, or to join with a team ID.</p>
      </div>
    </div>

    <TeamEditorModal v-if="openCreateTeam" @close="openCreateTeam = false" @saved="onCreated" />
    <TournamentEditorModal
      v-if="openCreateTournament"
      :event-kind="createEventKind"
      @close="openCreateTournament = false"
      @saved="onCreated"
    />
    <ResolveTeamsModal
      v-if="openResolve"
      :unofficial-teams="unofficialTeams"
      :official-teams="officialTeams"
      @close="openResolve = false"
      @resolved="onResolved"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useAssignmentStore } from '../stores/assignments.js'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useRosterStore } from '../stores/roster.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useFeedStore } from '../stores/feeds.js'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import ResolveTeamsModal from '../components/ResolveTeamsModal.vue'
import { seasonLabel } from '../data/seasonOptions.js'
import { eventKindLabel } from '../utils/eventKind.js'

const router = useRouter()
const assignmentStore = useAssignmentStore()
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const rosterStore = useRosterStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const feedStore = useFeedStore()

const showHidden = ref(false)
const showJoin = ref(false)
const showAddMenu = ref(false)
const joining = ref(false)
const openCreateTeam = ref(false)
const openCreateTournament = ref(false)
const createEventKind = ref('tournament')
const openResolve = ref(false)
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
      unofficial: team.listing_status === 'unofficial',
      lines: [assignmentStore.roleForTeam(team.id) || 'staff', team.sport?.name, team.age_group, team.skill_level, seasonLabel(team), rosterCounts.value[team.id] != null ? `${rosterCounts.value[team.id]} ${rosterCounts.value[team.id] === 1 ? 'player' : 'players'}` : ''].filter(Boolean)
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
      lines: [players.length ? players.join(', ') : (assignmentStore.roleForTeam(team.id) || 'roster'), team.sport?.name, team.age_group, seasonLabel(team)].filter(Boolean)
    })
  }

  for (const tournament of tournamentStore.tournaments) {
    items.push({
      key: `tournament:${tournament.id}`,
      kind: 'tournament',
      id: tournament.id,
      name: tournament.name,
      logo: null,
      lines: [assignmentStore.roleForTournament(tournament.id) || 'staff', eventKindLabel(tournament)]
    })
  }

  return items
})

const visibleAssignments = computed(() => {
  return assignments.value.filter(item => showHidden.value || !assignmentStore.isHidden(item.kind, item.id))
})

const unofficialTeams = computed(() => teamStore.userTeams.filter(team => team.listing_status === 'unofficial'))
const officialTeams = computed(() => teamStore.userTeams.filter(team => (
  team.listing_status !== 'unofficial'
  && assignmentStore.roleForTeam(team.id) === 'manager'
)))

const openAssignment = (item) => {
  if (item.kind === 'tournament') {
    viewingAsTeamStore.setViewingAsTournament(item.id)
  } else {
    viewingAsTeamStore.setViewingAsTeam(item.id)
  }
  router.push('/home')
}

const closeAddMenu = () => {
  showAddMenu.value = false
}

const chooseAdd = (kind) => {
  closeAddMenu()
  if (kind === 'team') {
    if (unofficialTeams.value.length) return
    openCreateTeam.value = true
    return
  }
  if (kind === 'join') {
    showJoin.value = true
    return
  }
  createEventKind.value = kind === 'training' ? 'training' : 'tournament'
  openCreateTournament.value = true
}

const onDocumentClick = (event) => {
  if (!showAddMenu.value) return
  if (event.target.closest?.('.add-menu-root')) return
  closeAddMenu()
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

const onResolved = async () => {
  await assignmentStore.loadAll()
  if (!unofficialTeams.value.length) openResolve.value = false
}

onMounted(async () => {
  document.addEventListener('click', onDocumentClick)
  await assignmentStore.loadAll()
  await feedStore.loadUnread()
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

onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
</script>
