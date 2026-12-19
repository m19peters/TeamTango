<template>
  <div
    class="rounded-full overflow-hidden shrink-0 flex items-center justify-center bg-primary-600 text-white font-semibold"
    :class="sizeClass"
    :title="name"
  >
    <img
      v-if="src"
      :src="src"
      :alt="name || 'Profile picture'"
      class="w-full h-full object-cover"
    />
    <span v-else>{{ initials }}</span>
  </div>
</template>

<script setup>
import { computed } from 'vue'

const props = defineProps({
  src: {
    type: String,
    default: ''
  },
  name: {
    type: String,
    default: ''
  },
  size: {
    type: String,
    default: 'md'
  }
})

const sizeClass = computed(() => {
  if (props.size === 'sm') return 'w-8 h-8 text-xs'
  if (props.size === 'lg') return 'w-14 h-14 text-lg'
  return 'w-10 h-10 text-sm'
})

const initials = computed(() => {
  const parts = String(props.name || '').trim().split(/\s+/).filter(Boolean)
  if (!parts.length) return '?'
  if (parts.length === 1) return parts[0].charAt(0).toUpperCase()
  return `${parts[0].charAt(0)}${parts[parts.length - 1].charAt(0)}`.toUpperCase()
})
</script>
