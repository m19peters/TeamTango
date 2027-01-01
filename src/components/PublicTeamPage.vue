<template>
  <div class="space-y-4" data-testid="public-team-page">
    <div v-if="loading" class="py-8 text-center text-sm text-gray-600 dark:text-gray-300">Loading team...</div>
    <div v-else-if="errorMessage" class="py-8 text-center text-sm text-red-600">{{ errorMessage }}</div>
    <template v-else-if="team">
      <div class="card space-y-3">
        <div class="flex items-start gap-3 sm:gap-4">
          <div class="w-16 h-16 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
            <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover" />
            <span v-else>{{ team.name.charAt(0) }}</span>
          </div>
          <div class="min-w-0 flex-1 space-y-2">
            <div class="flex flex-col items-start gap-2 sm:flex-row sm:items-start sm:justify-between sm:gap-3">
              <h1 class="min-w-0 text-2xl font-bold text-gray-900 dark:text-gray-100 break-words">{{ team.name }}</h1>
              <div class="shrink-0" data-testid="public-team-page-follow">
                <FollowButton kind="team" :target-id="team.id" />
              </div>
            </div>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.sport?.name }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.age_group }}</p>
            <p v-if="genderLabel(team.gender)" class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(team.gender) }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.skill_level }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ seasonLabel(team) }}</p>
            <p v-if="ratingLabel" class="text-sm text-gray-600 dark:text-gray-300" data-testid="public-team-page-rating">{{ ratingLabel }}</p>
          </div>
        </div>
        <p v-if="team.city || team.state" class="text-sm">{{ [team.city, team.state].filter(Boolean).join(', ') }}</p>
        <p v-if="team.home_venue" class="text-sm">{{ team.home_venue }}</p>
        <p v-if="team.description" class="text-sm">{{ team.description }}</p>
        <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="public-team-page-ranking">
          <span data-testid="public-team-page-rank">{{ teamRankLabel }}</span>
        </p>
        <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="public-team-page-followers">{{ teamFollowerLabel }}</p>
        <p v-if="team.join_code" class="text-xs text-gray-400" data-testid="public-team-page-id">Team ID {{ team.join_code }}</p>
      </div>

      <div class="card">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Public message</h2>
        <p class="text-sm text-gray-700 dark:text-gray-200 mt-2" data-testid="public-team-page-message">
          {{ publicMessage || 'No public message yet.' }}
        </p>
      </div>

      <div class="card space-y-3" data-testid="public-team-page-posts">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Public posts</h2>
        <p v-if="!publicPosts.length" class="text-sm text-gray-600 dark:text-gray-300">No public posts yet.</p>
        <FeedThread
          v-for="post in publicPosts"
          :key="post.id"
          :post="post"
          :title="outcomePostTitle(post, post.author_name)"
          :subtitle="outcomePostSubtitle(post, 'Public')"
          :show-avatar="Boolean(post.author_id)"
          :avatar-src="post.author_avatar_url || ''"
          :avatar-name="post.author_id ? post.author_name : ''"
          :can-interact="authStore.isAuthenticated"
          testid="public-team-post"
          @changed="feedStore.loadPublicPosts(team.id)"
        />
      </div>

      <div class="card" data-testid="public-team-page-schedule">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-3">Game schedule</h2>
        <div v-if="scheduleGames.length" class="space-y-3">
          <div v-for="game in scheduleGames" :key="game.id">
            <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ formatCalendarDate(game.date) }} {{ formatClockTime(game.time) }}</p>
            <p class="text-sm font-medium">{{ game.opponent_name }}{{ game.home_or_away ? ` · ${game.home_or_away === 'away' ? 'Away' : 'Home'}` : '' }}</p>
            <p v-if="game.location" class="text-sm text-gray-600 dark:text-gray-300">{{ game.location }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ outcomeLabel(game) }}</p>
          </div>
        </div>
        <p v-else class="text-sm text-gray-600 dark:text-gray-300">No games scheduled.</p>
      </div>

      <div class="card" data-testid="public-team-page-availability">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-3">Availability</h2>
        <div v-if="upcomingAvailability.length" class="space-y-3">
          <div v-for="slot in upcomingAvailability" :key="slot.id">
            <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ formatCalendarDate(slot.date) }} {{ availabilityTime(slot) }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ availabilityLabel(slot) }}</p>
          </div>
        </div>
        <p v-else class="text-sm text-gray-600 dark:text-gray-300">No upcoming availability.</p>
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, provide, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { teamRatingLabel } from '../data/teamRating.js'
import { genderLabel } from '../data/teamGender.js'
import FollowButton from './FollowButton.vue'
import FeedThread from './FeedThread.vue'
import { useFeedStore } from '../stores/feeds.js'
import { outcomePostSubtitle, outcomePostTitle } from '../utils/feedOutcome.js'
import { formatClockTime } from '../utils/clockTime.js'
import { formatCalendarDate } from '../utils/calendarDate.js'
import { resolveRecentGameResult } from '../utils/gameResult.js'

