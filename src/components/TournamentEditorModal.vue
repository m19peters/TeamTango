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
        <div v-if="resolvedKind === 'tournament'" class="space-y-3">
          <div v-if="genderChoices.length === 1">
            <p class="block text-sm font-medium mb-1">Gender</p>
            <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="tournament-gender-fixed">{{ genderLabel(genderChoices[0]) }}</p>
          </div>
          <div v-else>
            <label class="block text-sm font-medium mb-1" for="tournament-gender">Gender</label>
            <select id="tournament-gender" v-model="form.gender" class="input-field" required data-testid="tournament-gender">
              <option value="">Choose a gender</option>
              <option v-for="gender in genderChoices" :key="gender" :value="gender">{{ genderLabel(gender) }}</option>
            </select>
          </div>
          <div>
            <p class="block text-sm font-medium mb-1">Age groups</p>
            <p class="text-xs text-gray-500 mb-2">Choose the age groups this tournament wants to attract. Divisions are created later.</p>
            <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1" data-testid="tournament-age-groups">
              <label v-for="age in ageOptions" :key="age" class="flex items-center gap-2 text-sm">
                <input v-model="form.ageGroups" type="checkbox" :value="age" />
                {{ age }}
              </label>
            </div>
          </div>
          <div>
            <p class="block text-sm font-medium mb-1">Skill levels</p>
            <p class="text-xs text-gray-500 mb-2">Choose the skill levels this tournament wants to attract.</p>
            <div class="max-h-36 overflow-y-auto rounded-lg border border-gray-200 dark:border-slate-600 p-2 grid grid-cols-2 gap-1" data-testid="tournament-skill-levels">
              <label v-for="level in levelOptions" :key="level" class="flex items-center gap-2 text-sm">
                <input v-model="form.skillLevels" type="checkbox" :value="level" />
                {{ level }}
              </label>
            </div>
          </div>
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
        <div v-if="canSetPayments" class="space-y-3" data-testid="tournament-payment-setup">
          <div>
            <label class="block text-sm font-medium mb-1" for="tournament-deposit">Deposit amount</label>
            <input id="tournament-deposit" v-model="form.depositAmount" class="input-field" type="number" min="0" step="0.01" inputmode="decimal" data-testid="tournament-deposit" />
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="tournament-full-amount">Full amount</label>
            <input id="tournament-full-amount" v-model="form.fullAmount" class="input-field" type="number" min="0" step="0.01" inputmode="decimal" data-testid="tournament-full-amount" />
          </div>
          <div>
            <label class="block text-sm font-medium mb-1" for="tournament-balance-due">Date the full amount is due</label>
            <input id="tournament-balance-due" v-model="form.balanceDueDate" class="input-field" type="date" data-testid="tournament-balance-due" />
          </div>
          <p class="text-xs text-gray-500 dark:text-gray-400">A confirmed team pays the deposit first, then the rest by that date. Leave the amounts blank if the tournament is free.</p>
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="tournament-details">Details</label>
          <textarea id="tournament-details" v-model="form.details" class="input-field" rows="3"></textarea>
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
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { getSportAgeGroups, getSportLevels, withCurrentValue } from '../data/sportOptions.js'
import { isTraining } from '../utils/eventKind.js'
import { defaultTournamentGender, genderLabel, tournamentGenderChoices } from '../data/teamGender.js'
import Breadcrumbs from './Breadcrumbs.vue'
import { isTournamentDirector, saveTournamentPaymentSetup } from '../services/assignmentPayments.js'
import { useNotificationStore } from '../stores/notifications.js'

const props = defineProps({
  tournament: { type: Object, default: null },
  eventKind: { type: String, default: 'tournament' },
  backLabel: { type: String, default: 'Tournaments' }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const tournamentStore = useTournamentStore()
const notificationStore = useNotificationStore()
const saving = ref(false)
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
  eventKind: 'tournament',
  ageGroups: [],
  skillLevels: [],
  gender: '',
  depositAmount: '',
  fullAmount: '',
  balanceDueDate: ''
})
const canSetPayments = ref(!props.tournament && props.eventKind !== 'training')
const sportName = computed(() => teamStore.sports.find(sport => sport.id === form.sportId)?.name || '')
const ageOptions = computed(() => form.ageGroups.reduce((options, age) => withCurrentValue(options, age), getSportAgeGroups(sportName.value)))
const levelOptions = computed(() => form.skillLevels.reduce((options, level) => withCurrentValue(options, level), getSportLevels(sportName.value)))
const genderChoices = computed(() => tournamentGenderChoices(sportName.value))
const save = async () => {
  saving.value = true
  form.eventKind = resolvedKind.value
  if (resolvedKind.value === 'tournament' && genderChoices.value.length === 1) form.gender = genderChoices.value[0]
  const result = await tournamentStore.saveTournament(form, props.tournament?.id || null)
  if (!result.error && canSetPayments.value && result.data?.id) {
    try {
      await saveTournamentPaymentSetup(result.data.id, {
        depositAmount: form.depositAmount,
        fullAmount: form.fullAmount,
        balanceDueDate: form.balanceDueDate
      })
    } catch (error) {
      saving.value = false
      notificationStore.error('Could Not Save Tournament Payments', error.message)
      return
    }
  }
  saving.value = false
  if (!result.error) emit('saved', result.data)
}

onMounted(async () => {
  form.eventKind = resolvedKind.value
  if (!teamStore.sports.length) await teamStore.loadSports()
  canSetPayments.value = resolvedKind.value === 'tournament' && (!props.tournament || await isTournamentDirector(props.tournament.id))
  if (!props.tournament) return
  form.depositAmount = props.tournament.deposit_amount ?? ''
  form.fullAmount = props.tournament.full_amount ?? ''
  form.balanceDueDate = props.tournament.balance_due_date || ''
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
  form.ageGroups = [...(props.tournament.age_groups || [])]
  form.skillLevels = [...(props.tournament.skill_levels || [])]
  form.gender = props.tournament.gender || ''
})

watch(() => form.sportId, (next, previous) => {
  if (!previous || next === previous) return
  const ages = getSportAgeGroups(sportName.value)
  const levels = getSportLevels(sportName.value)
  form.ageGroups = form.ageGroups.filter(age => ages.includes(age))
  form.skillLevels = form.skillLevels.filter(level => levels.includes(level))
  const choices = tournamentGenderChoices(sportName.value)
  if (choices.length === 1) form.gender = choices[0]
  else if (!choices.includes(form.gender)) form.gender = defaultTournamentGender(sportName.value)
})
</script>
