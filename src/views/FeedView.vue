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
      <HomeFeedControls
        v-else
        :has-older="feedStore.forYouHasOlder"
        :has-newer="feedStore.forYouHasNewer"
        :has-posts="publicItems.length > 0"
        :loading-older="feedStore.forYouLoadingOlder"
        :refreshing="feedStore.forYouRefreshing"
        @refresh="refreshNewer"
        @load-older="loadOlder"
      >
        <p v-if="!publicItems.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="feed-empty">Nothing new from the teams, tournaments, and trainings you follow.</p>
        <template v-for="item in publicItems" :key="`${item.item_kind}-${item.item_id}`">
          <FeedThread
            v-if="item.item_kind === 'post'"
            :post="postFromItem(item)"
            :title="item.owner_name"
            :subtitle="itemLabel(item)"
            :can-interact="true"
            :can-manage-comments="canManageComments(item)"
            :editing="editingId === item.item_id"
            :testid="`for-you-${item.item_kind}`"
            :show-avatar="true"
            :avatar-src="item.payload?.owner_avatar_url || ''"
            :avatar-name="item.owner_name"
            :avatar-to="avatarTo(item)"
            @changed="reload"
            @delete-reply="removeReply"
          >
            <template #editor>
              <form v-if="editingId === item.item_id" class="w-full space-y-2" @submit.prevent="saveEdit(item)">
                <textarea v-model="editDraft" class="input-field" rows="3" maxlength="2000" data-testid="feed-edit-body"></textarea>
                <div class="flex gap-2">
                  <button type="button" class="btn btn-secondary text-sm" @click="editingId = null">Cancel</button>
                  <button type="submit" class="btn btn-primary text-sm">Save</button>
                </div>
              </form>
            </template>
            <template v-if="hasMenu(item)" #menu>
              <button
                v-if="canEdit(item) && editingId !== item.item_id"
                type="button"
                class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
                data-testid="feed-edit-post"
                @click="startEdit(item)"
              >
                Edit
              </button>
              <button
                v-if="canUnpublish(item)"
                type="button"
                class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
                data-testid="feed-unpublish-post"
                @click="unpublish(item)"
              >
                Unpublish
              </button>
              <button
                v-if="canDelete(item)"
                type="button"
                class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                data-testid="feed-delete-post"
                @click="askDelete(item)"
              >
                Delete
              </button>
            </template>
          </FeedThread>
          <FeedPostCard
            v-else
            :title="item.owner_name"
            :subtitle="itemLabel(item)"
            :body="itemBody(item)"
            :created-at="item.created_at"
            :testid="`for-you-${item.item_kind}`"
            :show-avatar="true"
            :avatar-name="item.owner_name"
          />
        </template>
      </HomeFeedControls>
    </div>
    <FollowingModal v-if="followingOpen" back-label="Feed" @close="closeFollowing" />
    <ConfirmDialog
      v-if="pendingDelete"
      title="Delete post"
      message="Delete this post?"
      confirm-label="Delete"
      danger
      :parents="[{ label: 'Feed', onClick: () => { pendingDelete = null } }]"
      current="Delete post"
      confirm-testid="feed-delete-confirm"
      @cancel="pendingDelete = null"
      @confirm="confirmDelete"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, provide, ref } from 'vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { useFeedStore } from '../stores/feeds.js'
import { useAuthStore } from '../stores/auth.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { ensureMemberships } from '../stores/memberships.js'
import { STAFF_ROLES } from '../stores/membership.js'
import FeedPostCard from '../components/FeedPostCard.vue'
import FeedThread from '../components/FeedThread.vue'
import FollowingModal from '../components/FollowingModal.vue'
import HomeFeedControls from '../components/HomeFeedControls.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import { useFollowStore } from '../stores/follows.js'
import { formatCalendarDate } from '../utils/calendarDate.js'
import { formatClockTime } from '../utils/clockTime.js'
import { feedBodyPlain } from '../utils/feedBody.js'

const feedStore = useFeedStore()
const authStore = useAuthStore()
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const trainingMembership = useTrainingMembershipStore()
provide('feedTeamLinkContext', { pageTeamId: null, backLabel: 'Feed', ancestors: [] })

