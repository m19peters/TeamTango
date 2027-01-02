<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 z-[9990] flex items-center justify-center p-4 bg-black/40"
      data-testid="following-modal"
      :inert="Boolean(selected)"
      @click.self="close"
    >
      <div
        class="bg-white dark:bg-slate-800 rounded-xl max-w-md w-full max-h-[90dvh] shadow-xl flex flex-col overflow-hidden"
        role="dialog"
        aria-modal="true"
        aria-labelledby="following-title"
      >
        <div class="shrink-0 px-6 pt-5 pb-3 space-y-3">
          <Breadcrumbs
            :parents="[{ label: backLabel, onClick: close }]"
            current="Following"
            testid="following-breadcrumb"
            back-testid="following-back"
          />
          <h3 id="following-title" class="text-lg font-semibold text-gray-900 dark:text-gray-100">Following</h3>
          <div v-if="items.length" class="space-y-2">
            <label for="following-search" class="block text-sm font-medium text-gray-700 dark:text-gray-300">Teams, tournaments, and trainings</label>
            <input
              id="following-search"
              v-model="search"
              type="search"
              class="input-field"
              placeholder="Search by name, type, or sport"
              aria-label="Search teams, tournaments, and trainings"
              data-testid="following-search"
            />
          </div>
        </div>

        <div class="flex-1 min-h-0 overflow-y-auto overscroll-contain px-6 pb-3 space-y-2" data-testid="following-list">
          <p v-if="loading" class="text-sm text-gray-500">Loading who you follow...</p>
          <p v-else-if="errorMessage" class="text-sm text-red-600">{{ errorMessage }}</p>
          <template v-else>
            <button
              v-for="item in filteredItems"
              :key="item.key"
              type="button"
              class="flex w-full items-center gap-3 rounded-lg border border-gray-200 dark:border-slate-600 p-3 text-left hover:bg-gray-50 dark:hover:bg-slate-700"
              data-testid="following-item"
              :data-kind="item.kind"
              @click="selected = item"
            >
              <span class="w-10 h-10 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0" aria-hidden="true">
                <img v-if="item.logoUrl" :src="item.logoUrl" alt="" class="w-full h-full object-cover" />
                <span v-else>{{ item.name.charAt(0).toUpperCase() }}</span>
              </span>
              <span class="min-w-0">
                <span class="block font-medium text-primary-700 dark:text-primary-300 break-words">{{ item.name }}</span>
                <span class="block text-sm text-gray-500 dark:text-gray-400">{{ item.label }}</span>
              </span>
            </button>
            <p v-if="!items.length" class="text-sm text-gray-500" data-testid="following-empty">You are not following any teams, tournaments, or trainings yet.</p>
            <p v-else-if="!filteredItems.length" class="text-sm text-gray-500" data-testid="following-no-match">No teams, tournaments, or trainings match your search.</p>
          </template>
        </div>

        <div class="shrink-0 px-6 pt-2 pb-5">
          <button type="button" class="btn btn-secondary w-full" data-testid="following-close" @click="close">Close</button>
        </div>
      </div>
    </div>
  </Teleport>

  <PublicTeamPageModal
    v-if="selected?.kind === 'team'"
    :team-id="selected.id"
    :team-name="selected.name"
    back-label="Following"
    :ancestors="[{ label: backLabel, onClick: close }]"
    @close="selected = null"
  />
  <PublicTrainingPageModal
    v-else-if="selected?.kind === 'training'"
    :training-id="selected.id"
    :training-name="selected.name"
    back-label="Following"
    :ancestors="[{ label: backLabel, onClick: close }]"
    @close="selected = null"
  />
  <PublicTournamentPageModal
    v-else-if="selected"
    :tournament-id="selected.id"
    :tournament-name="selected.name"
    :event-kind="selected.kind"
    back-label="Following"
    :ancestors="[{ label: backLabel, onClick: close }]"
    @close="selected = null"
  />
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useFollowStore } from '../stores/follows.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { genderLabel } from '../data/teamGender.js'
import { eventKindLabel, isTraining } from '../utils/eventKind.js'
import Breadcrumbs from './Breadcrumbs.vue'
import PublicTeamPageModal from './PublicTeamPageModal.vue'
import PublicTournamentPageModal from './PublicTournamentPageModal.vue'
import PublicTrainingPageModal from './PublicTrainingPageModal.vue'

