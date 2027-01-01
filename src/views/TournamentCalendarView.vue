<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-5xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Calendar" />
      <div class="card space-y-3">
        <div class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Calendar</h1>
            <p class="text-sm text-gray-600 dark:text-gray-300">Tournament games, practices, and other events.</p>
          </div>
          <button v-if="tournamentMembership.isTournamentStaff" type="button" class="btn btn-primary text-sm" data-testid="tournament-calendar-add" @click="openEditor()">+ Add</button>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-3 gap-2">
          <select v-model="filters.age" class="input-field">
            <option value="">All ages</option>
            <option v-for="age in ages" :key="age" :value="age">{{ age }}</option>
          </select>
          <select v-model="filters.division" class="input-field">
            <option value="">All divisions</option>
            <option v-for="division in manage.divisions" :key="division.id" :value="division.id">{{ divisionLabel(division) }}</option>
          </select>
          <select v-model="filters.team" class="input-field">
            <option value="">All teams</option>
            <option v-for="team in teamOptions" :key="team.id" :value="team.id">{{ team.name }}</option>
          </select>
        </div>
      </div>

      <div class="space-y-2" data-testid="tournament-calendar-list">
        <div v-for="event in visibleEvents" :key="event.id" class="card space-y-2">
          <p class="text-xs uppercase tracking-wide text-gray-500">
            {{ event.event_type }}
            <span v-if="event.event_type === 'game'"> · {{ gameTypeLabel(event.game_type) }}</span>
          </p>
          <p class="font-medium text-gray-900 dark:text-gray-100">{{ eventTitle(event) }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ formatTournamentWhen(event.event_date, event.event_time) }}</p>
          <p v-if="event.tournament_divisions" class="text-xs text-gray-500">{{ divisionLabel(event.tournament_divisions) }}</p>
          <p v-if="event.location" class="text-sm text-gray-600 dark:text-gray-300">{{ event.location }}</p>
          <p v-if="event.home_score != null" class="text-sm font-medium">Official: {{ event.home_score }}-{{ event.away_score }}</p>
          <p v-if="event.home_points != null" class="text-xs text-gray-500">Points: {{ event.home_team?.name || 'Home' }} {{ event.home_points }}, {{ event.away_team?.name || 'Away' }} {{ event.away_points }}</p>
          <div v-if="tournamentMembership.isTournamentStaff" class="flex flex-wrap gap-2">
            <button type="button" class="btn btn-secondary text-xs" @click="openEditor(event)">Edit</button>
            <button v-if="event.event_type === 'game'" type="button" class="btn btn-secondary text-xs" @click="openScore(event)">Record official score</button>
            <button type="button" class="btn text-xs bg-red-100 text-red-700" @click="eventToDelete = event">Delete</button>
          </div>
        </div>
        <p v-if="!visibleEvents.length" class="card text-sm text-gray-600 dark:text-gray-300">No events match these filters.</p>
      </div>
    </div>

    <ModalShell
      v-if="editorOpen"
      :title="editingId ? 'Edit event' : 'Add event'"
      :parents="[{ label: 'Calendar' }]"
      :current="editingId ? 'Edit event' : 'Add event'"
      @close="closeEditor"
    >
      <form class="space-y-3" novalidate @submit.prevent="save">
        <div>
          <FormLabel html-for="tournament-event-type" required>Event type</FormLabel>
          <select id="tournament-event-type" v-model="form.eventType" class="input-field">
            <option value="game">Game</option>
            <option value="practice">Practice</option>
            <option value="other">Other</option>
          </select>
        </div>
        <div v-if="form.eventType !== 'game'">
          <FormLabel html-for="tournament-event-title" :required="form.eventType === 'other'">Title</FormLabel>
          <input id="tournament-event-title" v-model="form.title" class="input-field" :placeholder="form.eventType === 'practice' ? 'Practice' : 'Title'" />
          <FormError :message="editorError === 'Title is required.' ? editorError : ''" />
        </div>
        <div v-if="form.eventType !== 'game'">
          <FormLabel html-for="tournament-event-division">Division</FormLabel>
          <select id="tournament-event-division" v-model="form.divisionId" class="input-field">
            <option value="">Any division</option>
            <option v-for="division in manage.divisions" :key="division.id" :value="division.id">{{ divisionLabel(division) }}</option>
          </select>
        </div>
        <template v-if="form.eventType === 'game'">
          <div>
            <FormLabel html-for="tournament-game-type" required>Game type</FormLabel>
            <select id="tournament-game-type" v-model="form.gameType" class="input-field">
              <option v-for="row in GAME_TYPES" :key="row.value" :value="row.value">{{ row.label }}</option>
            </select>
          </div>
          <div>
            <FormLabel html-for="tournament-home-team" required>Home team</FormLabel>
            <select id="tournament-home-team" v-model="form.homeTeamId" class="input-field" data-testid="tournament-home-team">
              <option value="">Home team</option>
              <option v-for="row in assignedTeams" :key="row.team_id" :value="row.team_id">{{ teamOptionLabel(row) }}</option>
            </select>
          </div>
          <div>
            <FormLabel html-for="tournament-away-team" required>Away team</FormLabel>
            <select id="tournament-away-team" v-model="form.awayTeamId" class="input-field" data-testid="tournament-away-team">
              <option value="">Away team</option>
              <option v-for="row in assignedTeams" :key="row.team_id" :value="row.team_id">{{ teamOptionLabel(row) }}</option>
            </select>
          </div>
        </template>
        <div>
          <FormLabel html-for="tournament-event-date" required>Date</FormLabel>
          <input id="tournament-event-date" v-model="form.date" type="date" class="input-field" data-testid="tournament-event-date" />
        </div>
        <div>
          <FormLabel html-for="tournament-event-time">Time</FormLabel>
          <input id="tournament-event-time" v-model="form.time" type="time" class="input-field" data-testid="tournament-event-time" />
        </div>
        <div>
          <FormLabel html-for="tournament-event-location">Location</FormLabel>
          <LocationSearch v-model="form.location" />
        </div>
        <p v-if="conflicts.length" class="text-sm text-amber-700">Conflict: {{ conflicts.map(row => `${row.team_name} already has ${row.event_label}`).join('; ') }}</p>
        <FormError :message="editorError" testid="tournament-event-error" />
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary flex-1" @click="closeEditor">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1">Save</button>
        </div>
      </form>
    </ModalShell>

    <ModalShell
      v-if="scoreEvent"
      title="Official score"
      :parents="[{ label: 'Calendar' }]"
      current="Official score"
      @close="scoreEvent = null"
    >
      <form class="space-y-3" novalidate @submit.prevent="saveScore">
        <p class="text-sm">{{ eventTitle(scoreEvent) }}</p>
        <p v-if="scoreEvent.event_type === 'game'" class="text-xs text-gray-500">{{ gameTypeLabel(scoreEvent.game_type) }}</p>
        <div>
          <FormLabel html-for="tournament-home-score" required>{{ scoreEvent.home_team?.name || 'Home' }} score</FormLabel>
          <input id="tournament-home-score" v-model="scoreHome" type="number" min="0" class="input-field" />
        </div>
        <div>
          <FormLabel html-for="tournament-away-score" required>{{ scoreEvent.away_team?.name || 'Away' }} score</FormLabel>
          <input id="tournament-away-score" v-model="scoreAway" type="number" min="0" class="input-field" />
        </div>
        <div>
          <FormLabel html-for="tournament-home-points" required>{{ scoreEvent.home_team?.name || 'Home' }} points</FormLabel>
          <input id="tournament-home-points" v-model="scoreHomePoints" type="number" min="0" class="input-field" />
        </div>
        <div>
          <FormLabel html-for="tournament-away-points" required>{{ scoreEvent.away_team?.name || 'Away' }} points</FormLabel>
          <input id="tournament-away-points" v-model="scoreAwayPoints" type="number" min="0" class="input-field" />
        </div>
        <FormError :message="scoreError" testid="tournament-score-error" />
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary flex-1" @click="scoreEvent = null">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1">Save score</button>
        </div>
      </form>
    </ModalShell>

    <ConfirmDialog
      v-if="eventToDelete"
      title="Delete event?"
      :message="`${eventTitle(eventToDelete)} will be removed from this tournament calendar.`"
      :parents="[{ label: 'Calendar', onClick: () => { eventToDelete = null } }]"
      current="Delete event"
      confirm-label="Delete"
      danger
      confirm-testid="confirm-delete-tournament-event"
      @cancel="eventToDelete = null"
      @confirm="confirmDelete"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { divisionLabel, GAME_TYPES, gameTypeLabel, useTournamentManageStore } from '../stores/tournamentManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { genderLabel } from '../data/teamGender.js'
