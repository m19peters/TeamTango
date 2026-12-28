<template>
  <div v-if="open" class="fixed inset-0 z-[80]">
    <div class="absolute inset-0 bg-black/40" @click="$emit('close')"></div>
    <aside class="absolute inset-y-0 right-0 w-full max-w-sm bg-white dark:bg-slate-800 shadow-xl flex flex-col">
      <div class="min-h-16 px-4 py-3 border-b border-gray-200 dark:border-slate-700 flex items-center justify-between gap-3">
        <div class="flex-1 min-w-0 space-y-1">
          <Breadcrumbs :parents="[pageCrumb]" current="Notifications" testid="notifications-breadcrumbs" />
          <h2 class="font-semibold text-gray-900 dark:text-gray-100">Notifications</h2>
        </div>
        <button type="button" class="text-sm text-gray-500" @click="$emit('close')">Close</button>
      </div>
      <div class="flex-1 overflow-y-auto">
        <p v-if="inbox.loading" class="p-4 text-sm text-gray-500">Loading notifications...</p>
        <p v-else-if="!inbox.items.length" class="p-4 text-sm text-gray-500">No notifications yet.</p>
        <button
          v-for="item in inbox.items"
          :key="item.id"
          type="button"
          class="w-full text-left px-4 py-3 border-b border-gray-100 dark:border-slate-700"
          :class="item.read_at ? 'bg-white dark:bg-slate-800' : 'bg-primary-50 dark:bg-slate-700'"
          @click="openItem(item)"
        >
          <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ notificationTitle(item) }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ item.body }}</p>
          <p class="text-xs text-gray-400 mt-1">{{ formatTime(item.created_at) }}</p>
        </button>
      </div>
    </aside>

    <FollowerSummaryModal
      v-if="detail?.kind === 'follow'"
      :user-id="detail.payload?.follower_id || ''"
      :name="inbox.followerNames[detail.payload?.follower_id] || ''"
      back-label="Notifications"
      :ancestors="[pageCrumb]"
      @close="detail = null"
    />

    <div v-else-if="detail" class="absolute inset-0 z-[90] flex items-center justify-center p-4">
      <div class="absolute inset-0 bg-black/40" @click="detail = null"></div>
      <div class="relative bg-white dark:bg-slate-800 rounded-xl max-w-md w-full p-6 space-y-3">
        <Breadcrumbs
          :parents="[pageCrumb, { label: 'Notifications', onClick: () => { detail = null } }]"
          :current="detail.title || 'Notification'"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ detail.title }}</h3>
        <p class="text-sm text-gray-700 dark:text-gray-200">{{ detail.body }}</p>
        <dl v-if="detail.kind === 'score'" class="text-sm space-y-1">
          <div>Opponent: {{ detail.payload?.opponent_name || 'Not set' }}</div>
          <div>Score: {{ detail.payload?.team_score ?? '-' }}-{{ detail.payload?.opponent_score ?? '-' }}</div>
          <div>Result: {{ detail.payload?.outcome || 'Not set' }}</div>
          <div>Date: {{ detail.payload?.date || 'Not set' }}</div>
          <div>Location: {{ detail.payload?.location || 'Not set' }}</div>
        </dl>
        <dl v-else-if="detail.kind === 'availability'" class="text-sm space-y-1">
          <div>Date: {{ detail.payload?.date || 'Not set' }}</div>
          <div>Type: {{ detail.payload?.type || 'Not set' }}</div>
          <div>Time: {{ detail.payload?.time || 'All day or not set' }}</div>
          <div>Notes: {{ detail.payload?.notes || 'None' }}</div>
        </dl>
        <button type="button" class="btn btn-secondary w-full" @click="detail = null">Close</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useInboxNotificationStore } from '../stores/inboxNotifications.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useAssignmentStore } from '../stores/assignments.js'
import { useFeedStore } from '../stores/feeds.js'
import { useNotificationStore } from '../stores/notifications.js'
import { supabase } from '../config/supabase.js'
import FollowerSummaryModal from './FollowerSummaryModal.vue'
import Breadcrumbs from './Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'

const props = defineProps({
  open: { type: Boolean, default: false }
})
const emit = defineEmits(['close'])

const router = useRouter()
const inbox = useInboxNotificationStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const assignmentStore = useAssignmentStore()
const feedStore = useFeedStore()
const toastStore = useNotificationStore()
let openRequest = 0

const STAFF_ROLES = new Set(['manager', 'coach', 'director', 'staff'])

const assignmentRole = (kind, id) => {
  if (kind === 'tournament') {
    return viewingAsTeamStore.availableTournaments.some(item => item.id === id) ? assignmentStore.roleForTournament(id) : null
  }
  return viewingAsTeamStore.contextTeams.some(item => item.id === id) ? assignmentStore.roleForTeam(id) : null
}

