<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[85vh] overflow-y-auto shadow-2xl p-6">
      <div class="flex items-center justify-between mb-6">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ tournament ? 'Edit Tournament' : 'Add Tournament' }}</h3>
        <button type="button" class="text-gray-400" @click="$emit('close')">Close</button>
      </div>
      <form class="space-y-4" @submit.prevent="save">
        <input v-model="form.name" class="input-field" required maxlength="120" placeholder="Tournament name" />
        <select v-model="form.sportId" class="input-field">
          <option value="">Sport</option>
          <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
        </select>
        <div class="grid grid-cols-2 gap-3">
          <input v-model="form.startDate" type="date" required class="input-field" />
          <input v-model="form.endDate" type="date" required class="input-field" />
        </div>
        <input v-model="form.city" class="input-field" placeholder="City" />
        <input v-model="form.state" class="input-field" placeholder="State" />
        <input v-model="form.venue" class="input-field" placeholder="Venue" />
        <textarea v-model="form.registration" class="input-field" rows="2" placeholder="Registration"></textarea>
        <textarea v-model="form.details" class="input-field" rows="3" placeholder="Details"></textarea>
        <label class="flex items-center gap-2 text-sm"><input v-model="form.published" type="checkbox" /> Publish this tournament</label>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1" :disabled="saving">{{ saving ? 'Saving...' : 'Save tournament' }}</button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup>
import { onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'

const props = defineProps({
  tournament: { type: Object, default: null }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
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

const save = async () => {
  saving.value = true
  const result = await tournamentStore.saveTournament(form, props.tournament?.id || null)
  saving.value = false
  if (!result.error) emit('saved', result.data)
}

onMounted(async () => {
  if (!teamStore.sports.length) await teamStore.loadSports()
  if (!props.tournament) return
  form.name = props.tournament.name || ''
  form.sportId = props.tournament.sport_id || ''
  form.startDate = props.tournament.start_date || ''
  form.endDate = props.tournament.end_date || ''
  form.city = props.tournament.city || ''
  form.state = props.tournament.state || ''
  form.venue = props.tournament.venue || ''
  form.registration = props.tournament.registration || ''
  form.details = props.tournament.details || ''
  form.published = props.tournament.published !== false
})
</script>
