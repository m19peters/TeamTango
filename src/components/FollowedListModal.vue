<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[9990] p-4"
      data-testid="followed-list-modal"
      @click.self="close"
    >
      <div
        class="bg-white dark:bg-slate-800 rounded-2xl max-w-lg w-full max-h-[90vh] overflow-hidden shadow-2xl flex flex-col"
        role="dialog"
        aria-modal="true"
        aria-labelledby="followed-list-title"
      >
        <div class="px-4 pt-4 pb-3 border-b border-gray-200 dark:border-slate-700 space-y-3">
          <nav class="text-sm" aria-label="Breadcrumb" data-testid="followed-breadcrumb">
            <button
              type="button"
              class="text-primary-700 dark:text-primary-300 hover:underline"
              data-testid="followed-back-home"
              @click="close"
            >
              Team home
            </button>
            <span class="text-gray-400 px-1">/</span>
            <span class="text-gray-700 dark:text-gray-200">View followed</span>
          </nav>
          <div class="flex items-start justify-between gap-3">
            <h2 id="followed-list-title" class="text-lg font-semibold text-gray-900 dark:text-gray-100">View followed</h2>
            <button
              type="button"
              class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300"
              aria-label="Close followed list"
              data-testid="followed-list-close"
              @click="close"
            >
              <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          </div>
          <label class="block text-sm font-medium text-gray-700 dark:text-gray-300" for="followed-search">Search followed</label>
          <input
            id="followed-search"
            v-model="query"
            type="search"
            class="input-field"
            placeholder="Filter by name"
            data-testid="followed-search"
          />
        </div>

        <div class="flex-1 overflow-y-auto p-4 space-y-2">
          <p v-if="loading" class="text-sm text-gray-500">Loading followed...</p>
          <p v-else-if="errorMessage" class="text-sm text-red-600">{{ errorMessage }}</p>
          <p v-else-if="!filteredItems.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="followed-empty">
            {{ items.length ? 'No followed teams or tournaments match that search.' : 'You are not following any teams or tournaments yet.' }}
          </p>
          <button
            v-for="item in filteredItems"
            :key="`${item.kind}-${item.id}`"
            type="button"
            class="w-full flex items-center gap-3 rounded-lg border border-gray-200 dark:border-slate-600 p-3 text-left hover:bg-gray-50 dark:hover:bg-slate-700"
            :data-testid="`followed-item-${item.kind}`"
            :data-followed-name="item.name"
            @click="openItem(item)"
          >
            <UserAvatar :src="item.pictureUrl" :name="item.name" />
            <div class="min-w-0">
              <p class="font-medium text-gray-900 dark:text-gray-100 truncate">{{ item.name }}</p>
              <p class="text-xs text-gray-500 dark:text-gray-400">{{ item.detail }}</p>
            </div>
          </button>
        </div>
      </div>
    </div>

    <PublicTeamPageModal
      v-if="selectedTeam"
      :team-id="selectedTeam.id"
      :team-name="selectedTeam.name"
      @close="selectedTeam = null"
    />
  </Teleport>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { eventKindLabel } from '../utils/eventKind.js'
import UserAvatar from './UserAvatar.vue'
import PublicTeamPageModal from './PublicTeamPageModal.vue'

const emit = defineEmits(['close'])

const authStore = useAuthStore()
const query = ref('')
const loading = ref(true)
const errorMessage = ref('')
const items = ref([])
const selectedTeam = ref(null)

const filteredItems = computed(() => {
  const needle = query.value.trim().toLowerCase()
  if (!needle) return items.value
  return items.value.filter(item => item.name.toLowerCase().includes(needle))
})

const close = () => emit('close')

const openItem = (item) => {
  if (item.kind === 'team') selectedTeam.value = item
}

const loadFollowed = async () => {
  loading.value = true
  errorMessage.value = ''
  items.value = []
  if (!authStore.user?.id) {
    loading.value = false
    return
  }

  const { data: followRows, error: followError } = await supabase
    .from('follows')
    .select('target_kind, target_id, created_at, is_assignment')
    .eq('user_id', authStore.user.id)
    .eq('is_assignment', false)
    .order('created_at', { ascending: false })

  if (followError) {
    errorMessage.value = followError.message
    loading.value = false
    return
  }

  const teamIds = [...new Set((followRows || []).filter(row => row.target_kind === 'team').map(row => row.target_id))]
  const tournamentIds = [...new Set((followRows || []).filter(row => row.target_kind === 'tournament').map(row => row.target_id))]

  const teamsById = {}
  const tournamentsById = {}

  if (teamIds.length) {
    const { data, error } = await supabase
      .from('teams')
      .select('id, name, logo_url, age_group, skill_level, season, season_year')
      .in('id', teamIds)
    if (error) {
      errorMessage.value = error.message
      loading.value = false
      return
    }
    for (const team of data || []) teamsById[team.id] = team
  }

  if (tournamentIds.length) {
    const { data, error } = await supabase
      .from('tournaments')
      .select('id, name, event_kind, city, state')
      .in('id', tournamentIds)
    if (error) {
      errorMessage.value = error.message
      loading.value = false
      return
    }
    for (const tournament of data || []) tournamentsById[tournament.id] = tournament
  }

  const next = []
  for (const row of followRows || []) {
    if (row.target_kind === 'team' && teamsById[row.target_id]) {
      const team = teamsById[row.target_id]
      next.push({
        kind: 'team',
        id: team.id,
        name: team.name,
        pictureUrl: team.logo_url || '',
        detail: ['Team', seasonLabel(team), team.age_group, team.skill_level].filter(Boolean).join(', ')
      })
    }
    if (row.target_kind === 'tournament' && tournamentsById[row.target_id]) {
      const tournament = tournamentsById[row.target_id]
      next.push({
        kind: 'tournament',
        id: tournament.id,
        name: tournament.name,
        pictureUrl: '',
        detail: [eventKindLabel(tournament), tournament.city, tournament.state].filter(Boolean).join(', ')
      })
    }
  }
  items.value = next
  loading.value = false
}

const onKeydown = (event) => {
  if (event.key === 'Escape' && !selectedTeam.value) close()
}

onMounted(() => {
  document.body.style.overflow = 'hidden'
  window.addEventListener('keydown', onKeydown)
  loadFollowed()
})

onUnmounted(() => {
  document.body.style.overflow = document.documentElement.classList.contains('signed-in-shell') ? 'hidden' : ''
  window.removeEventListener('keydown', onKeydown)
})
</script>
