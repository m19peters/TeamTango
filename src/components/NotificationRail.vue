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
          <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ item.title }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ item.body }}</p>
          <p class="text-xs text-gray-400 mt-1">{{ formatTime(item.created_at) }}</p>
        </button>
      </div>
    </aside>

    <div v-if="detail" class="absolute inset-0 z-[90] flex items-center justify-center p-4">
      <div class="absolute inset-0 bg-black/40" @click="detail = null"></div>
      <div class="relative bg-white dark:bg-slate-800 rounded-xl max-w-md w-full p-6 space-y-3">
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
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { useInboxNotificationStore } from '../stores/inboxNotifications.js'

defineProps({
  open: { type: Boolean, default: false }
})
const emit = defineEmits(['close'])

const router = useRouter()
const inbox = useInboxNotificationStore()
const detail = ref(null)

const formatTime = (value) => {
  if (!value) return ''
  return new Date(value).toLocaleString()
}

const openItem = async (item) => {
  await inbox.markRead(item.id)
  if (item.kind === 'message') {
    emit('close')
    router.push('/messages')
    return
  }
  if (item.kind === 'score' || item.kind === 'availability') {
    detail.value = item
    return
  }
  detail.value = item
}
</script>
