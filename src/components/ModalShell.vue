<template>
  <div
    class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4"
    @click.self="close"
  >
    <div
      class="bg-white dark:bg-slate-800 rounded-lg w-full shadow-2xl"
      :class="[wide ? 'max-w-2xl' : 'max-w-md', scroll ? 'max-h-[85vh] overflow-y-auto' : '']"
      role="dialog"
      aria-modal="true"
    >
      <div class="p-6">
        <Breadcrumbs
          v-if="parents.length"
          class="mb-3"
          :parents="crumbParents"
          :current="current || title"
          testid="modal-breadcrumbs"
        />
        <div class="flex items-center justify-between mb-4 gap-3">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ title }}</h3>
          <button type="button" class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-200" data-testid="modal-close" @click="close">Close</button>
        </div>
        <slot />
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  title: { type: String, required: true },
  current: { type: String, default: '' },
  parents: { type: Array, default: () => [] },
  wide: { type: Boolean, default: false },
  scroll: { type: Boolean, default: true }
})
const emit = defineEmits(['close'])

const close = () => emit('close')
const crumbParents = computed(() => props.parents.map((parent) => ({
  ...parent,
  onClick: parent.onClick || close
})))
</script>
