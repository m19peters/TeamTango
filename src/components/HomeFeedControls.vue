<template>
  <div class="space-y-3">
    <div class="flex items-center justify-end gap-2">
      <slot name="filter" />
      <button
        type="button"
        class="btn btn-secondary text-sm shrink-0"
        :disabled="refreshing"
        data-testid="home-feed-refresh"
        @click="$emit('refresh')"
      >
        {{ refreshing ? 'Refreshing...' : (hasNewer ? 'Show newer posts' : 'Refresh') }}
      </button>
    </div>
    <slot />
    <div
      v-if="hasOlder"
      ref="olderSentinel"
      class="flex justify-center pt-1"
    >
      <button
        type="button"
        class="btn btn-secondary text-sm"
        :disabled="loadingOlder"
        data-testid="home-feed-load-older"
        @click="$emit('load-older')"
      >
        {{ loadingOlder ? 'Loading...' : 'Load older posts' }}
      </button>
    </div>
    <p
      v-else-if="hasPosts"
      class="text-center text-xs text-gray-500"
      data-testid="home-feed-end"
    >
      No older posts
    </p>
  </div>
</template>

<script setup>
import { onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps({
  hasOlder: { type: Boolean, default: false },
  hasNewer: { type: Boolean, default: false },
  hasPosts: { type: Boolean, default: false },
  loadingOlder: { type: Boolean, default: false },
  refreshing: { type: Boolean, default: false }
})

const emit = defineEmits(['refresh', 'load-older'])
const olderSentinel = ref(null)
let observer = null

const stopWatching = () => {
  observer?.disconnect()
  observer = null
}

const watchOlder = () => {
  stopWatching()
  if (!props.hasOlder || !olderSentinel.value || typeof IntersectionObserver === 'undefined') return
  const root = olderSentinel.value.closest('main')
  observer = new IntersectionObserver((entries) => {
    if (entries.some(entry => entry.isIntersecting) && props.hasOlder && !props.loadingOlder) {
      emit('load-older')
    }
  }, { root: root || null, rootMargin: '160px' })
  observer.observe(olderSentinel.value)
}

onMounted(watchOlder)
onUnmounted(stopWatching)
watch(() => [props.hasOlder, props.loadingOlder, olderSentinel.value], watchOlder)
</script>
