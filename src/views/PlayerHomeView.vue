<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <div class="flex items-center space-x-4">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">My Teams</h1>
            <p class="text-gray-600 dark:text-gray-300">Teams your players are rostered on</p>
          </div>
          <button
            @click="themeStore.toggleTheme"
            class="p-2 text-gray-400 dark:text-gray-500 hover:text-gray-600 dark:hover:text-gray-300 transition-colors"
            :title="themeStore.isDark ? 'Switch to light mode' : 'Switch to dark mode'"
          >
            <svg v-if="!themeStore.isDark" class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M20.354 15.354A9 9 0 018.646 3.646 9.003 9.003 0 0012 21a9.003 9.003 0 008.354-5.646z" />
            </svg>
            <svg v-else class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 3v1m0 16v1m9-9h-1M4 12H3m15.364 6.364l-.707-.707M6.343 6.343l-.707-.707m12.728 0l-.707.707M6.343 17.657l-.707.707M16 12a4 4 0 11-8 0 4 4 0 018 0z" />
            </svg>
          </button>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <ProfileEditor />
      <div v-if="loadingTeams" class="text-center py-12">
        <p class="text-gray-600 dark:text-gray-300">Loading teams...</p>
      </div>

      <div v-else-if="rosterStore.rosterTeams.length === 0" class="text-center py-12">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-2">No teams yet</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          A manager needs to add this email as the player or as a parent or guardian. After that, this account sees the same team view even if the player never signs in.
        </p>
      </div>

      <div v-else class="space-y-6">
        <article v-for="team in rosterStore.rosterTeams" :key="team.id" class="card">
          <div class="flex flex-col lg:flex-row lg:items-start justify-between gap-4">
            <div class="flex-1">
              <div class="flex items-center mb-3">
                <div class="w-10 h-10 mr-3 shrink-0">
                  <img
                    v-if="team.logo_url"
                    :src="team.logo_url"
                    :alt="`${team.name} logo`"
                    class="w-full h-full rounded-full object-cover border border-gray-200 dark:border-gray-600"
                  />
                  <div
                    v-else
                    class="w-full h-full bg-gradient-to-br from-primary-500 to-primary-600 rounded-full flex items-center justify-center text-white text-sm font-bold"
                  >
                    {{ team.name.charAt(0).toUpperCase() }}
                  </div>
                </div>
                <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ team.name }}</h3>
              </div>
              <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4 text-sm">
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Sport:</span> <span class="ml-1">{{ team.sport?.name }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Age Group:</span> <span class="ml-1">{{ team.age_group }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Gender:</span> <span class="ml-1">{{ genderLabel(team.gender) }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Level:</span> <span class="ml-1">{{ team.skill_level }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Location:</span> <span class="ml-1">{{ team.city }}, {{ team.state }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Home Venue:</span> <span class="ml-1">{{ team.home_venue }}</span></div>
                <div><span class="font-medium text-gray-500 dark:text-gray-400">Season:</span> <span class="ml-1">{{ seasonLabel(team) }}</span></div>
              </div>
              <p v-if="team.description" class="text-sm text-gray-700 dark:text-gray-200 mt-3">{{ team.description }}</p>
              <div class="mt-3 space-y-2">
                <p class="text-sm text-gray-600 dark:text-gray-300">Your players</p>
                <div
                  v-for="player in playersOnTeam(team.id)"
                  :key="player.id"
                  class="flex items-center gap-3"
                >
                  <UserAvatar :src="player.avatar_url" :name="rosterStore.playerName(player)" size="sm" />
                  <span class="text-sm text-gray-800 dark:text-gray-100">{{ rosterStore.playerName(player) }}</span>
                  <label class="text-xs text-primary-600 dark:text-primary-400 cursor-pointer">
                    Set picture
                    <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="hidden" @change="saveLinkedPlayerPhoto(player, $event)" />
                  </label>
                </div>
                <p v-if="!playersOnTeam(team.id).length" class="text-sm text-gray-600 dark:text-gray-300">Linked player</p>
              </div>
            </div>
            <div class="flex flex-wrap gap-2">
              <button class="btn btn-primary text-sm px-3 py-1" @click="openRoster(team)">Roster</button>
              <button class="btn btn-secondary text-sm px-3 py-1" @click="openCalendar(team)">Calendar</button>
            </div>
          </div>
        </article>
      </div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useRosterStore } from '../stores/roster.js'
import { useThemeStore } from '../stores/theme.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { genderLabel } from '../data/teamGender.js'
import ProfileEditor from '../components/ProfileEditor.vue'
import UserAvatar from '../components/UserAvatar.vue'
import { useProfileStore } from '../stores/profile.js'

const router = useRouter()
const rosterStore = useRosterStore()
const themeStore = useThemeStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const profileStore = useProfileStore()
const rosterRows = ref([])
const loadingTeams = ref(true)

const playersOnTeam = (teamId) => {
  const playerIds = new Set(
    rosterRows.value.filter(row => row.team_id === teamId).map(row => row.player_id)
  )
  return rosterStore.myPlayers.filter(player => playerIds.has(player.id))
}

const openRoster = (team) => {
  viewingAsTeamStore.setViewingAsTeam(team.id)
  router.push('/roster')
}

const openCalendar = (team) => {
  viewingAsTeamStore.setViewingAsTeam(team.id)
  router.push('/calendar')
}

const saveLinkedPlayerPhoto = async (player, event) => {
  const file = event.target.files?.[0]
  if (!file) return
  const result = await profileStore.savePlayerAvatar(player.id, file)
  if (!result.error) {
    await rosterStore.loadRosterContext()
  }
}

onMounted(async () => {
  loadingTeams.value = true
  await rosterStore.claimPendingInvites()
  await rosterStore.loadRosterContext()
  viewingAsTeamStore.initializeViewingAsTeam()
  const playerIds = rosterStore.myPlayers.map(player => player.id)
  if (!playerIds.length) {
    rosterRows.value = []
    loadingTeams.value = false
    return
  }
  const { data } = await supabase
    .from('team_roster')
    .select('team_id, player_id')
    .in('player_id', playerIds)
  rosterRows.value = data || []
  loadingTeams.value = false
})
</script>
