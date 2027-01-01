<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div ref="feedRoot" class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-start justify-between gap-3">
        <div class="min-w-0">
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Feed</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Public posts, scores, and availability from teams, tournaments, and trainings you follow.</p>
        </div>
        <button
          type="button"
          class="btn btn-secondary text-sm shrink-0"
          data-testid="feed-following"
          @click="openFollowing"
        >Following</button>
      </div>
      <p v-if="feedStore.loading" class="text-sm text-gray-600 dark:text-gray-300">Loading Feed...</p>
      <p v-else-if="!publicItems.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="feed-empty">Nothing new from the teams and tournaments you follow.</p>
      <template v-for="item in publicItems" :key="`${item.item_kind}-${item.item_id}`">
        <FeedThread
          v-if="item.item_kind === 'post'"
          :post="postFromItem(item)"
          :title="item.owner_name"
          :subtitle="itemLabel(item)"
          :can-interact="true"
          :testid="`for-you-${item.item_kind}`"
          :show-avatar="true"
          :avatar-src="item.payload?.owner_avatar_url || ''"
          :avatar-name="item.owner_name"
          :avatar-to="item.owner_kind === 'tournament' ? `/tournaments/${item.owner_id}` : ''"
          @changed="reload"
        />
        <FeedPostCard
          v-else
          :title="item.owner_name"
          :subtitle="itemLabel(item)"
          :body="itemBody(item)"
          :created-at="item.created_at"
          :testid="`for-you-${item.item_kind}`"
        />
      </template>
    </div>
    <FollowingModal v-if="followingOpen" back-label="Feed" @close="closeFollowing" />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, provide, ref } from 'vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from '../components/FeedPostCard.vue'
import FeedThread from '../components/FeedThread.vue'
import FollowingModal from '../components/FollowingModal.vue'
import { useFollowStore } from '../stores/follows.js'
import { formatCalendarDate } from '../utils/calendarDate.js'

const feedStore = useFeedStore()
provide('feedTeamLinkContext', { pageTeamId: null, backLabel: 'Feed', ancestors: [] })

const publicItems = computed(() => feedStore.forYou.filter((item) => {
  if (item.item_kind === 'score' || item.item_kind === 'availability') return true
  return item.item_kind === 'post' && item.payload?.is_public === true
}))

const itemBody = (item) => {
  if (item.item_kind !== 'availability') return item.body
  const match = String(item.body || '').match(/^(\d{4}-\d{2}-\d{2})(.*)$/)
  return match ? `${formatCalendarDate(match[1])}${match[2]}` : item.body
}

const itemLabel = (item) => {
  if (item.item_kind === 'score') return 'Score'
  if (item.item_kind === 'availability') return 'Availability'
  if (item.payload?.team_game_id) return 'Public'
  return `${item.author_name || 'TeamTango user'} · Public`
}

const postFromItem = (item) => ({
  id: item.item_id,
  author_name: item.author_name,
  owner_name: item.owner_name,
  body: item.body,
  created_at: item.created_at,
  is_public: true,
  team_game_id: item.payload?.team_game_id || null,
  audience_players: item.payload?.audience_players,
  audience_guardians: item.payload?.audience_guardians,
  audience_staff: item.payload?.audience_staff,
  reaction_up: item.payload?.reaction_up || 0,
  reaction_down: item.payload?.reaction_down || 0,
  reaction_heart: item.payload?.reaction_heart || 0,
  my_reaction_up: Boolean(item.payload?.my_reaction_up),
  my_reaction_down: Boolean(item.payload?.my_reaction_down),
  my_reaction_heart: Boolean(item.payload?.my_reaction_heart),
  reply_count: item.payload?.reply_count || 0,
  author_id: item.payload?.author_id,
  author_avatar_url: item.payload?.author_avatar_url || '',
  owner_kind: item.owner_kind,
  owner_id: item.owner_id
})

const reload = async () => {
  await feedStore.loadForYou()
}

const followStore = useFollowStore()
const followingOpen = ref(false)
let followsAtOpen = ''
const followSignature = () => followStore.follows.map(row => `${row.target_kind}:${row.target_id}`).sort().join(',')

const openFollowing = () => {
  followsAtOpen = followSignature()
  followingOpen.value = true
}

const closeFollowing = () => {
  followingOpen.value = false
  if (followSignature() !== followsAtOpen) reload()
}

const feedRoot = ref(null)
const { settle } = useFeedTarget({
  root: feedRoot,
  matches: target => target.surface === 'feed',
  reload,
  hasPost: async (target) => {
    await feedStore.pinForYouPost({ kind: target.kind, ownerId: target.ownerId, postId: target.postId })
    return publicItems.value.some(item => item.item_kind === 'post' && item.item_id === target.postId)
  }
})

onUnmounted(() => {
  feedStore.pinForYouPost(null)
  if (feedStore.target?.surface === 'feed') feedStore.clearTarget()
})

onMounted(async () => {
  const token = feedStore.target?.token
  await reload()
  await settle(token)
  const posts = publicItems.value.filter(item => item.item_kind === 'post').map(item => item.item_id)
  const scores = publicItems.value.filter(item => item.item_kind === 'score').map(item => item.item_id)
  const availability = publicItems.value.filter(item => item.item_kind === 'availability').map(item => item.item_id)
  await feedStore.markRead('post', [...posts, ...feedStore.descendantIds(posts)])
  await feedStore.markRead('score', scores)
  await feedStore.markRead('availability', availability)
})
</script>