const PUBLIC_TEAM_SELECT = `
  id,
  name,
  sport_id,
  age_group,
  gender,
  skill_level,
  city,
  state,
  home_venue,
  description,
  logo_url,
  season,
  season_year,
  rating,
  join_code,
  follower_count,
  follower_rank,
  public_message,
  sport:sports(*)
`

const props = defineProps({
  teamId: { type: String, required: true }
})

const authStore = useAuthStore()
const followStore = useFollowStore()
const feedStore = useFeedStore()
const publicPosts = computed(() => feedStore.publicPosts)
provide('feedTeamLinkContext', {
  pageTeamId: props.teamId,
  backLabel: 'Team page',
  ancestors: []
})

const loading = ref(true)
const errorMessage = ref('')
const team = ref(null)
const publicMessage = ref('')
const games = ref([])
const availability = ref([])
const opponentSidesByGameId = ref({})
const opponentStatusById = ref({})

const ratingLabel = computed(() => teamRatingLabel(team.value?.rating))

const today = () => new Date().toISOString().slice(0, 10)

const scheduleGames = computed(() => {
  return [...games.value]
    .filter(game => game.event_type === 'game')
    .sort((a, b) => `${b.date}${b.time || ''}`.localeCompare(`${a.date}${a.time || ''}`))
})

const upcomingAvailability = computed(() => {
  const day = today()
  return [...availability.value]
    .filter(slot => slot.date >= day && (slot.type === 'available' || slot.type === 'travel'))
    .sort((a, b) => `${a.date}${a.time || ''}`.localeCompare(`${b.date}${b.time || ''}`))
})

const teamRankLabel = computed(() => {
  const rank = team.value?.follower_rank
  return rank ? `Rank ${rank}` : 'Not ranked'
})

const teamFollowerLabel = computed(() => {
  const count = Number(team.value?.follower_count) || 0
  return count === 1 ? '1 follower' : `${count} followers`
})

const outcomeLabel = (game) => {
  const opponentSide = game.game_id ? opponentSidesByGameId.value[game.game_id] : null
  const opponentStatus = game.opponent_team_id ? opponentStatusById.value[game.opponent_team_id] : null
  const resolved = resolveRecentGameResult(game, opponentSide, opponentStatus)
  if (!resolved.outcome && resolved.teamScore == null && resolved.opponentScore == null) {
    return game.date >= today() ? 'Upcoming' : 'No outcome yet'
  }
  const labels = { win: 'Win', loss: 'Loss', tie: 'Tie' }
  const outcome = labels[resolved.outcome] || ''
  const score = resolved.teamScore != null && resolved.opponentScore != null
    ? `${resolved.teamScore}-${resolved.opponentScore}`
    : ''
  const text = [outcome, score].filter(Boolean).join(' ')
  if (resolved.disputed) return text ? `${text} · Disputed` : 'Disputed'
  if (resolved.unofficial) return text ? `Unofficial: ${text}` : 'Unofficial result'
  return text || 'No outcome yet'
}

