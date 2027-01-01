<template>
  <div
    ref="list"
    class="flex flex-nowrap gap-1 overflow-x-auto overscroll-x-contain border-b border-gray-200 dark:border-slate-700 -mx-1 px-1"
    :data-testid="testid"
    role="tablist"
    :aria-label="label"
  >
    <button
      v-for="tab in tabs"
      :key="tab.id"
      type="button"
      role="tab"
      class="shrink-0 px-3 py-2 text-sm font-medium border-b-2 -mb-px whitespace-nowrap"
      :class="modelValue === tab.id
        ? 'border-primary-600 text-primary-700 dark:text-primary-300'
        : 'border-transparent text-gray-600 dark:text-gray-300'"
      :aria-selected="modelValue === tab.id"
      :data-testid="tabTestid(tab.id)"
      @click="$emit('update:modelValue', tab.id)"
    >
      {{ tab.label }}
    </button>
  </div>
</template>

<script setup>
import { ref } from 'vue'

const props = defineProps({
  tabs: { type: Array, required: true },
  modelValue: { type: String, required: true },
  label: { type: String, default: 'Home' },
  testid: { type: String, default: 'home-tabs' },
  tabPrefix: { type: String, default: 'home-tab' }
})
defineEmits(['update:modelValue'])
const list = ref(null)
const tabTestid = (id) => `${props.tabPrefix}-${id}`
defineExpose({ list })
</script>