defineProps({
  backLabel: { type: String, default: 'Feed' }
})
const emit = defineEmits(['close'])

const followStore = useFollowStore()
const loaded = ref([])
const loading = ref(true)
const errorMessage = ref('')
const search = ref('')
const selected = ref(null)

// Unfollowing from an opened page drops that item from this list.
const items = computed(() => loaded.value.filter(item => followStore.isFollowing(item.targetKind, item.id)))

const filteredItems = computed(() => {
  const query = search.value.trim().toLowerCase()
  if (!query) return items.value
  return items.value.filter(item => `${item.name} ${item.label}`.toLowerCase().includes(query))
})

const location = (row) => [row.city, row.state].filter(Boolean).join(', ')

const teamItem = (team) => ({
  key: `team:${team.id}`,
  id: team.id,
  kind: 'team',
  targetKind: 'team',
  name: team.name || 'Team',
  logoUrl: team.logo_url,
  label: ['Team', team.sport?.name, team.age_group, genderLabel(team.gender), seasonLabel(team), location(team)].filter(Boolean).join(', ')
})

const trainingItem = (training) => ({
  key: `training:${training.id}`,
  id: training.id,
  kind: 'training',
  targetKind: 'training',
  name: training.name || 'Training',
  logoUrl: training.logo_url,
  label: ['Training', training.sport?.name].filter(Boolean).join(', ')
})

const tournamentItem = (tournament) => ({
  key: `tournament:${tournament.id}`,
  id: tournament.id,
  kind: isTraining(tournament) ? 'training' : 'tournament',
  targetKind: 'tournament',
  name: tournament.name || eventKindLabel(tournament),
  logoUrl: null,
  label: [eventKindLabel(tournament), tournament.sport?.name, tournament.start_date, location(tournament)].filter(Boolean).join(', ')
})

const loadRows = async (table, columns, ids) => {
  const chunks = []
  for (let index = 0; index < ids.length; index += 100) chunks.push(ids.slice(index, index + 100))
  const results = await Promise.all(chunks.map(chunk => supabase.from(table).select(columns).in('id', chunk)))
  return results.flatMap(({ data, error }) => {
    if (error) throw error
    return data || []
  })
}

const load = async () => {
  loading.value = true
  errorMessage.value = ''
  try {
    const result = await followStore.loadFollows()
    if (result?.error) throw result.error
    // Own assignments are stored as follows for the Feed, but are not outside follows.
    const outside = followStore.follows.filter(row => !row.is_assignment && !followStore.belongsTo(row.target_kind, row.target_id))
    const idsFor = (kind) => outside.filter(row => row.target_kind === kind).map(row => row.target_id)
    const [teams, tournaments, trainings] = await Promise.all([
      loadRows('teams', 'id, name, logo_url, age_group, gender, season, season_year, city, state, sport:sports(name)', idsFor('team')),
      loadRows('tournaments', 'id, name, event_kind, start_date, city, state, sport:sports(name)', idsFor('tournament')),
      loadRows('trainings', 'id, name, logo_url, sport:sports(name)', idsFor('training'))
    ])
    loaded.value = [...teams.map(teamItem), ...tournaments.map(tournamentItem), ...trainings.map(trainingItem)]
      .sort((a, b) => a.name.localeCompare(b.name))
  } catch (error) {
    console.error('Error loading following list:', error)
    errorMessage.value = 'Could not load who you follow.'
  } finally {
    loading.value = false
  }
}

const close = () => emit('close')

const onKeydown = (event) => {
  if (event.key === 'Escape' && !selected.value) close()
}

onMounted(() => {
  window.addEventListener('keydown', onKeydown)
  load()
})
onUnmounted(() => window.removeEventListener('keydown', onKeydown))
</script>
