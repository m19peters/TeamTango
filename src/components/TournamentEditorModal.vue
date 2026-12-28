<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[85vh] overflow-y-auto shadow-2xl p-6">
      <Breadcrumbs
        class="mb-3"
        :parents="[{ label: backLabel, onClick: () => $emit('close') }]"
        :current="heading"
        testid="modal-breadcrumbs"
      />
      <div class="flex items-center justify-between mb-6">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ heading }}</h3>
        <button type="button" class="text-gray-400" @click="$emit('close')">Close</button>
      </div>
      <form class="space-y-4" @submit.prevent="save">
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-name">{{ kindTitle }} name</label>
          <input id="tournament-name" v-model="form.name" class="input-field" required maxlength="120" />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-sport">Sport</label>
          <select id="tournament-sport" v-model="form.sportId" class="input-field">
            <option value="">Choose a sport</option>
            <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
          </select>
        </div>
        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block text-sm font-medium mb-1" for="tournament-start">Start date</label>
            <input id="tournament-start" v-model="form.startDate" type="date" required class="input-field" />
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="tournament-end">End date</label>
            <input id="tournament-end" v-model="form.endDate" type="date" required class="input-field" />
          </div>
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-city">City</label>
          <input id="tournament-city" v-model="form.city" class="input-field" />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-state">State</label>
          <input id="tournament-state" v-model="form.state" class="input-field" />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-venue">Venue</label>
          <input id="tournament-venue" v-model="form.venue" class="input-field" />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-registration">Registration</label>
          <textarea id="tournament-registration" v-model="form.registration" class="input-field" rows="2"></textarea>
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-details">Details</label>
          <textarea id="tournament-details" v-model="form.details" class="input-field" rows="3"></textarea>
        </div>
        <div v-if="resolvedKind === 'tournament'" class="space-y-2" data-testid="tournament-editor-divisions">
          <p class="text-sm font-medium">Divisions</p>
          <p class="text-xs text-gray-500">Registration stays closed until at least one division exists. One age and level can be split into named divisions such as Blue and Red.</p>
          <div v-for="division in divisions" :key="division.id || division.key" class="flex items-center justify-between gap-2 text-sm">
            <span>{{ divisionLabel(division) }}</span>
            <button type="button" class="text-xs text-red-700" @click="removeDraftDivision(division)">Remove</button>
          </div>
          <div class="grid grid-cols-2 gap-2">
            <select v-model="divisionDraft.ageGroup" class="input-field" :disabled="!sportName">
              <option value="">Age group</option>
              <option v-for="age in ageOptions" :key="age" :value="age">{{ age }}</option>
            </select>
            <select v-model="divisionDraft.skillLevel" class="input-field" :disabled="!sportName">
              <option value="">Level</option>
              <option v-for="level in levelOptions" :key="level" :value="level">{{ level }}</option>
            </select>
          </div>
          <button type="button" class="btn btn-secondary text-sm" :disabled="!divisionDraft.ageGroup || !divisionDraft.skillLevel" @click="addDraftDivision">Add division</button>
          <div class="flex gap-2">
            <input v-model="splitDraft" class="input-field" placeholder="Split names, e.g. Blue, Red" />
            <button type="button" class="btn btn-secondary text-sm" :disabled="!divisions.length" @click="splitLastDivision">Split last</button>
          </div>
        </div>
        <label class="flex items-center gap-2 text-sm"><input v-model="form.published" type="checkbox" /> Publish this {{ kindNoun }}</label>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1" :disabled="saving">{{ saving ? 'Saving...' : `Save ${kindNoun}` }}</button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { isTraining } from '../utils/eventKind.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import { divisionLabel, useTournamentManageStore } from '../stores/tournamentManage.js'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  tournament: { type: Object, default: null },
  eventKind: { type: String, default: 'tournament' },
  backLabel: { type: String, default: 'Teams' }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const manage = useTournamentManageStore()
const saving = ref(false)
const divisions = ref([])
const divisionDraft = reactive({ ageGroup: '', skillLevel: '' })
const splitDraft = ref('Blue, Red')
const resolvedKind = computed(() => (isTraining(props.tournament) || props.eventKind === 'training' ? 'training' : 'tournament'))
const kindNoun = computed(() => resolvedKind.value)
const heading = computed(() => (props.tournament ? `Edit ${kindNoun.value}` : `Add ${kindNoun.value}`))
const kindTitle = computed(() => (resolvedKind.value === 'training' ? 'Training' : 'Tournament'))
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
  published: true,
  eventKind: 'tournament'
})
const sportName = computed(() => teamStore.sports.find(sport => sport.id === form.sportId)?.name || '')
const ageOptions = computed(() => getSportAgeGroups(sportName.value))
const levelOptions = computed(() => getSportLevels(sportName.value))

const addDraftDivision = () => {
  const exists = divisions.value.some(row => row.age_group === divisionDraft.ageGroup && row.skill_level === divisionDraft.skillLevel && !row.division_name)
  if (exists) return
  divisions.value.push({
    key: `${divisionDraft.ageGroup}-${divisionDraft.skillLevel}-${Date.now()}`,
    age_group: divisionDraft.ageGroup,
    skill_level: divisionDraft.skillLevel,
    division_name: ''
  })
}

const removeDraftDivision = (division) => {
  divisions.value = divisions.value.filter(row => row !== division)
}

const splitLastDivision = () => {
  const names = splitDraft.value.split(',').map(part => part.trim()).filter(Boolean)
  if (names.length < 2 || !divisions.value.length) return
  const last = divisions.value[divisions.value.length - 1]
  divisions.value = divisions.value.filter(row => row !== last)
  for (const name of names) {
    divisions.value.push({
      key: `${last.age_group}-${last.skill_level}-${name}`,
      age_group: last.age_group,
      skill_level: last.skill_level,
      division_name: name
    })
  }
}

const persistDivisions = async (tournamentId) => {
  if (resolvedKind.value !== 'tournament' || !tournamentId) return
  const existing = await manage.loadDivisions(tournamentId)
  const existingKeys = new Set(existing.map(row => `${row.age_group}|${row.skill_level}|${row.division_name || ''}`))
  const draftKeys = new Set(divisions.value.map(row => `${row.age_group}|${row.skill_level}|${row.division_name || ''}`))
  for (const row of existing) {
    const key = `${row.age_group}|${row.skill_level}|${row.division_name || ''}`
    if (!draftKeys.has(key)) await manage.removeDivision(tournamentId, row.id)
  }
  for (const row of divisions.value) {
    const key = `${row.age_group}|${row.skill_level}|${row.division_name || ''}`
    if (!existingKeys.has(key)) {
      await manage.addDivision(tournamentId, {
        ageGroup: row.age_group,
        skillLevel: row.skill_level,
        divisionName: row.division_name || ''
      })
    }
  }
}

const save = async () => {
  saving.value = true
  form.eventKind = resolvedKind.value
  const result = await tournamentStore.saveTournament(form, props.tournament?.id || null)
  if (!result.error) await persistDivisions(result.data.id)
  saving.value = false
  if (!result.error) emit('saved', result.data)
}

onMounted(async () => {
  form.eventKind = resolvedKind.value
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
  if (resolvedKind.value === 'tournament') {
    divisions.value = await manage.loadDivisions(props.tournament.id)
  }
})
</script>
