<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <div class="flex flex-col lg:flex-row lg:items-center justify-between gap-4">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Roster</h1>
            <p class="text-gray-600 dark:text-gray-300">
              {{ canManageRoster ? 'Add players to this team and invite parents, guardians, or the player.' : 'Players on this team, and people linked to them.' }}
            </p>
          </div>
          <div class="w-full sm:w-auto">
            <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
              Roster for
            </label>
            <ViewingAsTeamSelector />
          </div>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <div v-if="!selectedTeam" class="card text-center py-10">
        <p class="text-gray-600 dark:text-gray-300">
          {{ profileStore.isPlayerSide ? 'Ask a team manager to roster your player, or accept an invite.' : 'Create a team, then add players to its roster.' }}
        </p>
      </div>

      <template v-else>
        <div v-if="canManageRoster" class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Add a player</h2>
          <form class="grid grid-cols-1 md:grid-cols-2 gap-4" @submit.prevent="submitAddPlayer">
            <div class="md:col-span-2" v-if="availableExistingPlayers.length">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Existing player</label>
              <select v-model="addForm.existingPlayerId" class="input-field">
                <option value="">Create a new player</option>
                <option v-for="player in availableExistingPlayers" :key="player.id" :value="player.id">
                  {{ rosterStore.playerName(player) }}
                </option>
              </select>
            </div>
            <div v-if="!addForm.existingPlayerId">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">First name</label>
              <input v-model="addForm.firstName" type="text" required maxlength="100" class="input-field" />
            </div>
            <div v-if="!addForm.existingPlayerId">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Last name</label>
              <input v-model="addForm.lastName" type="text" required maxlength="100" class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Jersey number (optional)</label>
              <input v-model="addForm.jerseyNumber" type="text" maxlength="10" class="input-field" />
            </div>
            <div class="md:col-span-2">
              <button type="submit" class="btn btn-primary" :disabled="savingPlayer">
                {{ savingPlayer ? 'Saving...' : 'Add to roster' }}
              </button>
            </div>
          </form>
        </div>

        <div class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">
            {{ selectedTeam.name }} players
          </h2>
          <div v-if="rosterStore.loading" class="text-sm text-gray-500">Loading roster...</div>
          <div v-else-if="rosterStore.teamRoster.length === 0" class="text-sm text-gray-600 dark:text-gray-300">
            No players on this roster yet.
          </div>
          <div v-else class="space-y-4">
            <article v-for="row in rosterStore.teamRoster" :key="row.id" class="border border-gray-200 dark:border-slate-600 rounded-lg p-4">
              <div class="flex flex-col sm:flex-row sm:items-start justify-between gap-3">
                <div>
                  <h3 class="font-medium text-gray-900 dark:text-gray-100">
                    {{ rosterStore.playerName(row.player) }}
                    <span v-if="row.jersey_number" class="text-sm text-gray-500">#{{ row.jersey_number }}</span>
                  </h3>
                  <p class="text-sm text-gray-600 dark:text-gray-300 mt-1">
                    Linked accounts:
                    <span v-if="!row.linkedUsers?.length">none yet</span>
                    <span v-else>{{ row.linkedUsers.map(user => `${user.email} (${user.relationship})`).join(', ') }}</span>
                  </p>
                </div>
                <button
                  v-if="canManageRoster"
                  type="button"
                  class="btn text-sm px-3 py-1 bg-red-100 text-red-700"
                  @click="removePlayer(row)"
                >
                  Remove
                </button>
              </div>
            </article>
          </div>
        </div>

        <div v-if="inviteablePlayers.length" class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">Invite someone</h2>
          <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
            Invite another parent or guardian, or the player, by email. They will be linked to the players and teams you choose.
          </p>
          <form class="space-y-4" @submit.prevent="submitInvite">
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Email</label>
              <input v-model="inviteForm.email" type="email" required class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">They are a</label>
              <select v-model="inviteForm.relationship" class="input-field">
                <option value="guardian">Parent or guardian</option>
                <option value="parent">Parent</option>
                <option value="player">Player</option>
              </select>
            </div>
            <div>
              <p class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Players</p>
              <label v-for="player in inviteablePlayers" :key="player.id" class="flex items-center gap-2 text-sm text-gray-800 dark:text-gray-100 mb-1">
                <input type="checkbox" :value="player.id" v-model="inviteForm.playerIds" />
                {{ rosterStore.playerName(player) }}
              </label>
            </div>
            <div>
              <p class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Teams</p>
              <label v-for="team in inviteableTeams" :key="team.id" class="flex items-center gap-2 text-sm text-gray-800 dark:text-gray-100 mb-1">
                <input type="checkbox" :value="team.id" v-model="inviteForm.teamIds" />
                {{ team.name }} · {{ team.season }}
              </label>
            </div>
            <button type="submit" class="btn btn-primary" :disabled="savingInvite">
              {{ savingInvite ? 'Creating...' : 'Create invite link' }}
            </button>
          </form>

          <div v-if="latestInviteLink" class="mt-4 p-3 rounded-lg bg-gray-50 dark:bg-slate-700">
            <p class="text-sm font-medium text-gray-900 dark:text-gray-100 mb-2">Invite link</p>
            <p class="text-xs break-all text-gray-700 dark:text-gray-200">{{ latestInviteLink }}</p>
            <button type="button" class="btn btn-secondary text-sm mt-2" @click="copyInviteLink">Copy link</button>
          </div>
        </div>

        <div v-if="rosterStore.invites.length" class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Invites</h2>
          <div class="space-y-3">
            <div v-for="invite in rosterStore.invites" :key="invite.id" class="flex flex-col sm:flex-row sm:items-center justify-between gap-2 border-b border-gray-100 dark:border-slate-700 pb-3">
              <div>
                <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ invite.email }}</p>
                <p class="text-xs text-gray-500">{{ invite.relationship }} · {{ invite.status }}</p>
              </div>
              <div class="flex gap-2">
                <button
                  v-if="invite.status === 'pending'"
                  type="button"
                  class="btn btn-secondary text-sm"
                  @click="copySpecificInvite(invite.token)"
                >
                  Copy link
                </button>
                <button
                  v-if="invite.status === 'pending' && invite.invited_by === authStore.user?.id"
                  type="button"
                  class="btn text-sm bg-gray-100 dark:bg-slate-700"
                  @click="cancelInvite(invite)"
                >
                  Cancel
                </button>
              </div>
            </div>
          </div>
        </div>
      </template>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useProfileStore } from '../stores/profile.js'
