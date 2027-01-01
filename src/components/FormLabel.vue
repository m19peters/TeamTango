<template>
  <label :for="htmlFor" class="block text-sm font-medium text-gray-700 dark:text-gray-300" :class="spaced ? 'mb-1' : ''">
    <slot />
    <span v-if="required" class="text-red-600 dark:text-red-400" aria-hidden="true"> *</span>
    <span v-if="required" class="sr-only"> required</span>
  </label>
</template>

<script setup>
defineProps({
  htmlFor: { type: String, default: undefined },
  required: { type: Boolean, default: false },
  spaced: { type: Boolean, default: true }
})
</script>
