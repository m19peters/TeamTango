<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-6 overflow-x-hidden">
      <div v-if="!assignmentStore.assignmentOpen" class="card text-center py-10">
        <p class="text-gray-700 dark:text-gray-200">Choose an assignment first.</p>
        <router-link to="/assignments" class="btn btn-primary mt-4 inline-flex">Open Assignments</router-link>
      </div>

      <template v-else-if="assignmentStore.currentKind === 'tournament' && tournament">
        <div class="card space-y-3">
          <div class="flex items-start justify-between gap-3">
            <div>
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ tournament.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.sports?.name || 'Sport not set' }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.start_date }} to {{ tournament.end_date }}</p>
            </div>
            <button v-if="assignmentStore.isStaff" type="button" class="btn btn-secondary text-sm" @click="editTournament = true">Edit</button>
          </div>
          <p v-if="tournament.venue || tournament.city" class="text-sm">{{ [tournament.venue, tournament.city, tournament.state].filter(Boolean).join(', ') }}</p>
          <p v-if="tournament.registration" class="text-sm">Registration: {{ tournament.registration }}</p>
          <p v-if="tournament.details" class="text-sm">{{ tournament.details }}</p>
          <p class="text-sm text-gray-500">Tournament ID: {{ tournament.join_code }}</p>
          <FollowCount kind="tournament" :target-id="tournament.id" />
          <button v-if="assignmentStore.isStaff" type="button" class="btn text-sm bg-red-100 text-red-700" @click="removeTournament">Delete tournament</button>
        </div>
      </template>

      <template v-else-if="team">
        <div v-if="team.listing_status === 'unofficial'" class="card space-y-3 border-amber-300 bg-amber-50 dark:bg-amber-950/30" data-testid="unofficial-assignment-warning">
          <p class="text-sm text-amber-900 dark:text-amber-100">This unofficial team must be resolved before it can rank, appear in Discover, or take a public page.</p>
          <router-link to="/assignments" class="btn btn-primary text-sm inline-flex">Resolve teams</router-link>
        </div>
        <div class="card space-y-3">
          <div class="flex items-start gap-4">
            <div class="w-16 h-16 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold">
              <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover" />
              <span v-else>{{ team.name.charAt(0) }}</span>
            </div>
            <div class="flex-1">
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ team.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.sport?.name }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.age_group }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.skill_level }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ seasonLabel(team) }}</p>
              <p v-for="detail in teamSportDetails" :key="detail" class="text-sm text-gray-600 dark:text-gray-300">{{ detail }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">Your role: {{ assignmentStore.currentRole }}</p>
            </div>
            <button v-if="assignmentStore.isStaff" type="button" class="btn btn-secondary text-sm" @click="editTeam = true">Edit</button>
          </div>
          <p class="text-sm">{{ team.city }}, {{ team.state }}</p>
          <p v-if="team.home_venue" class="text-sm">{{ team.home_venue }}</p>
          <p v-if="team.description" class="text-sm">{{ team.description }}</p>
          <p v-if="rankingReady && team.listing_status !== 'unofficial'" class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-page-ranking">
            <span data-testid="team-page-rank">{{ teamRankLabel }}</span>
          </p>
          <p v-if="rankingReady && team.listing_status !== 'unofficial'" class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-page-followers">{{ teamFollowerLabel }}</p>
          <p v-else-if="team.listing_status !== 'unofficial'" class="text-sm text-gray-500" data-testid="team-page-ranking-loading">Loading rank...</p>
          <p v-if="team.listing_status !== 'unofficial'" class="text-xs text-gray-400" data-testid="team-page-id">Team ID {{ team.join_code }}</p>
        </div>

        <div class="card space-y-4">
          <div>
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Public message</h2>
            <p v-if="!editingMessages" class="text-sm text-gray-700 dark:text-gray-200 mt-2" data-testid="team-public-message">{{ teamMessages.public_message || 'No public message yet.' }}</p>
          </div>
          <div>
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Private message</h2>
            <p v-if="!editingMessages" class="text-sm text-gray-700 dark:text-gray-200 mt-2" data-testid="team-private-message">{{ teamMessages.private_message || 'No private message yet.' }}</p>
          </div>
          <form v-if="assignmentStore.canCurateTeamMessages && editingMessages" class="space-y-3" @submit.prevent="saveTeamMessages">
            <div>
              <label class="block text-sm font-medium mb-1" for="public-message">Public message</label>
              <textarea id="public-message" v-model="messageDraft.publicMessage" class="input-field" rows="3" maxlength="2000"></textarea>
            </div>
            <div>
              <label class="block text-sm font-medium mb-1" for="private-message">Private message</label>
              <textarea id="private-message" v-model="messageDraft.privateMessage" class="input-field" rows="3" maxlength="2000"></textarea>
            </div>
            <div class="flex gap-2">
              <button type="button" class="btn btn-secondary" @click="editingMessages = false">Cancel</button>
              <button type="submit" class="btn btn-primary" :disabled="savingMessages">{{ savingMessages ? 'Saving...' : 'Save messages' }}</button>
            </div>
          </form>
          <button
            v-else-if="assignmentStore.canCurateTeamMessages"
            type="button"
            class="btn btn-secondary text-sm"
            data-testid="edit-team-messages"
            @click="startEditingMessages"
          >
            Edit messages
          </button>
        </div>

        <div class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-3">Next event</h2>
          <p v-if="!nextEvent" class="text-sm text-gray-600 dark:text-gray-300">No upcoming event.</p>
          <div v-else>
            <p class="text-xl font-semibold text-gray-900 dark:text-gray-100">{{ nextEventLabel }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ nextEvent.date }} {{ nextEvent.time || '' }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ nextEvent.location || team.home_venue }}</p>
          </div>
        </div>

        <div class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-3">Recent games</h2>
          <div v-if="recentGames.length" class="space-y-3">
            <div v-for="game in recentGames" :key="game.id">
              <p class="text-sm font-medium">{{ game.date }}</p>
              <p class="text-sm font-medium">{{ game.opponent_name }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ game.outcome || 'No outcome yet' }} {{ scoreLabel(game) }}</p>
            </div>
          </div>
          <p v-else class="text-sm text-gray-600 dark:text-gray-300">No recent games.</p>
        </div>
      </template>

      <div v-if="assignmentStore.assignmentOpen" class="card space-y-4">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Staff</h2>
        </div>
        <p v-if="!staffReady" class="text-sm text-gray-600 dark:text-gray-300">Loading staff...</p>
        <div v-for="person in staffReady ? currentStaff : []" :key="person.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div class="flex items-center gap-3 min-w-0">
            <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
            <div class="min-w-0">
              <p class="font-medium text-gray-900 dark:text-gray-100 truncate">{{ person.display_name }}</p>
              <p class="text-xs text-gray-500">{{ person.role }}</p>
            </div>
          </div>
          <div class="flex flex-wrap gap-2">
            <button type="button" class="btn btn-secondary text-sm" @click="messageUser(person.user_id)">Message</button>
            <a v-if="team?.phone" class="btn btn-secondary text-sm" :href="`tel:${team.phone}`">Call</a>
            <button
              v-if="canRemoveStaff(person)"
              type="button"
              class="btn text-sm bg-red-100 text-red-700"
              @click="removeStaff(person)"
            >
              Remove
            </button>
          </div>
        </div>

        <form v-if="assignmentStore.isStaff" class="space-y-3 pt-2" @submit.prevent="inviteStaff">
          <label class="block text-sm font-medium" for="staff-email">Staff email</label>
          <input id="staff-email" v-model="staffInvite.email" type="email" required class="input-field" />
          <label class="block text-sm font-medium" for="staff-role">Role</label>
          <select id="staff-role" v-model="staffInvite.role" class="input-field">
            <option v-for="role in staffRoleOptions" :key="role" :value="role">{{ role }}</option>
          </select>
          <button type="submit" class="btn btn-primary">Invite staff</button>
          <p v-if="staffInviteLink" class="text-xs break-all text-gray-600 dark:text-gray-300">They join by signing in with the invited email. {{ staffInviteLink }}</p>
          <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" @click="copyStaffInvite">Copy invite link</button>
        </form>
      </div>

      <div v-if="assignmentStore.isStaff && assignmentStore.currentKind === 'team'" class="card space-y-3">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Join requests</h2>
        <div v-for="request in assignmentStore.joinRequests" :key="request.id" class="flex items-center justify-between gap-3">
          <p class="text-sm">{{ request.requested_role }} {{ request.player_first_name || 'Player' }} {{ request.player_last_name || '' }}</p>
          <div class="flex gap-2">
            <button type="button" class="btn btn-primary text-sm" @click="review(request.id, true)">Approve</button>
            <button type="button" class="btn btn-secondary text-sm" @click="review(request.id, false)">Decline</button>
          </div>
        </div>
        <p v-if="!assignmentStore.joinRequests.length" class="text-sm text-gray-600 dark:text-gray-300">No pending requests.</p>
      </div>

      <div v-if="assignmentStore.isStaff && team && dashboard" class="card">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Team activity</h2>
        <button type="button" class="dashboard-tile text-left w-full" @click="openRequests">
          <p class="text-sm">Messages</p>
          <p class="text-2xl font-bold">{{ dashboard.requestsCount }}</p>
        </button>
      </div>
    </div>

    <TeamEditorModal v-if="editTeam && team" :team="team" @close="editTeam = false" @saved="reload" />
    <TournamentEditorModal v-if="editTournament && tournament" :tournament="tournament" @close="editTournament = false" @saved="reload" />

    <div v-if="dashboardStore.showDislikedModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-2xl w-full max-h-[80vh] overflow-hidden">
        <div class="p-6 border-b border-gray-200 dark:border-slate-700 flex items-center justify-between">
          <h3 class="text-xl font-bold">Disliked teams</h3>
          <button type="button" @click="dashboardStore.closeAllModals">Close</button>
        </div>
        <div class="p-6 max-h-[60vh] overflow-y-auto space-y-3">
          <p v-if="!dashboardStore.dislikedTeams.length" class="text-sm text-gray-600">No disliked teams yet</p>
          <div v-for="item in dashboardStore.dislikedTeams" :key="item.interaction.id" class="flex items-center justify-between gap-3">
            <p>{{ item.targetTeam.name }}</p>
            <button type="button" class="btn btn-secondary text-sm" @click="removeDislike(item)">Remove</button>
          </div>
        </div>
      </div>
    </div>

    <div v-if="dashboardStore.showLikedModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-2xl w-full max-h-[80vh] overflow-hidden">
        <div class="p-6 border-b border-gray-200 dark:border-slate-700 flex items-center justify-between">
          <h3 class="text-xl font-bold">Liked teams</h3>
          <button type="button" @click="dashboardStore.closeAllModals">Close</button>
        </div>
        <div class="p-6 max-h-[60vh] overflow-y-auto space-y-3">
          <p v-if="!dashboardStore.likedTeams.length" class="text-sm text-gray-600">No liked teams yet</p>
          <div v-for="item in dashboardStore.likedTeams" :key="`${item.interaction.id}-${item.direction}`" class="flex items-center justify-between gap-3">
            <p>{{ item.targetTeam.name }}, {{ item.direction }}</p>
            <button type="button" class="btn btn-secondary text-sm" @click="toggleLike(item)">
              {{ item.direction === 'incoming' ? 'Like back' : 'Unlike' }}
            </button>
          </div>
        </div>
      </div>
    </div>

    <div v-if="dashboardStore.showRequestsModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-7xl w-full h-[95vh] flex flex-col overflow-hidden">
        <div class="p-6 border-b flex items-center justify-between">
          <h3 class="text-xl font-bold">Team messages</h3>
          <button type="button" @click="dashboardStore.closeAllModals">Close</button>
        </div>
        <div class="flex-1 overflow-hidden">
          <MessageView :is-modal="true" />
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useAssignmentStore } from '../stores/assignments.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useScheduleStore } from '../stores/schedule.js'
import { useDashboardStore } from '../stores/dashboard.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useFollowStore } from '../stores/follows.js'
import { useRankingsStore } from '../stores/rankings.js'
import FollowCount from '../components/FollowCount.vue'
import UserAvatar from '../components/UserAvatar.vue'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import MessageView from './MessageView.vue'
import { seasonLabel } from '../data/seasonOptions.js'
import { sportDetailSummary } from '../data/sportDetailFields.js'
import { supabase } from '../config/supabase.js'

