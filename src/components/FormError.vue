<template>
  <p v-if="message" class="text-sm text-red-700 dark:text-red-300" role="alert" :data-testid="testid">{{ message }}</p>
</template>

<script setup>
defineProps({
  message: { type: String, default: '' },
  testid: { type: String, default: 'form-error' }
})
</script>
