<template>
  <svg v-if="emoji === 'react'" viewBox="0 0 24 24" class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true">
    <circle cx="12" cy="12" r="8.2" />
    <path stroke-linecap="round" d="M9 10.2h.01M15 10.2h.01" />
    <path stroke-linecap="round" d="M8.8 14.2c.9 1.2 2 1.8 3.2 1.8s2.3-.6 3.2-1.8" />
  </svg>
  <svg v-else-if="emoji === 'up'" viewBox="0 0 24 24" class="w-5 h-5" :fill="filled ? 'currentColor' : 'none'" stroke="currentColor" stroke-width="1.8" aria-hidden="true">
    <path stroke-linecap="round" stroke-linejoin="round" d="M7 11v9H4a1 1 0 01-1-1v-7a1 1 0 011-1h3zm0 0l3.2-6.4A2 2 0 0112 3.5h.2A1.8 1.8 0 0114 5.3V9h4.3a2 2 0 012 2.3l-.8 6A2 2 0 0117.5 19H7" />
  </svg>
  <svg v-else-if="emoji === 'down'" viewBox="0 0 24 24" class="w-5 h-5" :fill="filled ? 'currentColor' : 'none'" stroke="currentColor" stroke-width="1.8" aria-hidden="true">
    <path stroke-linecap="round" stroke-linejoin="round" d="M17 13V4h3a1 1 0 011 1v7a1 1 0 01-1 1h-3zm0 0l-3.2 6.4A2 2 0 0112 20.5h-.2A1.8 1.8 0 0110 18.7V15H5.7a2 2 0 01-2-2.3l.8-6A2 2 0 016.5 5H17" />
  </svg>
  <svg v-else viewBox="0 0 24 24" class="w-5 h-5" :fill="filled ? 'currentColor' : 'none'" stroke="currentColor" stroke-width="1.8" aria-hidden="true">
    <path stroke-linecap="round" stroke-linejoin="round" d="M12 20s-7-4.4-7-9.2A3.8 3.8 0 0112 7.6a3.8 3.8 0 017 3.2C19 15.6 12 20 12 20z" />
  </svg>
</template>

<script setup>
defineProps({
  emoji: { type: String, default: 'heart' },
  filled: { type: Boolean, default: false }
})
</script>
