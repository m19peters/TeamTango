<template>
  <article class="rounded-xl border border-gray-200 dark:border-slate-700 p-4 space-y-2" :data-testid="testid">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <p class="text-sm font-medium text-gray-900 dark:text-gray-100 truncate">{{ title }}</p>
        <p class="text-xs text-gray-500">{{ subtitle }}</p>
      </div>
      <p class="text-xs text-gray-400 shrink-0">{{ timeLabel }}</p>
    </div>
    <p class="text-sm text-gray-800 dark:text-gray-100 whitespace-pre-wrap">{{ body }}</p>
    <p v-if="meta" class="text-xs text-gray-500">{{ meta }}</p>
    <div class="flex flex-wrap gap-2">
      <slot name="actions" />
    </div>
    <div class="hidden" data-feed-reply-slot></div>
    <div class="hidden" data-feed-reaction-slot></div>
  </article>
</template>

<script setup>
import { computed } from 'vue'

const props = defineProps({
  title: { type: String, default: '' },
  subtitle: { type: String, default: '' },
  body: { type: String, default: '' },
  meta: { type: String, default: '' },
  createdAt: { type: String, default: '' },
  testid: { type: String, default: 'feed-post' }
})

const timeLabel = computed(() => {
  if (!props.createdAt) return ''
  return new Date(props.createdAt).toLocaleString()
})
</script>
