<template>
  <ModalShell :title="title" :parents="parents" :current="current || title" @close="$emit('cancel')">
    <p v-if="message" class="text-gray-600 dark:text-gray-300 mb-6">{{ message }}</p>
    <slot />
    <div class="flex gap-3">
      <button type="button" class="btn btn-secondary flex-1" :disabled="busy" @click="$emit('cancel')">Cancel</button>
      <button
        type="button"
        class="btn flex-1 text-white"
        :class="danger ? 'bg-red-600' : 'bg-orange-600'"
        :disabled="busy"
        :data-testid="confirmTestid"
        @click="$emit('confirm')"
      >
        {{ busy ? busyLabel : confirmLabel }}
      </button>
    </div>
  </ModalShell>
</template>

<script setup>
import ModalShell from './ModalShell.vue'

defineProps({
  title: { type: String, required: true },
  message: { type: String, default: '' },
  parents: { type: Array, default: () => [] },
  current: { type: String, default: '' },
  confirmLabel: { type: String, default: 'Confirm' },
  busyLabel: { type: String, default: 'Saving...' },
  busy: { type: Boolean, default: false },
  danger: { type: Boolean, default: false },
  confirmTestid: { type: String, default: 'confirm-dialog' }
})
defineEmits(['cancel', 'confirm'])
</script>
