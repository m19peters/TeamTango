<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
        <div class="flex flex-col lg:flex-row lg:items-center justify-between space-y-4 lg:space-y-0">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">My Tournaments</h1>
            <p class="text-gray-600 dark:text-gray-300">
              This account can keep many teams, seasons, and tournaments. Post each event here.
            </p>
          </div>
          <button
            @click="openCreateModal"
            class="btn btn-primary shrink-0 w-full sm:w-auto justify-center"
          >
            + Add Tournament
          </button>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
      <div v-if="tournamentStore.tournaments.length === 0" class="text-center py-12">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-2">No tournaments yet</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">Add a tournament or showcase. You can post more than one.</p>
        <button @click="openCreateModal" class="btn btn-primary">Add Tournament</button>
      </div>

      <div v-else class="space-y-4">
        <article
          v-for="tournament in tournamentStore.tournaments"
          :key="tournament.id"
          class="card"
        >
          <div class="flex flex-col lg:flex-row lg:items-start justify-between gap-4">
            <div class="flex-1">
              <div class="flex flex-wrap items-center gap-2 mb-2">
                <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ tournament.name }}</h2>
                <span
                  class="text-xs px-2 py-1 rounded"
                  :class="tournament.published ? 'bg-green-100 text-green-800' : 'bg-gray-100 text-gray-700'"
                >
                  {{ tournament.published ? 'Published' : 'Draft' }}
                </span>
              </div>
              <p class="text-sm text-gray-600 dark:text-gray-300">
                {{ tournament.sports?.name || 'Sport not set' }}
                · {{ formatDate(tournament.start_date) }} to {{ formatDate(tournament.end_date) }}
              </p>
              <p v-if="locationLabel(tournament)" class="text-sm text-gray-600 dark:text-gray-300 mt-1">
                {{ locationLabel(tournament) }}
              </p>
              <p v-if="tournament.registration" class="text-sm text-gray-700 dark:text-gray-200 mt-2">
                Registration: {{ tournament.registration }}
              </p>
              <p v-if="tournament.details" class="text-sm text-gray-700 dark:text-gray-200 mt-2">
                {{ tournament.details }}
              </p>
            </div>
            <div class="flex gap-2">
              <button @click="openEditModal(tournament)" class="btn btn-secondary text-sm">Edit</button>
              <button
                @click="removeTournament(tournament)"
                class="btn text-sm px-3 py-2 bg-red-100 text-red-700 hover:bg-red-200 dark:bg-red-900 dark:text-red-200"
              >
                Delete
              </button>
            </div>
          </div>
        </article>
      </div>
    </div>

    <div v-if="showModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[85vh] overflow-y-auto shadow-2xl">
        <div class="p-6">
          <div class="flex items-center justify-between mb-6">
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">
              {{ editingId ? 'Edit Tournament' : 'Add Tournament' }}
            </h3>
            <button @click="closeModal" class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300">
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>

          <form @submit.prevent="saveTournament" class="space-y-4">
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Tournament name</label>
              <input v-model="form.name" type="text" required maxlength="120" class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Sport</label>
              <select v-model="form.sportId" class="input-field">
                <option value="">Select a sport</option>
                <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
              </select>
            </div>
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Starts</label>
                <input v-model="form.startDate" type="date" required class="input-field" />
              </div>
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Ends</label>
                <input v-model="form.endDate" type="date" required class="input-field" />
              </div>
            </div>
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">City</label>
                <input v-model="form.city" type="text" maxlength="100" class="input-field" />
              </div>
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">State</label>
                <input v-model="form.state" type="text" maxlength="100" class="input-field" />
              </div>
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Venue</label>
              <input v-model="form.venue" type="text" maxlength="120" class="input-field" />
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Registration</label>
              <textarea v-model="form.registration" rows="2" class="input-field" placeholder="Registration link or instructions"></textarea>
            </div>
            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Details</label>
              <textarea v-model="form.details" rows="3" class="input-field" placeholder="Age groups, format, or other details"></textarea>
            </div>
            <label class="flex items-center gap-2 text-sm text-gray-700 dark:text-gray-300">
              <input v-model="form.published" type="checkbox" class="rounded" />
              Publish this tournament
            </label>
            <div class="flex space-x-3 pt-2">
              <button type="button" @click="closeModal" class="btn btn-secondary flex-1">Cancel</button>
              <button type="submit" class="btn btn-primary flex-1" :disabled="saving">
                {{ saving ? 'Saving...' : (editingId ? 'Update Tournament' : 'Add Tournament') }}
              </button>
            </div>
          </form>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'

const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()

const showModal = ref(false)
const editingId = ref(null)
const saving = ref(false)

const form = reactive({
  name: '',
  sportId: '',
  startDate: '',
  endDate: '',
  city: '',
  state: '',
  venue: '',
  registration: '',
  details: '',
  published: true
})

const resetForm = () => {
  form.name = ''
  form.sportId = ''
  form.startDate = ''
  form.endDate = ''
  form.city = ''
  form.state = ''
  form.venue = ''
  form.registration = ''
  form.details = ''
  form.published = true
}

const openCreateModal = () => {
  editingId.value = null
  resetForm()
  showModal.value = true
}

const openEditModal = (tournament) => {
  editingId.value = tournament.id
  form.name = tournament.name || ''
  form.sportId = tournament.sport_id || ''
  form.startDate = tournament.start_date || ''
  form.endDate = tournament.end_date || ''
  form.city = tournament.city || ''
  form.state = tournament.state || ''
  form.venue = tournament.venue || ''
  form.registration = tournament.registration || ''
  form.details = tournament.details || ''
  form.published = tournament.published !== false
  showModal.value = true
}

const closeModal = () => {
  showModal.value = false
  editingId.value = null
  resetForm()
}

const saveTournament = async () => {
  saving.value = true
  const result = await tournamentStore.saveTournament(form, editingId.value)
  saving.value = false
  if (!result.error) closeModal()
}

const removeTournament = async (tournament) => {
  if (!confirm(`Remove ${tournament.name}?`)) return
  await tournamentStore.deleteTournament(tournament.id)
}

const formatDate = (dateStr) => {
  const [year, month, day] = dateStr.split('-').map(Number)
  return new Date(year, month - 1, day).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric'
  })
}

const locationLabel = (tournament) => {
  return [tournament.venue, tournament.city, tournament.state].filter(Boolean).join(', ')
}

onMounted(async () => {
  await teamStore.loadSports()
  await tournamentStore.loadMyTournaments()
})
</script>
