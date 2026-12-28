<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="close">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[85vh] overflow-hidden shadow-2xl flex flex-col">
      <div class="shrink-0 px-6 pt-5">
        <Breadcrumbs :parents="[{ label: 'Calendar', onClick: close }]" current="Export" testid="modal-breadcrumbs" />
      </div>
      <div class="px-6 pt-3 pb-4 flex items-start justify-between gap-4">
        <div>
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">Export</h3>
          <p class="text-sm text-gray-600 dark:text-gray-400">
            Scheduled games, practices, and other events. Open dates and player RSVPs are not included. Game-only files leave practices and other events out.
          </p>
        </div>
        <button
          type="button"
          class="text-gray-400 hover:text-gray-600 dark:text-gray-500 dark:hover:text-gray-300"
          aria-label="Close export"
          @click="close"
        >
          <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
          </svg>
        </button>
      </div>

      <div class="px-6 pb-4 overflow-y-auto min-h-0 space-y-4">
        <div v-if="viewingAsTeamStore.selectedTeam" class="text-sm text-gray-700 dark:text-gray-300">
          {{ viewingAsTeamStore.selectedTeam.name }}
          · {{ games.length }} scheduled event{{ games.length === 1 ? '' : 's' }}
        </div>

        <ul v-if="warnings.length" class="space-y-1 text-sm text-amber-800 dark:text-amber-200">
          <li v-for="warning in warnings" :key="warning">{{ warning }}</li>
        </ul>

        <div>
          <label for="export-vendor" class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">
            Outside vendor
          </label>
          <select id="export-vendor" v-model="selectedVendorId" class="input-field">
            <option value="">Select a vendor</option>
            <option v-for="platform in platforms" :key="platform.id" :value="platform.id">
              {{ platform.name }}
            </option>
          </select>
        </div>

        <div v-if="selectedPlatform" class="space-y-3">
          <h4 class="text-base font-medium text-gray-900 dark:text-gray-100">{{ selectedPlatform.name }}</h4>
          <p class="text-sm text-gray-700 dark:text-gray-300">{{ selectedPlatform.path }}</p>
          <ul class="list-disc pl-5 text-sm text-gray-600 dark:text-gray-400 space-y-1">
            <li v-for="note in selectedPlatform.notes" :key="note">{{ note }}</li>
          </ul>
          <div class="flex flex-col sm:flex-row flex-wrap gap-2">
            <button
              v-for="file in selectedPlatform.files"
              :key="file.id"
              type="button"
              class="btn btn-primary justify-center"
              :disabled="!viewingAsTeamStore.selectedTeam || games.length === 0"
              @click="runExport(file.id)"
            >
              {{ file.label }}
            </button>
          </div>
          <pre
            v-if="selectedPlatform.id === 'heja'"
            class="text-xs bg-gray-50 dark:bg-slate-700 text-gray-800 dark:text-gray-100 p-3 rounded overflow-x-auto whitespace-pre-wrap"
          >{{ hejaList }}</pre>
          <div v-if="selectedPlatform.id === 'spond' && spondRows.length" class="overflow-x-auto">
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

        <p v-if="statusMessage" class="text-sm text-green-700 dark:text-green-300">{{ statusMessage }}</p>
      </div>

      <div class="p-6 border-t border-gray-200 dark:border-slate-700">
        <button type="button" class="btn btn-secondary w-full justify-center" @click="close">
          Close
        </button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useScheduleStore } from '../stores/schedule.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useNotificationStore } from '../stores/notifications.js'
import Breadcrumbs from './Breadcrumbs.vue'
import {
  PLATFORM_EXPORTS,
  buildExport,
  downloadExport,
  exportWarnings,
  hejaManualList,
  normalizeGames
} from '../utils/scheduleExport.js'

const emit = defineEmits(['close'])

const scheduleStore = useScheduleStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const notificationStore = useNotificationStore()

const platforms = PLATFORM_EXPORTS
const selectedVendorId = ref('')
const statusMessage = ref('')
const spondPaste = ref('')

const games = computed(() => normalizeGames(scheduleStore.games))
const warnings = computed(() => exportWarnings(viewingAsTeamStore.selectedTeam, games.value))
const selectedPlatform = computed(() => platforms.find((platform) => platform.id === selectedVendorId.value) || null)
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

const close = () => emit('close')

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

onMounted(loadSchedule)

watch(() => viewingAsTeamStore.selectedTeamId, () => {
  loadSchedule()
})

watch(selectedVendorId, () => {
  statusMessage.value = ''
})
</script>
