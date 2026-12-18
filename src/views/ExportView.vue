<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
        <div class="flex flex-col lg:flex-row lg:items-center justify-between space-y-4 lg:space-y-0">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Schedule handoff</h1>
            <p class="text-gray-600 dark:text-gray-300">
              Download scheduled games only, in each platform's documented inbound file. Open dates and player RSVPs are not included.
            </p>
          </div>
          <div class="w-full sm:w-auto">
            <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
              Schedule for
            </label>
            <ViewingAsTeamSelector />
          </div>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <div class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 p-4">
        <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h2 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ viewingAsTeamStore.selectedTeam?.name || 'Select a team' }}
            </h2>
            <p class="text-sm text-gray-600 dark:text-gray-400">
              {{ games.length }} scheduled game{{ games.length === 1 ? '' : 's' }}
              <span v-if="viewingAsTeamStore.selectedTeam"> · {{ viewingAsTeamStore.selectedTeam.season }}</span>
            </p>
          </div>
          <router-link to="/calendar" class="btn btn-secondary justify-center">Back to Calendar</router-link>
        </div>
        <ul v-if="warnings.length" class="mt-4 space-y-1 text-sm text-amber-800 dark:text-amber-200">
          <li v-for="warning in warnings" :key="warning">{{ warning }}</li>
        </ul>
        <p v-if="statusMessage" class="mt-3 text-sm text-green-700 dark:text-green-300">{{ statusMessage }}</p>
      </div>

      <div v-if="games.length" class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700">
        <div class="p-4 border-b border-gray-200 dark:border-slate-700">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Games in this handoff</h3>
        </div>
        <ul class="divide-y divide-gray-200 dark:divide-slate-700">
          <li v-for="game in games" :key="game.id" class="p-4">
            <p class="font-medium text-gray-900 dark:text-gray-100">{{ game.opponent_name }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-400">
              {{ game.date }}
              <span v-if="game.time"> · {{ displayTime(game.time) }}</span>
              · {{ game.home_or_away === 'away' ? 'Away' : 'Home' }}
              · {{ game.duration_minutes || 60 }} min
              <span v-if="game.location"> · {{ game.location }}</span>
            </p>
          </li>
        </ul>
      </div>

      <div
        v-for="platform in platforms"
        :key="platform.id"
        class="bg-white dark:bg-slate-800 rounded-lg shadow border border-gray-200 dark:border-slate-700 p-4 space-y-3"
      >
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ platform.name }}</h3>
        <p class="text-sm text-gray-700 dark:text-gray-300">{{ platform.path }}</p>
        <ul class="list-disc pl-5 text-sm text-gray-600 dark:text-gray-400 space-y-1">
          <li v-for="note in platform.notes" :key="note">{{ note }}</li>
        </ul>
        <div class="flex flex-col sm:flex-row flex-wrap gap-2">
          <button
            v-for="file in platform.files"
            :key="file.id"
            class="btn btn-primary justify-center"
            :disabled="!viewingAsTeamStore.selectedTeam || games.length === 0"
            @click="runExport(file.id)"
          >
            {{ file.label }}
          </button>
        </div>
        <pre
          v-if="platform.id === 'heja'"
          class="text-xs bg-gray-50 dark:bg-slate-700 text-gray-800 dark:text-gray-100 p-3 rounded overflow-x-auto whitespace-pre-wrap"
        >{{ hejaList }}</pre>
        <div v-if="platform.id === 'spond' && spondRows.length" class="overflow-x-auto">
          <table class="min-w-full text-xs text-left text-gray-800 dark:text-gray-100">
            <thead>
              <tr>
                <th v-for="header in spondHeaders" :key="header" class="px-2 py-1 font-medium whitespace-nowrap">{{ header }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(row, index) in spondRows" :key="index" class="border-t border-gray-200 dark:border-slate-600">
                <td v-for="(cell, cellIndex) in row" :key="cellIndex" class="px-2 py-1 whitespace-nowrap">{{ cell }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useScheduleStore } from '../stores/schedule.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import ViewingAsTeamSelector from '../components/ViewingAsTeamSelector.vue'
import {
  PLATFORM_EXPORTS,
  buildExport,
  downloadExport,
  exportWarnings,
  hejaManualList,
  normalizeGames
} from '../utils/scheduleExport.js'

const teamStore = useTeamStore()
const scheduleStore = useScheduleStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const notificationStore = useNotificationStore()

const platforms = PLATFORM_EXPORTS
const statusMessage = ref('')
const spondPaste = ref('')

const games = computed(() => normalizeGames(scheduleStore.games))
const warnings = computed(() => exportWarnings(viewingAsTeamStore.selectedTeam, games.value))
const spondHeaders = computed(() => (spondPaste.value.split('\n')[0] || '').split('\t').filter(Boolean))
const spondRows = computed(() => {
  return spondPaste.value
    .trim()
    .split('\n')
    .slice(1)
    .filter(Boolean)
    .map((line) => line.split('\t'))
})
const hejaList = computed(() => {
  if (!viewingAsTeamStore.selectedTeam) return ''
  return hejaManualList(viewingAsTeamStore.selectedTeam, games.value)
})

const displayTime = (time) => {
  return new Date('2000-01-01T' + String(time).slice(0, 8)).toLocaleTimeString('en-US', {
    hour: 'numeric',
    minute: '2-digit'
  })
}

const loadSchedule = async () => {
  statusMessage.value = ''
  spondPaste.value = ''
  if (!viewingAsTeamStore.selectedTeamId) {
    scheduleStore.games = []
    return
  }
  await scheduleStore.loadTeamSchedule(viewingAsTeamStore.selectedTeamId)
  if (viewingAsTeamStore.selectedTeam) {
    spondPaste.value = buildExport('spond-paste', viewingAsTeamStore.selectedTeam, games.value).text
  }
}

const runExport = async (fileId) => {
  const team = viewingAsTeamStore.selectedTeam
  if (!team) return
  try {
    const file = buildExport(fileId, team, games.value)
    if (file.copy) {
      await navigator.clipboard.writeText(file.text)
      statusMessage.value = `${file.filename} copied.`
      notificationStore.success('Copied', 'The handoff text is on the clipboard.')
      return
    }
    downloadExport(file)
    statusMessage.value = `Downloaded ${file.filename}.`
  } catch (error) {
    notificationStore.error('Export Failed', error.message)
  }
}

onMounted(async () => {
  await teamStore.loadUserTeams()
  viewingAsTeamStore.initializeViewingAsTeam()
  await loadSchedule()
})

watch(() => viewingAsTeamStore.selectedTeamId, () => {
  loadSchedule()
})
</script>