import LocationSearch from '../components/LocationSearch.vue'
import ModalShell from '../components/ModalShell.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import { formatTournamentWhen } from '../utils/tournamentDates.js'

const tournamentMembership = useTournamentMembershipStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const manage = useTournamentManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const filters = reactive({ age: '', division: '', team: '' })
const editorOpen = ref(false)
const editingId = ref(null)
const scoreEvent = ref(null)
const eventToDelete = ref(null)
const scoreHome = ref('')
const scoreAway = ref('')
const scoreHomePoints = ref('')
const scoreAwayPoints = ref('')
const conflicts = ref([])
const editorError = ref('')
const scoreError = ref('')
const form = reactive({
  eventType: 'game',
  title: '',
  divisionId: '',
  homeTeamId: '',
  awayTeamId: '',
  gameType: 'preliminary',
  date: '',
  time: '',
  location: '',
  durationMinutes: 60,
  notes: ''
})

const registered = computed(() => manage.registrations.filter(row => row.status === 'registered'))
const assignedTeams = computed(() => registered.value.filter(row => row.division_id))
const teamOptionLabel = (row) => {
  const name = row.teams?.name || 'Team'
  const placement = row.tournament_divisions
    ? divisionLabel(row.tournament_divisions)
    : (row.age_group || '')
  const gender = genderLabel(row.teams?.gender)
  const bits = [placement, gender].filter(Boolean)
  return bits.length ? `${name} · ${bits.join(' · ')}` : name
}
const teamOptions = computed(() => registered.value.map(row => ({ id: row.team_id, name: row.teams?.name })))
const ages = computed(() => [...new Set(manage.divisions.map(row => row.age_group))])

