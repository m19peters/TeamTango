<template>
  <p v-if="label" class="text-sm text-gray-500 dark:text-gray-400">{{ label }}</p>
</template>

<script setup>
import { computed } from 'vue'
import { useFollowStore } from '../stores/follows.js'

const props = defineProps({
  kind: { type: String, required: true },
  targetId: { type: String, required: true }
})

const followStore = useFollowStore()

const label = computed(() => {
  const count = followStore.followerCount(props.kind, props.targetId)
  if (count == null) return ''
  return count === 1 ? '1 follower' : `${count} followers`
})
</script>