import { useRosterStore } from '../stores/roster.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import ViewingAsTeamSelector from '../components/ViewingAsTeamSelector.vue'

const authStore = useAuthStore()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const notificationStore = useNotificationStore()

const savingPlayer = ref(false)
const savingInvite = ref(false)
const latestInviteLink = ref('')
const managedPlayers = ref([])

const addForm = reactive({
  existingPlayerId: '',
  firstName: '',
  lastName: '',
  jerseyNumber: ''
})

const inviteForm = reactive({
  email: '',
  relationship: 'guardian',
  playerIds: [],
  teamIds: []
})

const selectedTeam = computed(() => viewingAsTeamStore.selectedTeam)
const canManageRoster = computed(() => {
  return Boolean(selectedTeam.value && teamStore.userTeams.some(team => team.id === selectedTeam.value.id))
})

const rosterPlayerIds = computed(() => rosterStore.teamRoster.map(row => row.player_id))

const availableExistingPlayers = computed(() => {
  const onRoster = new Set(rosterPlayerIds.value)
  return managedPlayers.value.filter(player => !onRoster.has(player.id))
})

const inviteablePlayers = computed(() => {
  if (canManageRoster.value) {
    return rosterStore.teamRoster.map(row => row.player).filter(Boolean)
  }
  return rosterStore.myPlayers
})

const inviteableTeams = computed(() => {
  if (canManageRoster.value) return teamStore.userTeams
  return rosterStore.rosterTeams
})

const refreshRoster = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId) return
  await rosterStore.loadTeamRoster(teamId)
  if (canManageRoster.value) {
    managedPlayers.value = await rosterStore.loadManagedPlayers()
  }
  const playerIds = canManageRoster.value
    ? rosterStore.teamRoster.map(row => row.player_id)
    : rosterStore.myPlayers.map(player => player.id)
  await rosterStore.loadInvitesForPlayers(playerIds)
  inviteForm.playerIds = inviteablePlayers.value.map(player => player.id)
  inviteForm.teamIds = selectedTeam.value ? [selectedTeam.value.id] : []
}

const submitAddPlayer = async () => {
  if (!selectedTeam.value) return
  savingPlayer.value = true
  await rosterStore.addPlayerToTeam({
    teamId: selectedTeam.value.id,
    firstName: addForm.firstName,
    lastName: addForm.lastName,
    jerseyNumber: addForm.jerseyNumber,
    existingPlayerId: addForm.existingPlayerId || null
  })
  savingPlayer.value = false
  addForm.existingPlayerId = ''
  addForm.firstName = ''
  addForm.lastName = ''
  addForm.jerseyNumber = ''
  await refreshRoster()
}

const removePlayer = async (row) => {
  if (!selectedTeam.value) return
  await rosterStore.removePlayerFromTeam(selectedTeam.value.id, row.id)
  await refreshRoster()
}

const submitInvite = async () => {
  savingInvite.value = true
  const result = await rosterStore.createInvite({
    email: inviteForm.email,
    relationship: inviteForm.relationship,
    playerIds: inviteForm.playerIds,
    teamIds: inviteForm.teamIds
  })
  savingInvite.value = false
  if (!result.error && result.data?.token) {
    latestInviteLink.value = rosterStore.inviteLink(result.data.token)
    inviteForm.email = ''
    await refreshRoster()
  }
}

const copyInviteLink = async () => {
  if (!latestInviteLink.value) return
  await navigator.clipboard.writeText(latestInviteLink.value)
  notificationStore.success('Copied', 'Invite link copied.')
}

const copySpecificInvite = async (token) => {
  await navigator.clipboard.writeText(rosterStore.inviteLink(token))
  notificationStore.success('Copied', 'Invite link copied.')
}

const cancelInvite = async (invite) => {
  await rosterStore.cancelInvite(invite.id)
  await refreshRoster()
}

onMounted(async () => {
  await profileStore.loadProfile()
  await teamStore.loadUserTeams()
  await rosterStore.loadRosterContext()
  viewingAsTeamStore.validateSelection()
  await refreshRoster()
})

watch(() => viewingAsTeamStore.selectedTeamId, () => {
  refreshRoster()
})
</script>