const visibleEvents = computed(() => manage.events.filter(event => {
  const division = event.tournament_divisions
  if (filters.age && division?.age_group !== filters.age) return false
  if (filters.division && event.division_id !== filters.division) return false
  if (filters.team && event.home_team_id !== filters.team && event.away_team_id !== filters.team) return false
  return true
}))

const eventTitle = (event) => {
  if (event.event_type === 'game') return `${event.home_team?.name || 'Home'} vs ${event.away_team?.name || 'Away'}`
  return event.title || event.event_type
}

const reload = async () => {
  const id = viewingAsTeamStore.selectedTournamentId
  if (!id) return
  await Promise.all([
    manage.loadDivisions(id),
    manage.loadRegistrations(id),
    manage.loadEvents(id)
  ])
}

const openEditor = (event = null) => {
  editingId.value = event?.id || null
  form.eventType = event?.event_type || 'game'
  form.title = event?.title || ''
  form.divisionId = event?.division_id || ''
  form.homeTeamId = event?.home_team_id || ''
  form.awayTeamId = event?.away_team_id || ''
  form.gameType = event?.game_type || 'preliminary'
  form.date = event?.event_date || viewingAsTeamStore.selectedTournament?.start_date || ''
  form.time = event?.event_time ? String(event.event_time).slice(0, 5) : ''
  form.location = event?.location || ''
  editorError.value = ''
  conflicts.value = []
  editorOpen.value = true
}

const closeEditor = () => {
  editorOpen.value = false
}

const save = async () => {
  editorError.value = ''
  if (!form.date) {
    editorError.value = 'Date is required.'
    return
  }
  if (form.eventType === 'game') {
    if (!form.homeTeamId) {
      editorError.value = 'Home team is required.'
      return
    }
    if (!form.awayTeamId) {
      editorError.value = 'Away team is required.'
      return
    }
    if (form.homeTeamId === form.awayTeamId) {
      editorError.value = 'Choose two different teams.'
      return
    }
  } else if (form.eventType === 'other' && !String(form.title || '').trim()) {
    editorError.value = 'Title is required.'
    return
  }
  if (form.eventType === 'practice' && !String(form.title || '').trim()) form.title = 'Practice'
  if (form.eventType === 'game' && form.homeTeamId && form.awayTeamId && form.date) {
    conflicts.value = await manage.checkConflicts([form.homeTeamId, form.awayTeamId], form.date, form.time, editingId.value)
  }
  const result = await manage.saveEvent(viewingAsTeamStore.selectedTournamentId, form, editingId.value)
  if (result.error) {
    editorError.value = result.error.message || 'Could not save this event.'
    return
  }
  editorOpen.value = false
}

const confirmDelete = async () => {
  if (!eventToDelete.value) return
  await manage.removeEvent(viewingAsTeamStore.selectedTournamentId, eventToDelete.value.id)
  eventToDelete.value = null
}

const openScore = (event) => {
  scoreEvent.value = event
  scoreHome.value = event.home_score ?? ''
  scoreAway.value = event.away_score ?? ''
  scoreHomePoints.value = event.home_points ?? ''
  scoreAwayPoints.value = event.away_points ?? ''
  scoreError.value = ''
}

const saveScore = async () => {
  scoreError.value = ''
  if (scoreHome.value === '' || scoreAway.value === '' || scoreHomePoints.value === '' || scoreAwayPoints.value === '') {
    scoreError.value = 'Score and points are required.'
    return
  }
  const result = await manage.recordOutcome(
    viewingAsTeamStore.selectedTournamentId,
    scoreEvent.value.id,
    Number(scoreHome.value),
    Number(scoreAway.value),
    Number(scoreHomePoints.value),
    Number(scoreAwayPoints.value)
  )
  if (result.error) {
    scoreError.value = result.error.message || 'Could not save this score.'
    return
  }
  scoreEvent.value = null
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTournamentId, reload)
</script>