const router = useRouter()
const assignmentStore = useAssignmentStore()
const followStore = useFollowStore()
const rankingsStore = useRankingsStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const scheduleStore = useScheduleStore()
const dashboardStore = useDashboardStore()
const tournamentStore = useTournamentStore()

const editTeam = ref(false)
const editTournament = ref(false)
const staffInvite = reactive({ email: '', role: 'coach' })
const staffInviteLink = ref('')
const rankingReady = ref(false)
const staffReady = ref(false)
const teamMessages = ref({ public_message: '', private_message: '' })
const editingMessages = ref(false)
const savingMessages = ref(false)
const messageDraft = reactive({ publicMessage: '', privateMessage: '' })

const team = computed(() => viewingAsTeamStore.selectedTeam)
const teamSportDetails = computed(() => sportDetailSummary(team.value?.sport?.name, team.value?.sport_details))
const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const currentStaff = computed(() => assignmentStore.currentKind === 'tournament' ? assignmentStore.tournamentStaff : assignmentStore.staff)
const staffRoleOptions = computed(() => assignmentStore.currentKind === 'tournament' ? ['director', 'staff'] : ['manager', 'coach'])

const upcomingGames = computed(() => {
  const today = new Date().toISOString().slice(0, 10)
  return [...scheduleStore.games].filter(game => game.date >= today).sort((a, b) => `${a.date}${a.time || ''}`.localeCompare(`${b.date}${b.time || ''}`))
})
const nextEvent = computed(() => upcomingGames.value[0] || null)
const nextEventLabel = computed(() => {
  if (!nextEvent.value) return ''
  if (nextEvent.value.event_type === 'game') return `Game vs ${nextEvent.value.opponent_name}`
  return nextEvent.value.title || 'Event'
})
const recentGames = computed(() => {
  const today = new Date().toISOString().slice(0, 10)
  return [...scheduleStore.games].filter(game => game.event_type === 'game' && game.date < today).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 4)
})
const dashboard = computed(() => dashboardStore.dashboardData.find(row => row.team?.id === team.value?.id) || null)

