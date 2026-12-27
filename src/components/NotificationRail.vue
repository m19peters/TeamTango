<template>
  <div v-if="open" class="fixed inset-0 z-[80]">
    <div class="absolute inset-0 bg-black/40" @click="$emit('close')"></div>
    <aside class="absolute inset-y-0 right-0 w-full max-w-sm bg-white dark:bg-slate-800 shadow-xl flex flex-col">
      <div class="h-16 px-4 border-b border-gray-200 dark:border-slate-700 flex items-center justify-between">
        <h2 class="font-semibold text-gray-900 dark:text-gray-100">Notifications</h2>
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

    <div v-if="detail" class="absolute inset-0 z-[90] flex items-center justify-center p-4">
      <div class="absolute inset-0 bg-black/40" @click="detail = null"></div>
      <div class="relative bg-white dark:bg-slate-800 rounded-xl max-w-md w-full p-6 space-y-3">
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ detail.kind === 'follow' ? (followerSummary?.display_name || 'Follower') : detail.title }}</h3>
        <p v-if="detail.kind !== 'follow'" class="text-sm text-gray-700 dark:text-gray-200">{{ detail.body }}</p>
        <div v-if="detail.kind === 'follow'" class="space-y-3">
          <p v-if="followerLoading" class="text-sm text-gray-500">Loading follower...</p>
          <p v-else-if="followerError" class="text-sm text-red-600">{{ followerError }}</p>
          <div v-else class="space-y-2">
            <p class="text-sm font-medium text-gray-700 dark:text-gray-300">Assignments</p>
            <div v-for="assignment in followerSummary?.assignments || []" :key="`${assignment.kind}-${assignment.name}-${assignment.role}`" class="rounded-lg border border-gray-200 dark:border-slate-600 p-3">
              <p class="font-medium text-gray-900 dark:text-gray-100">{{ assignment.name }}</p>
              <p class="text-sm text-gray-500 dark:text-gray-400">{{ assignmentLabel(assignment) }}</p>
            </div>
            <p v-if="!(followerSummary?.assignments || []).length" class="text-sm text-gray-500">No assignments.</p>
          </div>
        </div>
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
import { ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useInboxNotificationStore } from '../stores/inboxNotifications.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { seasonLabel } from '../data/seasonOptions.js'

const props = defineProps({
  open: { type: Boolean, default: false }
})
const emit = defineEmits(['close'])

const router = useRouter()
const inbox = useInboxNotificationStore()
const viewingAsTeamStore = useViewingAsTeamStore()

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
const followerSummary = ref(null)
const followerLoading = ref(false)
const followerError = ref('')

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

const assignmentLabel = (assignment) => {
  const parts = [assignment.kind === 'tournament' ? 'Tournament' : 'Team', assignment.role]
  if (assignment.kind === 'team') parts.push(seasonLabel(assignment))
  return parts.filter(Boolean).join(', ')
}

const openItem = async (item) => {
  await inbox.markRead(item.id)
  if (item.kind === 'message' || item.kind === 'feed' || item.kind === 'inquiry' || item.kind === 'promotion_request' || item.kind === 'promotion_result') {
    emit('close')
    await openFeedNotification(item)
    return
  }
  followerSummary.value = null
  followerError.value = ''
  detail.value = item
  if (item.kind !== 'follow' || !item.payload?.follower_id) return

  followerLoading.value = true
  const { data, error } = await supabase.rpc('get_follower_summary', { p_user_id: item.payload.follower_id })
  followerLoading.value = false
  if (error) {
    followerError.value = error.message
    return
  }
  followerSummary.value = data
}
</script>
