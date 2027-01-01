<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-center justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Teams</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Choose a team to open it.</p>
        </div>
        <button type="button" class="btn btn-secondary text-sm whitespace-nowrap shrink-0" data-testid="teams-show-all" @click="showAll = !showAll">
          {{ showAll ? 'Show current' : 'Show all' }}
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
            @click="toggleAddMenu"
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
              data-testid="add-by-id"
              @click="chooseAdd('join')"
            >
              by ID
            </button>
          </div>
        </div>
      </div>

      <form v-if="showJoin" class="card space-y-3" @submit.prevent="submitJoin">
        <Breadcrumbs
          :parents="[{ label: 'Teams', onClick: () => { showJoin = false } }]"
          current="Join a team"
          testid="join-breadcrumbs"
        />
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

      <p v-if="membership.loading" class="text-gray-600 dark:text-gray-300">Loading teams...</p>

      <MembershipRow
        v-for="item in visibleTeams"
        :key="item.id"
        kind="team"
        :item="item"
        :hidden="membership.isHidden(item.id)"
        :menu-open="openMenuId === item.id"
        @open="openTeam"
        @toggle-menu="toggleRowMenu"
        @toggle-hide="toggleHide"
        @close-menu="closeMenus"
      >
        <template #actions>
          <button
            v-if="item.canManageActive && !item.inactive"
            type="button"
            class="w-full text-left px-3 py-2 text-sm text-orange-700 dark:text-orange-300 hover:bg-gray-50 dark:hover:bg-slate-700"
            role="menuitem"
            data-testid="team-mark-inactive"
            @click="askMarkInactive(item)"
          >
            Mark inactive
          </button>
          <button
            v-if="item.canManageActive && item.inactive"
            type="button"
            class="w-full text-left px-3 py-2 text-sm text-green-700 dark:text-green-300 hover:bg-gray-50 dark:hover:bg-slate-700"
            role="menuitem"
            data-testid="team-reactivate"
            @click="reactivate(item)"
          >
            Reactivate
          </button>
        </template>
      </MembershipRow>

      <div v-if="!membership.loading && visibleTeams.length === 0" class="text-center py-10">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No teams yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Use Add to create a team or to join with a team ID.</p>
      </div>
    </div>

    <TeamEditorModal v-if="openCreateTeam" @close="openCreateTeam = false" @saved="onCreated" />
    <ResolveTeamsModal
      v-if="openResolve"
      :unofficial-teams="unofficialTeams"
      :official-teams="officialTeams"
      @close="openResolve = false"
      @resolved="onResolved"
    />

    <div v-if="itemToMarkInactive" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Teams', onClick: () => { itemToMarkInactive = null } }]"
          current="Mark inactive"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Mark team inactive?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ itemToMarkInactive.name }} will leave Teams and search. You can reactivate it later from Teams with Show all.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="itemToMarkInactive = null">Cancel</button>
          <button type="button" class="btn flex-1 bg-orange-600 text-white" :disabled="savingInactive" data-testid="confirm-mark-inactive" @click="confirmMarkInactive">
            {{ savingInactive ? 'Saving...' : 'Mark inactive' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTeamStore } from '../stores/teams.js'
import { useRosterStore } from '../stores/roster.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useFeedStore } from '../stores/feeds.js'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import ResolveTeamsModal from '../components/ResolveTeamsModal.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import MembershipRow from '../components/MembershipRow.vue'
import { seasonLabel } from '../data/seasonOptions.js'
import { genderLabel } from '../data/teamGender.js'

const router = useRouter()
const membership = useTeamMembershipStore()
const teamStore = useTeamStore()
const rosterStore = useRosterStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const feedStore = useFeedStore()

const showAll = ref(false)
const showJoin = ref(false)
const showAddMenu = ref(false)
const openMenuId = ref(null)
const joining = ref(false)
const openCreateTeam = ref(false)
const openResolve = ref(false)
const rosterRows = ref([])
const rosterCounts = ref({})
const inactiveTeams = ref([])
const itemToMarkInactive = ref(null)
const savingInactive = ref(false)
const joinForm = reactive({
  code: '',
  role: 'guardian',
  firstName: '',
  lastName: ''
})

const staffRole = (teamId) => {
  const role = membership.roleFor(teamId)
  return role === 'director' || role === 'manager' || role === 'coach'
}

const playersOnTeam = (teamId) => {
  const playerIds = new Set(rosterRows.value.filter(row => row.team_id === teamId).map(row => row.player_id))
  return rosterStore.myPlayers.filter(player => playerIds.has(player.id)).map(player => rosterStore.playerName(player))
}

const teams = computed(() => {
  const items = []
  const seenTeams = new Set()

  for (const team of teamStore.userTeams) {
    seenTeams.add(team.id)
    items.push({
      id: team.id,
      name: team.name,
      logo: team.logo_url,
      unofficial: team.listing_status === 'unofficial',
      code: team.join_code || team.id,
      inactive: false,
      canManageActive: staffRole(team.id),
      lines: [membership.roleFor(team.id) || 'staff', team.sport?.name, team.age_group, genderLabel(team.gender), team.skill_level, seasonLabel(team), rosterCounts.value[team.id] != null ? `${rosterCounts.value[team.id]} ${rosterCounts.value[team.id] === 1 ? 'player' : 'players'}` : ''].filter(Boolean)
    })
  }

  for (const team of rosterStore.rosterTeams) {
    if (seenTeams.has(team.id)) continue
    const players = playersOnTeam(team.id)
    items.push({
      id: team.id,
      name: team.name,
      logo: team.logo_url,
      code: team.join_code || team.id,
      inactive: team.active === false,
      canManageActive: staffRole(team.id),
      lines: [players.length ? players.join(', ') : (membership.roleFor(team.id) || 'roster'), team.sport?.name, team.age_group, genderLabel(team.gender), seasonLabel(team)].filter(Boolean)
    })
  }

  for (const team of inactiveTeams.value) {
    if (seenTeams.has(team.id)) continue
    seenTeams.add(team.id)
    items.push({
      id: team.id,
      name: team.name,
      logo: team.logo_url,
      unofficial: team.listing_status === 'unofficial',
      code: team.join_code || team.id,
      inactive: true,
      canManageActive: staffRole(team.id),
      lines: [membership.roleFor(team.id) || 'staff', team.sport?.name, team.age_group, genderLabel(team.gender), team.skill_level, seasonLabel(team)].filter(Boolean)
    })
  }

  return items
})

const visibleTeams = computed(() => {
  return teams.value.filter(item => {
    if (showAll.value) return true
    if (item.inactive) return false
    return !membership.isHidden(item.id)
  })
})

const unofficialTeams = computed(() => teamStore.userTeams.filter(team => team.listing_status === 'unofficial'))
const officialTeams = computed(() => teamStore.userTeams.filter(team => (
  team.listing_status !== 'unofficial'
  && (membership.roleFor(team.id) === 'director' || membership.roleFor(team.id) === 'manager')
)))

const openTeam = (item) => {
  if (item.inactive) return
  viewingAsTeamStore.setViewingAsTeam(item.id)
  router.push('/home')
}

const closeMenus = () => {
  showAddMenu.value = false
  openMenuId.value = null
}

const toggleAddMenu = () => {
  openMenuId.value = null
  showAddMenu.value = !showAddMenu.value
}

const toggleRowMenu = (item) => {
  showAddMenu.value = false
  openMenuId.value = openMenuId.value === item.id ? null : item.id
}

const chooseAdd = (kind) => {
  closeMenus()
  if (kind === 'join') {
    showJoin.value = true
    return
  }
  if (unofficialTeams.value.length) return
  openCreateTeam.value = true
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.add-menu-root, .row-menu-root')) return
  closeMenus()
}

const toggleHide = async (item) => {
  closeMenus()
  await membership.setHidden(item.id, !membership.isHidden(item.id))
}

const loadInactive = async () => {
  const result = await teamStore.loadInactiveTeams()
  inactiveTeams.value = result.data || []
}

const askMarkInactive = (item) => {
  closeMenus()
  itemToMarkInactive.value = item
}
const confirmMarkInactive = async () => {
  if (!itemToMarkInactive.value) return
  savingInactive.value = true
  const result = await teamStore.deleteTeam(itemToMarkInactive.value.id)
  savingInactive.value = false
  if (!result.error) {
    itemToMarkInactive.value = null
    await membership.load()
    await loadInactive()
  }
}

const reactivate = async (item) => {
  closeMenus()
  const result = await teamStore.reactivateTeam(item.id)
  if (!result.error) {
    await membership.load()
    await loadInactive()
  }
}

const submitJoin = async () => {
  joining.value = true
  await membership.requestJoin({
    code: joinForm.code,
    role: joinForm.role,
    firstName: joinForm.firstName,
    lastName: joinForm.lastName
  })
  joining.value = false
}

const onCreated = async () => {
  openCreateTeam.value = false
  await membership.load()
}

const onResolved = async () => {
  await membership.load()
  if (!unofficialTeams.value.length) openResolve.value = false
}

onMounted(async () => {
  document.addEventListener('click', onDocumentClick)
  await membership.load()
  await loadInactive()
  await feedStore.loadUnread()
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