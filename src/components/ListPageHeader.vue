<template>
  <div class="flex items-center justify-between gap-3">
    <div>
      <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ title }}</h1>
      <p v-if="subtitle" class="text-sm text-gray-600 dark:text-gray-300">{{ subtitle }}</p>
    </div>
    <button
      type="button"
      class="btn btn-secondary text-sm whitespace-nowrap shrink-0"
      :data-testid="showAllTestid"
      @click="$emit('toggle-show-all')"
    >
      {{ showAll ? 'Show current' : 'Show all' }}
    </button>
  </div>
</template>

<script setup>
defineProps({
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
  showAll: { type: Boolean, default: false },
  showAllTestid: { type: String, default: 'show-all' }
})
defineEmits(['toggle-show-all'])
</script>