const teamRankLabel = computed(() => {
  const rank = rankingsStore.ownRanking?.follower_rank
  return rank ? `Rank ${rank}` : 'Not ranked'
})

const teamFollowerLabel = computed(() => {
  const count = Number(rankingsStore.ownRanking?.follower_count) || 0
  return count === 1 ? '1 follower' : `${count} followers`
})

const scoreLabel = (game) => {
  if (game.team_score == null || game.opponent_score == null) return ''
  return `${game.team_score}-${game.opponent_score}`
}

const canRemoveStaff = (person) => {
  if (!assignmentStore.isStaff) return false
  if (assignmentStore.currentKind === 'team' && person.role === 'manager' && !assignmentStore.isManager) return false
  return true
}

const messageUser = (userId) => {
  router.push({ path: '/messages', query: { user: userId } })
}

const inviteStaff = async () => {
  const result = await assignmentStore.inviteStaff({
    teamId: assignmentStore.currentKind === 'team' ? team.value?.id : null,
    tournamentId: assignmentStore.currentKind === 'tournament' ? tournament.value?.id : null,
    email: staffInvite.email,
    role: staffInvite.role
  })
  if (!result.error && result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/assignments')}`
    staffInvite.email = ''
  }
}

const copyStaffInvite = async () => {
  if (!staffInviteLink.value) return
  await navigator.clipboard.writeText(staffInviteLink.value)
}

