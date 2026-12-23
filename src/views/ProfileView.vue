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
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ item.name }}</p>
            <p class="text-sm text-gray-500 dark:text-gray-400">{{ item.kind }} · {{ item.role }}</p>
          </div>
          <div class="flex flex-wrap gap-2">
            <button type="button" class="btn btn-secondary text-sm" @click="copyId(item)">Copy ID</button>
            <button type="button" class="btn btn-secondary text-sm" @click="toggleHide(item)">
              {{ assignmentStore.isHidden(item.kind, item.id) ? 'Show on Assignments' : 'Hide from Assignments' }}
            </button>
          </div>
        </div>
        <p v-if="!linkedItems.length" class="text-sm text-gray-600 dark:text-gray-300">No linked teams or tournaments yet.</p>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted } from 'vue'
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

const assignmentStore = useAssignmentStore()
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const rosterStore = useRosterStore()
const themeStore = useThemeStore()
const authStore = useAuthStore()
const notificationStore = useNotificationStore()
const router = useRouter()

const linkedItems = computed(() => {
  const items = []
  const seen = new Set()
  for (const team of [...teamStore.userTeams, ...rosterStore.rosterTeams]) {
    if (seen.has(team.id)) continue
    seen.add(team.id)
    items.push({
      key: `team:${team.id}`,
      kind: 'team',
      id: team.id,
      name: team.name,
      role: [assignmentStore.roleForTeam(team.id) || 'member', seasonLabel(team)].filter(Boolean).join(' · '),
      code: team.join_code || team.id
    })
  }
  for (const tournament of tournamentStore.tournaments) {
    items.push({
      key: `tournament:${tournament.id}`,
      kind: 'tournament',
      id: tournament.id,
      name: tournament.name,
      role: assignmentStore.roleForTournament(tournament.id) || 'staff',
      code: tournament.join_code || tournament.id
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

const signOut = async () => {
  const result = await authStore.signOut()
  if (!result.error) router.push('/')
}

onMounted(() => {
  assignmentStore.loadAll()
})
</script>
