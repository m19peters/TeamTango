<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-6">
      <ProfileEditor />

      <div class="card space-y-3">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Appearance</h2>
          <button type="button" class="btn btn-secondary text-sm" @click="themeStore.toggleTheme">
            {{ themeStore.isDark ? 'Light mode' : 'Dark mode' }}
          </button>
        </div>
        <button type="button" class="btn btn-secondary" @click="signOut">Sign out</button>
      </div>

      <div class="card space-y-4">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Your teams and tournaments</h2>
        <div v-for="item in linkedItems" :key="item.key" class="border border-gray-200 dark:border-slate-700 rounded-xl p-4 space-y-3">
          <div>
            <p class="font-medium text-gray-900 dark:text-gray-100">
              {{ item.name }}
              <span v-if="item.inactive" class="ml-2 text-xs px-2 py-1 rounded-full bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200">Inactive</span>
            </p>
            <p class="text-sm text-gray-500 dark:text-gray-400">{{ item.kindLabel }}</p>
            <p class="text-sm text-gray-500 dark:text-gray-400">{{ item.role }}</p>
          </div>
          <div class="flex flex-wrap gap-2">
            <button type="button" class="btn btn-secondary text-sm" @click="copyId(item)">Copy ID</button>
            <button v-if="!item.inactive" type="button" class="btn btn-secondary text-sm" @click="toggleHide(item)">
              {{ assignmentStore.isHidden(item.kind, item.id) ? 'Show on Teams' : 'Hide from Teams' }}
            </button>
            <button
              v-if="item.canManageActive && !item.inactive"
              type="button"
              class="btn text-sm bg-orange-100 text-orange-700"
              @click="teamToMarkInactive = item"
            >
              Mark inactive
            </button>
            <button
              v-if="item.canManageActive && item.inactive"
              type="button"
              class="btn text-sm bg-green-100 text-green-700"
              @click="reactivate(item)"
            >
              Reactivate
            </button>
          </div>
        </div>
        <p v-if="!linkedItems.length" class="text-sm text-gray-600 dark:text-gray-300">No linked teams or tournaments yet.</p>
      </div>
    </div>

    <div v-if="teamToMarkInactive" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Mark team inactive?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ teamToMarkInactive.name }} will leave Teams and search. You can reactivate it later from Profile.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="teamToMarkInactive = null">Cancel</button>
          <button type="button" class="btn flex-1 bg-orange-600 text-white" :disabled="savingInactive" @click="confirmMarkInactive">
            {{ savingInactive ? 'Saving...' : 'Mark inactive' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import ProfileEditor from '../components/ProfileEditor.vue'
import { useAssignmentStore } from '../stores/assignments.js'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useRosterStore } from '../stores/roster.js'
import { useThemeStore } from '../stores/theme.js'
import { useAuthStore } from '../stores/auth.js'
import { useNotificationStore } from '../stores/notifications.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { eventKindLabel } from '../utils/eventKind.js'

const assignmentStore = useAssignmentStore()
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const rosterStore = useRosterStore()
const themeStore = useThemeStore()
const authStore = useAuthStore()
const notificationStore = useNotificationStore()
const router = useRouter()

const inactiveTeams = ref([])
const teamToMarkInactive = ref(null)
const savingInactive = ref(false)

const staffRole = (teamId) => {
  const role = assignmentStore.roleForTeam(teamId)
  return role === 'manager' || role === 'coach'
}

const linkedItems = computed(() => {
  const items = []
  const seen = new Set()
  for (const team of [...teamStore.userTeams, ...inactiveTeams.value, ...rosterStore.rosterTeams]) {
    if (seen.has(team.id)) continue
    seen.add(team.id)
    items.push({
      key: `team:${team.id}`,
      kind: 'team',
      id: team.id,
      name: team.name,
      kindLabel: 'team',
      role: [assignmentStore.roleForTeam(team.id) || 'member', seasonLabel(team)].filter(Boolean).join(', '),
      code: team.join_code || team.id,
      inactive: team.active === false,
      canManageActive: staffRole(team.id)
    })
  }
  for (const tournament of tournamentStore.tournaments) {
    items.push({
      key: `tournament:${tournament.id}`,
      kind: 'tournament',
      id: tournament.id,
      name: tournament.name,
      kindLabel: eventKindLabel(tournament).toLowerCase(),
      role: assignmentStore.roleForTournament(tournament.id) || 'staff',
      code: tournament.join_code || tournament.id,
      inactive: false,
      canManageActive: false
    })
  }
  return items
})

const copyId = async (item) => {
  await navigator.clipboard.writeText(item.code)
  notificationStore.success('Copied', `${item.name} ID copied.`)
}

const toggleHide = async (item) => {
  await assignmentStore.setHidden(item.kind, item.id, !assignmentStore.isHidden(item.kind, item.id))
}

const loadInactive = async () => {
  const result = await teamStore.loadInactiveTeams()
  inactiveTeams.value = result.data || []
}

const confirmMarkInactive = async () => {
  if (!teamToMarkInactive.value) return
  savingInactive.value = true
  const result = await teamStore.deleteTeam(teamToMarkInactive.value.id)
  savingInactive.value = false
  if (!result.error) {
    teamToMarkInactive.value = null
    await assignmentStore.loadAll()
    await loadInactive()
  }
}

const reactivate = async (item) => {
  const result = await teamStore.reactivateTeam(item.id)
  if (!result.error) {
    await assignmentStore.loadAll()
    await loadInactive()
  }
}

const signOut = async () => {
  const result = await authStore.signOut()
  if (result.error) {
    notificationStore.error('Could not sign out', result.error.message || 'Please try again.')
    return
  }
  router.push('/')
}

onMounted(async () => {
  await assignmentStore.loadAll()
  await loadInactive()
})
</script>