const publicItems = computed(() => feedStore.forYou.filter((item) => {
  if (item.item_kind === 'score' || item.item_kind === 'availability') return true
  return item.item_kind === 'post' && item.payload?.is_public === true
}))

const itemBody = (item) => {
  if (item.item_kind === 'availability') {
    const date = item.payload?.date ? formatCalendarDate(item.payload.date) : ''
    const kind = item.payload?.type === 'travel' ? 'Available to Travel' : 'Available to Host'
    const time = item.payload?.all_day ? 'All day' : formatClockTime(item.payload?.time)
    return [date, kind, time].filter(Boolean).join(' · ')
  }
  if (item.item_kind === 'score') {
    const opponent = item.payload?.opponent_name || 'Opponent'
    const outcome = item.payload?.outcome
    const word = outcome === 'loss' || outcome === 'lose' ? 'lose' : outcome === 'tie' ? 'tie' : outcome === 'win' ? 'win' : 'played'
    const score = item.payload?.team_score != null && item.payload?.opponent_score != null
      ? `${item.payload.team_score}-${item.payload.opponent_score}`
      : ''
    return [`${item.owner_name} ${word} vs ${opponent}`, score].filter(Boolean).join('. ')
  }
  return item.body
}

const itemLabel = (item) => {
  if (item.item_kind === 'score') return 'Score'
  if (item.item_kind === 'availability') return 'Availability'
  if (item.payload?.team_game_id) return 'Public'
  return `${item.author_name || 'TeamTango user'} · Public`
}

const avatarTo = (item) => {
  if (item.owner_kind === 'tournament') return `/tournaments/${item.owner_id}`
  if (item.owner_kind === 'training') return `/trainings/${item.owner_id}`
  return ''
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

const isOutcome = (item) => Boolean(item.payload?.team_game_id)
const isAuthor = (item) => item.payload?.author_id && item.payload.author_id === authStore.user?.id
const isTeamStaff = (item) => item.owner_kind === 'team' && STAFF_ROLES.has(teamMembership.roleFor(item.owner_id))
const isTournamentStaff = (item) => {
  const role = tournamentMembership.roleFor(item.owner_id)
  return item.owner_kind === 'tournament' && (role === 'director' || role === 'staff')
}
const isTrainingStaff = (item) => item.owner_kind === 'training' && ['head_trainer', 'trainer'].includes(trainingMembership.roleFor(item.owner_id))

const canEdit = (item) => item.item_kind === 'post' && !isOutcome(item) && isAuthor(item)
const canUnpublish = (item) => item.item_kind === 'post' && item.owner_kind === 'team' && !isOutcome(item) && isTeamStaff(item)
const canDelete = (item) => item.item_kind === 'post' && !isOutcome(item) && (isAuthor(item) || isTeamStaff(item) || isTournamentStaff(item) || isTrainingStaff(item))
const canManageComments = (item) => isTeamStaff(item) || isTournamentStaff(item) || isTrainingStaff(item)
const hasMenu = (item) => canEdit(item) || canUnpublish(item) || canDelete(item)

const editingId = ref(null)
const editDraft = ref('')
const pendingDelete = ref(null)

const startEdit = (item) => {
  editingId.value = item.item_id
  editDraft.value = feedBodyPlain(item.body)
}

const saveEdit = async (item) => {
  const result = await feedStore.updatePost(item.item_id, {
    body: editDraft.value,
    players: item.payload?.audience_players,
    guardians: item.payload?.audience_guardians,
    staff: item.payload?.audience_staff
  }, reload)
  if (!result.error) editingId.value = null
}

const unpublish = async (item) => {
  await feedStore.unpublishPost(item.item_id, item.owner_id)
}

const askDelete = (item) => {
  pendingDelete.value = item
}

const confirmDelete = async () => {
  const item = pendingDelete.value
  pendingDelete.value = null
  if (!item) return
  await feedStore.deletePost(item.item_id, reload)
}

const removeReply = async (reply) => {
  await feedStore.deletePost(reply.id, reload)
}

const reload = async () => {
  await feedStore.loadForYou()
}

const refreshNewer = async () => {
  await feedStore.refreshNewerForYou()
}

const loadOlder = async () => {
  await feedStore.loadOlderForYou()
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
  await ensureMemberships()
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
