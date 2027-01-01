<template>
  <div class="space-y-4" data-testid="public-tournament-page">
    <div v-if="loading" class="py-8 text-center text-sm text-gray-600 dark:text-gray-300">Loading {{ kindNoun }}...</div>
    <div v-else-if="errorMessage" class="py-8 text-center text-sm text-red-600">{{ errorMessage }}</div>
    <template v-else-if="tournament">
      <div class="card space-y-3">
        <div class="flex items-start gap-3 sm:gap-4">
          <div class="w-16 h-16 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
            <span>{{ tournament.name.charAt(0) }}</span>
          </div>
          <div class="min-w-0 flex-1 space-y-2">
            <div class="flex flex-col items-start gap-2 sm:flex-row sm:items-start sm:justify-between sm:gap-3">
              <h1 class="min-w-0 text-2xl font-bold text-gray-900 dark:text-gray-100 break-words">{{ tournament.name }}</h1>
              <div class="shrink-0" data-testid="public-tournament-page-follow">
                <FollowButton kind="tournament" :target-id="tournament.id" />
              </div>
            </div>
            <p class="text-sm text-gray-600 dark:text-gray-300" data-testid="public-tournament-page-kind">{{ kindLabel }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.sport?.name || 'Sport not set' }}</p>
            <p v-if="tournament.event_kind !== 'training' && genderLabel(tournament.gender)" class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(tournament.gender) }}</p>
            <p v-if="tournament.age_groups?.length" class="text-sm text-gray-600 dark:text-gray-300">Age groups: {{ tournament.age_groups.join(', ') }}</p>
            <p v-if="tournament.skill_levels?.length" class="text-sm text-gray-600 dark:text-gray-300">Skill levels: {{ tournament.skill_levels.join(', ') }}</p>
          </div>
        </div>
        <p v-if="tournament.city || tournament.state" class="text-sm">{{ [tournament.city, tournament.state].filter(Boolean).join(', ') }}</p>
        <p v-if="tournament.venue" class="text-sm">{{ tournament.venue }}</p>
        <p v-if="tournament.details" class="text-sm whitespace-pre-line break-words">{{ tournament.details }}</p>
        <p v-if="followerLabel" class="text-sm text-gray-700 dark:text-gray-200" data-testid="public-tournament-page-followers">{{ followerLabel }}</p>
        <p v-if="tournament.join_code" class="text-xs text-gray-400" data-testid="public-tournament-page-id">{{ kindLabel }} ID {{ tournament.join_code }}</p>
      </div>

      <div class="card" data-testid="public-tournament-page-schedule">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-3">{{ kindLabel }} dates</h2>
        <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ dateLabel }}</p>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ timingLabel }}</p>
      </div>

      <div class="card" data-testid="public-tournament-page-registration">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Registration</h2>
        <p class="text-sm text-gray-700 dark:text-gray-200 mt-2 whitespace-pre-line break-words">
          {{ tournament.registration || 'No registration details yet.' }}
        </p>
      </div>

      <TournamentInquire v-if="authStore.isAuthenticated && tournament.event_kind !== 'training'" :tournament-id="tournament.id" />

      <div class="card space-y-3" data-testid="public-tournament-page-posts">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Public posts</h2>
        <p v-if="!publicPosts.length" class="text-sm text-gray-600 dark:text-gray-300">No public posts yet.</p>
        <FeedThread
          v-for="post in publicPosts"
          :key="post.id"
          :post="post"
          :title="post.author_name"
          subtitle="Public"
          :can-interact="authStore.isAuthenticated"
          testid="public-tournament-post"
          @changed="feedStore.loadTournamentFeed(tournament.id)"
        />
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, provide, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { useFeedStore } from '../stores/feeds.js'
import { eventKindLabel } from '../utils/eventKind.js'
import { formatTournamentDateRange } from '../utils/tournamentDates.js'
import { genderLabel } from '../data/teamGender.js'
import FollowButton from './FollowButton.vue'
import FeedThread from './FeedThread.vue'
import TournamentInquire from './TournamentInquire.vue'

const PUBLIC_TOURNAMENT_SELECT = `
  id,
  name,
  sport_id,
  start_date,
  end_date,
  city,
  state,
  venue,
  registration,
  details,
  age_groups,
  skill_levels,
  gender,
  event_kind,
  join_code,
  sport:sports(*)
`

const props = defineProps({
  tournamentId: { type: String, required: true },
  eventKind: { type: String, default: 'tournament' }
})

const authStore = useAuthStore()
const followStore = useFollowStore()
const feedStore = useFeedStore()
provide('feedTeamLinkContext', {
  pageTeamId: null,
  backLabel: 'Tournament',
  ancestors: []
})

const loading = ref(true)
const errorMessage = ref('')
const tournament = ref(null)

const kindLabel = computed(() => eventKindLabel(tournament.value || { event_kind: props.eventKind }))
const kindNoun = computed(() => kindLabel.value.toLowerCase())

const publicPosts = computed(() => feedStore.tournamentPosts.filter(post =>
  post.owner_id === props.tournamentId && post.is_public === true
))

const dateLabel = computed(() => {
  const { start_date: start, end_date: end } = tournament.value || {}
  return formatTournamentDateRange(start, end)
})

const timingLabel = computed(() => {
  const now = new Date()
  const day = [now.getFullYear(), now.getMonth() + 1, now.getDate()].map(part => String(part).padStart(2, '0')).join('-')
  const { start_date: start, end_date: end } = tournament.value || {}
  if (end < day) return 'Ended'
  if (start > day) return 'Upcoming'
  return 'Happening now'
})

const followerLabel = computed(() => {
  const count = followStore.followerCount('tournament', props.tournamentId)
  if (count == null) return ''
  return count === 1 ? '1 follower' : `${count} followers`
})

const loadTournamentPage = async (tournamentId) => {
  loading.value = true
  errorMessage.value = ''
  tournament.value = null

  try {
    if (authStore.isAuthenticated) await followStore.loadFollows()

    const [{ data: row, error }] = await Promise.all([
      supabase.from('tournaments').select(PUBLIC_TOURNAMENT_SELECT).eq('id', tournamentId).maybeSingle(),
      followStore.loadFollowCounts('tournament', [tournamentId]),
      authStore.isAuthenticated ? feedStore.loadTournamentFeed(tournamentId) : Promise.resolve()
    ])
    if (tournamentId !== props.tournamentId) return
    if (error) throw error
    if (!row) {
      errorMessage.value = `${kindLabel.value} not found.`
      return
    }
    tournament.value = row
  } catch (error) {
    console.error('Error loading public tournament page:', error)
    errorMessage.value = `Could not load this ${kindNoun.value}.`
  } finally {
    if (tournamentId === props.tournamentId) loading.value = false
  }
}

watch(() => props.tournamentId, loadTournamentPage, { immediate: true })
</script>