const loadOpponentResults = async (teamId, gameRows) => {
  opponentSidesByGameId.value = {}
  opponentStatusById.value = {}
  const gameIds = [...new Set((gameRows || []).map(game => game.game_id).filter(Boolean))]
  const opponentIds = [...new Set((gameRows || []).map(game => game.opponent_team_id).filter(Boolean))]
  if (!teamId) return

  if (gameIds.length) {
    const { data, error } = await supabase
      .from('team_games')
      .select('team_id, game_id, outcome, team_score, opponent_score')
      .in('game_id', gameIds)
      .neq('team_id', teamId)
    if (error) {
      console.error('Error loading opponent game results:', error)
    } else {
      const sides = {}
      for (const side of data || []) {
        if (side.game_id && !sides[side.game_id]) sides[side.game_id] = side
      }
      opponentSidesByGameId.value = sides
    }
  }

  if (opponentIds.length) {
    const { data, error } = await supabase
      .from('teams')
      .select('id, listing_status')
      .in('id', opponentIds)
    if (error) {
      console.error('Error loading opponent listing status:', error)
    } else {
      const statuses = {}
      for (const row of data || []) statuses[row.id] = row.listing_status
      opponentStatusById.value = statuses
    }
  }
}

const availabilityLabel = (slot) => {
  if (slot.type === 'travel') return 'Available to Travel'
  return 'Available to Host'
}

const availabilityTime = (slot) => {
  if (slot.all_day || !slot.time) return slot.all_day ? 'All day' : ''
  return formatClockTime(slot.time)
}

const refreshRanking = async () => {
  if (!team.value?.id) return
  const { data, error } = await supabase
    .from('teams')
    .select('rating, follower_count, follower_rank')
    .eq('id', team.value.id)
    .maybeSingle()
  if (error || !data) return
  team.value = { ...team.value, rating: data.rating, follower_count: data.follower_count, follower_rank: data.follower_rank }
}

const loadTeamPage = async (teamId) => {
  loading.value = true
  errorMessage.value = ''
  team.value = null
  publicMessage.value = ''
  games.value = []
  availability.value = []
  opponentSidesByGameId.value = {}
  opponentStatusById.value = {}

  if (!teamId) {
    loading.value = false
    errorMessage.value = 'Team not found.'
    return
  }

  try {
    if (authStore.isAuthenticated) {
      await followStore.loadFollows()
    }

    const [
      { data: teamRow, error: teamError },
      { data: messageData, error: messageError },
      { data: gameRows, error: gameError },
      { data: availabilityRows, error: availabilityError }
    ] = await Promise.all([
      supabase.from('teams').select(PUBLIC_TEAM_SELECT).eq('id', teamId).maybeSingle(),
      supabase.rpc('get_team_page_messages', { team_uuid: teamId }),
      supabase.from('team_games').select('*').eq('team_id', teamId).order('date', { ascending: false }),
      supabase.from('team_availability').select('*').eq('team_id', teamId).order('date', { ascending: true })
    ])

    if (teamError) throw teamError
    if (!teamRow) {
      errorMessage.value = 'Team not found.'
      return
    }

    team.value = teamRow
    if (messageError) {
      console.error('Error loading public team message:', messageError)
      publicMessage.value = teamRow.public_message || ''
    } else {
      const row = Array.isArray(messageData) ? messageData[0] : messageData
      publicMessage.value = row?.public_message || teamRow.public_message || ''
    }

    if (gameError) {
      console.error('Error loading public team schedule:', gameError)
      games.value = []
    } else {
      games.value = gameRows || []
      await loadOpponentResults(teamId, games.value)
    }

    if (availabilityError) {
      console.error('Error loading public team availability:', availabilityError)
      availability.value = []
    } else {
      availability.value = availabilityRows || []
    }

    await feedStore.loadPublicPosts(teamId)
  } catch (error) {
    console.error('Error loading public team page:', error)
    errorMessage.value = 'Could not load this team.'
  } finally {
    loading.value = false
  }
}

watch(() => props.teamId, (teamId) => {
  loadTeamPage(teamId)
}, { immediate: true })

watch(() => followStore.follows, () => {
  refreshRanking()
})
</script>
