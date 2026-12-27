<template>
  <article
    class="rounded-xl border border-gray-200 dark:border-slate-700 p-4 space-y-2"
    :class="shadeClass"
    :data-testid="testid"
    :data-audience-shade="shade"
  >
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <p class="text-sm font-medium text-gray-900 dark:text-gray-100 truncate">{{ title }}</p>
        <p class="text-xs text-gray-500">{{ subtitle }}</p>
      </div>
      <p class="text-xs text-gray-400 shrink-0">{{ timeLabel }}</p>
    </div>
    <p v-if="badge" class="inline-flex text-xs font-medium px-2 py-0.5 rounded-full bg-amber-100 text-amber-900 dark:bg-amber-900/40 dark:text-amber-100" data-testid="feed-post-badge">
      {{ badge }}
    </p>
    <p class="text-sm text-gray-800 dark:text-gray-100 whitespace-pre-wrap">{{ body }}</p>
    <p v-if="meta" class="text-xs text-gray-500">{{ meta }}</p>
    <div class="flex flex-wrap gap-2">
      <slot name="actions" />
    </div>
    <slot name="thread" />
  </article>
</template>

<script setup>
import { computed } from 'vue'
import { audienceShade, audienceShadeClass } from '../utils/feedAudience.js'

const props = defineProps({
  title: { type: String, default: '' },
  subtitle: { type: String, default: '' },
  body: { type: String, default: '' },
  meta: { type: String, default: '' },
  badge: { type: String, default: '' },
  createdAt: { type: String, default: '' },
  testid: { type: String, default: 'feed-post' },
  post: { type: Object, default: null }
})

const shade = computed(() => audienceShade(props.post))
const shadeClass = computed(() => (props.post ? audienceShadeClass(props.post) : 'bg-white dark:bg-slate-800'))

const timeLabel = computed(() => {
  if (!props.createdAt) return ''
  return new Date(props.createdAt).toLocaleString()
})
</script>
