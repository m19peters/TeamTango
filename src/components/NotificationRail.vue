<template>
  <div v-if="open" class="fixed inset-0 z-[80]">
    <div class="absolute inset-0 bg-black/40" @click="$emit('close')"></div>
    <aside class="absolute inset-y-0 right-0 w-full max-w-sm bg-white dark:bg-slate-800 shadow-xl flex flex-col pt-[env(safe-area-inset-top,0px)]" data-testid="notifications-panel">
      <div class="shrink-0 min-h-16 px-4 py-3 border-b border-gray-200 dark:border-slate-700 flex items-center justify-between gap-3">
        <div class="flex-1 min-w-0 space-y-1">
          <Breadcrumbs :parents="[pageCrumb]" current="Notifications" testid="notifications-breadcrumbs" />
          <h2 class="font-semibold text-gray-900 dark:text-gray-100">Notifications</h2>
        </div>
        <button type="button" class="text-sm text-gray-500" @click="$emit('close')">Close</button>
      </div>
      <div class="flex-1 min-h-0 overflow-y-auto overscroll-y-contain" data-testid="notifications-list">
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
      <footer class="shrink-0 border-t border-gray-200 dark:border-slate-700 bg-gray-50 dark:bg-slate-900/60 px-4 pt-3 pb-[calc(0.75rem+env(safe-area-inset-bottom,0px))] space-y-2" data-testid="notifications-account">
        <p class="text-xs text-gray-600 dark:text-gray-300 truncate" :title="authStore.userEmail">{{ authStore.userEmail }}</p>
        <div class="grid grid-cols-2 gap-2">
          <button
            type="button"
            class="px-3 py-2.5 rounded-lg text-sm font-medium border"
            :class="router.currentRoute.value.path === '/profile'
              ? 'bg-primary-50 text-primary-700 border-primary-200 dark:bg-slate-700 dark:text-primary-300 dark:border-slate-600'
              : 'bg-white text-gray-800 border-gray-200 hover:bg-gray-100 dark:bg-slate-800 dark:text-gray-100 dark:border-slate-600 dark:hover:bg-slate-700'"
            :aria-current="router.currentRoute.value.path === '/profile' ? 'page' : undefined"
            @click="emit('profile')"
          >Profile</button>
          <button
            type="button"
            class="px-3 py-2.5 rounded-lg text-sm font-medium border bg-white text-red-700 border-gray-200 hover:bg-red-50 dark:bg-slate-800 dark:text-red-300 dark:border-slate-600 dark:hover:bg-slate-700"
            @click="emit('sign-out')"
          >Sign out</button>
        </div>
      </footer>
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
          <div>Date: {{ detail.payload?.date ? formatCalendarDate(detail.payload.date) : 'Not set' }}</div>
          <div>Location: {{ detail.payload?.location || 'Not set' }}</div>
        </dl>
        <dl v-else-if="detail.kind === 'availability'" class="text-sm space-y-1">
          <div>Date: {{ detail.payload?.date ? formatCalendarDate(detail.payload.date) : 'Not set' }}</div>
          <div>Type: {{ detail.payload?.type || 'Not set' }}</div>
          <div>Time: {{ detail.payload?.time ? formatClockTime(detail.payload.time) : 'All day or not set' }}</div>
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
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { loadMemberships } from '../stores/memberships.js'
import { useFeedStore } from '../stores/feeds.js'
import { useNotificationStore } from '../stores/notifications.js'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { startSessionCheck } from '../utils/session.js'
import FollowerSummaryModal from './FollowerSummaryModal.vue'
import Breadcrumbs from './Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { formatClockTime } from '../utils/clockTime.js'
import { formatCalendarDate } from '../utils/calendarDate.js'
import { formatFeedTime } from '../utils/feedTime.js'

const props = defineProps({
  open: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'profile', 'sign-out'])

const router = useRouter()
const authStore = useAuthStore()
const inbox = useInboxNotificationStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const trainingMembership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const feedStore = useFeedStore()
const toastStore = useNotificationStore()
let openRequest = 0

const STAFF_ROLES = new Set(['manager', 'coach', 'director', 'staff', 'head_trainer', 'trainer'])

const assignmentRole = (kind, id) => {
  if (kind === 'training') return trainingMembership.roleFor(id)
  if (kind === 'tournament') {
    return viewingAsTeamStore.availableTournaments.some(item => item.id === id) ? tournamentMembership.roleFor(id) : null
  }
  return viewingAsTeamStore.contextTeams.some(item => item.id === id) ? teamMembership.roleFor(id) : null
}

const openPostNotification = async (item) => {
  const request = ++openRequest
  const isCurrent = startSessionCheck()
  const payload = item.payload
  const kind = payload.owner_kind || (item.training_id ? 'training' : item.tournament_id ? 'tournament' : 'team')
  const ownerId = (kind === 'training' ? item.training_id : kind === 'tournament' ? item.tournament_id : item.team_id) || payload.owner_id

  const knownRole = kind === 'training' ? trainingMembership.roleFor(ownerId) : kind === 'tournament' ? tournamentMembership.roleFor(ownerId) : teamMembership.roleFor(ownerId)
  const needsMemberships = !teamMembership.loaded || !tournamentMembership.loaded || !trainingMembership.loaded || (knownRole && !assignmentRole(kind, ownerId))
  const [{ data: post, error }] = await Promise.all([
    supabase.from('feed_posts').select('id, is_public, promotion_status').eq('id', payload.post_id).maybeSingle(),
    needsMemberships ? loadMemberships() : null
  ])
  if (request !== openRequest || !isCurrent()) return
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
    if (kind === 'training') {
      viewingAsTeamStore.setViewingAsTraining(ownerId)
      await trainingStore.loadTraining(ownerId)
    } else if (kind === 'tournament') {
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
  viewingAsTeamStore.clearViewingAsTeam()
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
    viewingAsTeamStore.clearViewingAsTeam()
    router.push('/feed')
    return
  }
  if (item.training_id) viewingAsTeamStore.setViewingAsTraining(item.training_id)
  else if (item.tournament_id) viewingAsTeamStore.setViewingAsTournament(item.tournament_id)
  else if (item.team_id) viewingAsTeamStore.setViewingAsTeam(item.team_id)
  router.push(item.team_id || item.tournament_id || item.training_id ? '/home' : '/feed')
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
  if (!isOpen) {
    detail.value = null
    return
  }
  await inbox.markAllRead()
})

const formatTime = (value) => formatFeedTime(value)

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
  const isCurrent = startSessionCheck()
  await inbox.markRead(item.id)
  if (!isCurrent()) return
  if (item.kind === 'message' || item.kind === 'feed' || item.kind === 'inquiry' || item.kind === 'promotion_request' || item.kind === 'promotion_result') {
    emit('close')
    await openFeedNotification(item)
    return
  }
  detail.value = item
}
</script>