const openPostNotification = async (item) => {
  const request = ++openRequest
  const payload = item.payload
  const kind = payload.owner_kind || (item.tournament_id ? 'tournament' : 'team')
  const ownerId = (kind === 'tournament' ? item.tournament_id : item.team_id) || payload.owner_id

  const knownRole = kind === 'tournament' ? assignmentStore.roleForTournament(ownerId) : assignmentStore.roleForTeam(ownerId)
  const needsAssignments = !assignmentStore.roles.length || (knownRole && !assignmentRole(kind, ownerId))
  const [{ data: post, error }] = await Promise.all([
    supabase.from('feed_posts').select('id, is_public, promotion_status').eq('id', payload.post_id).maybeSingle(),
    needsAssignments ? assignmentStore.loadAll() : null
  ])
  if (request !== openRequest) return
  if (!error && !post) {
    toastStore.info('Post unavailable', 'That post is no longer available.')
    return
  }

  const role = assignmentRole(kind, ownerId)
  const staff = STAFF_ROLES.has(role)
  const target = { kind, ownerId, postId: payload.post_id, replyId: payload.reply_id || null }

  if (role && (item.kind !== 'inquiry' || staff)) {
    let section = 'feed'
    if (item.kind === 'inquiry') section = 'inquiries'
    if (item.kind === 'promotion_request' && staff && post?.promotion_status === 'pending') section = 'promotions'
    if (kind === 'tournament') {
      viewingAsTeamStore.setViewingAsTeam(null)
      viewingAsTeamStore.setViewingAsTournament(ownerId)
    } else {
      viewingAsTeamStore.setViewingAsTeam(ownerId)
    }
    feedStore.setTarget({ ...target, surface: 'home', section })
    await router.push('/home')
    if (router.currentRoute.value.path !== '/home') feedStore.clearTarget()
    return
  }

  if (item.kind !== 'feed') {
    await openFeedNotification(item)
    return
  }
  if (post && !post.is_public) {
    toastStore.info('Post unavailable', 'That post is no longer available.')
    return
  }
  viewingAsTeamStore.setViewingAsTeam(null)
  viewingAsTeamStore.setViewingAsTournament(null)
  feedStore.setTarget({ ...target, surface: 'feed', section: 'feed' })
  await router.push('/feed')
  if (router.currentRoute.value.path !== '/feed') feedStore.clearTarget()
}

const openFeedNotification = async (item) => {
  if (item.kind === 'inquiry' || item.kind === 'promotion_request' || item.kind === 'promotion_result') {
    if (item.payload?.owner_kind === 'tournament' || item.tournament_id) {
      viewingAsTeamStore.setViewingAsTournament(item.payload?.owner_id || item.tournament_id)
    } else if (item.team_id || item.payload?.owner_id) {
      viewingAsTeamStore.setViewingAsTeam(item.team_id || item.payload.owner_id)
    }
    router.push('/home')
    return
  }
  if (item.payload?.is_public) {
    viewingAsTeamStore.setViewingAsTeam(null)
    viewingAsTeamStore.setViewingAsTournament(null)
    router.push('/feed')
    return
  }
  if (item.tournament_id) viewingAsTeamStore.setViewingAsTournament(item.tournament_id)
  else if (item.team_id) viewingAsTeamStore.setViewingAsTeam(item.team_id)
  router.push(item.team_id || item.tournament_id ? '/home' : '/feed')
}
const detail = ref(null)
const { currentPageLabel } = usePageBreadcrumbs()
const pageCrumb = computed(() => ({
  label: currentPageLabel.value,
  onClick: () => {
    detail.value = null
    emit('close')
  }
}))

watch(() => props.open, async (isOpen) => {
  if (!isOpen) return
  await inbox.markAllRead()
})

const formatTime = (value) => {
  if (!value) return ''
  return new Date(value).toLocaleString()
}

const notificationTitle = (item) => {
  if (item.kind !== 'follow') return item.title
  const followerId = item.payload?.follower_id
  const name = followerId ? inbox.followerNames[followerId] : ''
  if (!name) return item.title
  const followed = String(item.title || '').split(' followed ').slice(1).join(' followed ')
  return followed ? `${name} followed ${followed}` : name
}

const openItem = async (item) => {
  if (['feed', 'inquiry', 'promotion_request', 'promotion_result'].includes(item.kind) && item.payload?.post_id) {
    emit('close')
    inbox.markRead(item.id)
    await openPostNotification(item)
    return
  }
  await inbox.markRead(item.id)
  if (item.kind === 'message' || item.kind === 'feed' || item.kind === 'inquiry' || item.kind === 'promotion_request' || item.kind === 'promotion_result') {
    emit('close')
    await openFeedNotification(item)
    return
  }
  detail.value = item
}
</script>
