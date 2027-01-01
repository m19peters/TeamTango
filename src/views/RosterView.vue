<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3 md:py-4">
        <Breadcrumbs class="mb-1 md:mb-2" :parents="assignmentCrumbs" current="Roster" />
        <div class="flex flex-col lg:flex-row lg:items-center justify-between gap-4">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Roster</h1>
            <p class="text-gray-600 dark:text-gray-300">
              {{ canManageRoster ? 'Add the player, then a parent or guardian email if the player will not sign in. A linked account sees this team even if the player never logs in.' : 'Players on this team, and people linked to them.' }}
            </p>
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
        <ProfileEditor v-if="!canManageRoster" />
        <div v-if="canManageRoster" class="card">
          <ManagerRosterPanel :team-id="selectedTeam.id" />
        </div>

        <template v-if="!canManageRoster">
          <div class="card">
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">
              {{ selectedTeam.name }} players
            </h2>
            <div v-if="rosterStore.loading" class="text-sm text-gray-500">Loading roster...</div>
            <div v-else-if="rosterStore.teamRoster.length === 0" class="text-sm text-gray-600 dark:text-gray-300">
              No players on this roster yet.
            </div>
            <div v-else class="space-y-4">
              <button
                v-for="row in rosterStore.teamRoster"
                :key="row.id"
                type="button"
                class="w-full text-left border border-gray-200 dark:border-slate-600 rounded-lg p-4 hover:border-primary-300 dark:hover:border-primary-500"
                @click="openPlayerDetails(row)"
              >
                <div class="flex items-start gap-3">
                  <UserAvatar :src="row.player?.avatar_url" :name="rosterStore.playerName(row.player)" />
                  <div class="min-w-0">
                    <h3 class="font-medium text-gray-900 dark:text-gray-100">
                      {{ rosterStore.playerName(row.player) }}
                      <span v-if="row.jersey_number" class="text-sm text-gray-500">#{{ row.jersey_number }}</span>
                    </h3>
                    <div class="mt-2 flex flex-wrap gap-2">
                      <span v-if="!row.linkedUsers?.length" class="text-sm text-gray-600 dark:text-gray-300">No linked accounts yet</span>
                      <span
                        v-for="user in row.linkedUsers"
                        :key="user.user_id"
                        class="inline-flex items-center gap-2 text-sm text-gray-700 dark:text-gray-200"
                      >
                        <UserAvatar :src="user.avatar_url" :name="user.display_name" size="sm" />
                        {{ user.display_name }}, {{ user.relationship }}
                      </span>
                    </div>
                    <p class="text-xs text-primary-600 dark:text-primary-400 mt-2">View player details</p>
                  </div>
                </div>
              </button>
            </div>
          </div>

          <div v-if="inviteablePlayers.length" class="card">
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">Invite someone</h2>
            <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
              Invite another parent or guardian, or the player, by email. Send them the link. They join from that page with one password.
            </p>
            <form class="space-y-4" novalidate @submit.prevent="submitInvite">
              <div>
                <FormLabel required>Email</FormLabel>
                <input v-model="inviteForm.email" type="email" class="input-field" />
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
                  {{ team.name }}, {{ team.season }}
                </label>
              </div>
              <FormError :message="inviteError" testid="roster-invite-error" />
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
                  <p class="text-xs text-gray-500">{{ invite.relationship }}, {{ invite.status }}</p>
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
      </template>
    </div>

    <PlayerRosterDetailsModal
      :team-id="selectedTeam?.id || ''"
      :player="selectedPlayer"
      @close="selectedPlayer = null"
    />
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
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import ManagerRosterPanel from '../components/ManagerRosterPanel.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import PlayerRosterDetailsModal from '../components/PlayerRosterDetailsModal.vue'
import UserAvatar from '../components/UserAvatar.vue'
import ProfileEditor from '../components/ProfileEditor.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'

const authStore = useAuthStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const notificationStore = useNotificationStore()

const savingInvite = ref(false)
const latestInviteLink = ref('')
const inviteError = ref('')
const selectedPlayer = ref(null)

const inviteForm = reactive({
  email: '',
  relationship: 'guardian',
  playerIds: [],
  teamIds: []
})

const selectedTeam = computed(() => viewingAsTeamStore.selectedTeam)
const teamMembership = useTeamMembershipStore()
const canManageRoster = computed(() => teamMembership.isStaff)

const inviteablePlayers = computed(() => rosterStore.myPlayers)
const inviteableTeams = computed(() => rosterStore.rosterTeams)

const refreshRoster = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (!teamId) return
  await rosterStore.loadTeamRoster(teamId)
  const playerIds = rosterStore.myPlayers.map(player => player.id)
  await rosterStore.loadInvitesForPlayers(playerIds)
  inviteForm.playerIds = inviteablePlayers.value.map(player => player.id)
  inviteForm.teamIds = selectedTeam.value ? [selectedTeam.value.id] : []
}

const submitInvite = async () => {
  inviteError.value = ''
  if (!String(inviteForm.email || '').trim()) {
    inviteError.value = 'Email is required.'
    return
  }
  if (!inviteForm.playerIds.length) {
    inviteError.value = 'Choose at least one player.'
    return
  }
  if (!inviteForm.teamIds.length) {
    inviteError.value = 'Choose at least one team.'
    return
  }
  savingInvite.value = true
  const result = await rosterStore.createInvite({
    email: inviteForm.email,
    relationship: inviteForm.relationship,
    playerIds: inviteForm.playerIds,
    teamIds: inviteForm.teamIds
  })
  savingInvite.value = false
  if (result.error) {
    inviteError.value = result.error.message || 'Could not create the invite link.'
    return
  }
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

const openPlayerDetails = (row) => {
  selectedPlayer.value = row.player
}

onMounted(async () => {
  rosterStore.loading = true
  await profileStore.loadProfile()
  await rosterStore.claimPendingInvites()
  await teamMembership.load()
  await teamStore.loadUserTeams()
  await rosterStore.loadRosterContext()
  viewingAsTeamStore.validateSelection()
  await refreshRoster()
  if (!viewingAsTeamStore.selectedTeamId) rosterStore.loading = false
})

watch(() => viewingAsTeamStore.selectedTeamId, () => {
  refreshRoster()
})
</script>