const removeStaff = async (person) => {
  if (assignmentStore.currentKind === 'tournament') await assignmentStore.removeTournamentStaff(person)
  else await assignmentStore.removeTeamStaff(person)
}

const review = async (id, approve) => {
  await assignmentStore.reviewJoin(id, approve)
  await assignmentStore.loadJoinRequests(team.value?.id)
}

const removeTournament = async () => {
  if (!confirm(`Remove ${tournament.value.name}?`)) return
  await tournamentStore.deleteTournament(tournament.value.id)
  router.push('/assignments')
}

const openDisliked = async () => {
  await dashboardStore.openDislikedModal()
}

const openLiked = async () => {
  await dashboardStore.openLikedModal()
}

const openRequests = () => {
  dashboardStore.openRequestsModal()
}

const removeDislike = async (item) => {
  await dashboardStore.removeDislike(item.interaction.user_team_id, item.interaction.target_team_id)
}

const toggleLike = async (item) => {
  await dashboardStore.toggleLike(item.userTeam.id, item.targetTeam.id, item.direction === 'incoming' ? 'incoming' : 'outgoing')
}

const startEditingMessages = () => {
  messageDraft.publicMessage = teamMessages.value.public_message || ''
  messageDraft.privateMessage = teamMessages.value.private_message || ''
  editingMessages.value = true
}

const loadTeamMessages = async (teamId) => {
  const { data, error } = await supabase.rpc('get_team_page_messages', { team_uuid: teamId })
  if (error) {
    console.error('Error loading team messages:', error)
    teamMessages.value = { public_message: '', private_message: '' }
    return
  }
  const row = Array.isArray(data) ? data[0] : data
  teamMessages.value = {
    public_message: row?.public_message || '',
    private_message: row?.private_message || ''
  }
}

const saveTeamMessages = async () => {
  if (!team.value?.id) return
  savingMessages.value = true
  const { error } = await supabase.rpc('save_team_page_messages', {
    team_uuid: team.value.id,
    public_text: messageDraft.publicMessage,
    private_text: messageDraft.privateMessage
  })
  savingMessages.value = false
  if (error) {
    console.error('Error saving team messages:', error)
    return
  }
  editingMessages.value = false
  await loadTeamMessages(team.value.id)
}

const reload = async () => {
  editTeam.value = false
  editTournament.value = false
  editingMessages.value = false
  rankingReady.value = false
  staffReady.value = false
  await assignmentStore.loadAll()
  if (team.value?.id) {
    const teamId = team.value.id
    await Promise.all([
      scheduleStore.loadTeamSchedule(teamId),
      assignmentStore.loadStaffForTeam(teamId).finally(() => { staffReady.value = true }),
      assignmentStore.loadJoinRequests(teamId),
      dashboardStore.initialize(),
      followStore.loadFollowCounts('team', [teamId]),
      rankingsStore.loadOwnRanking(teamId).finally(() => { rankingReady.value = true }),
      loadTeamMessages(teamId)
    ])
  }
  if (tournament.value?.id) {
    await assignmentStore.loadStaffForTournament(tournament.value.id)
    staffReady.value = true
    await followStore.loadFollowCounts('tournament', [tournament.value.id])
  }
}

onMounted(async () => {
  await reload()
  rankingsStore.subscribeToRankingUpdates(() => {
    if (team.value?.id) rankingsStore.loadOwnRanking(team.value.id)
  })
})
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], reload)
onUnmounted(() => {
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>

<style scoped>
.dashboard-tile {
  @apply bg-gray-50 dark:bg-slate-900 rounded-xl p-4 border border-gray-200 dark:border-slate-700;
}
</style>
