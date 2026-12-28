<template>
  <nav
    v-if="parents.length"
    class="flex items-center gap-1 min-w-0 text-sm text-left"
    aria-label="Breadcrumb"
    :data-testid="testid"
  >
    <template v-for="(parent, index) in parents" :key="index">
      <a
        v-if="parent.to"
        :href="router.resolve(parent.to).href"
        :class="[linkClass, sizeClass(index)]"
        :title="parent.label"
        :style="{ flexShrink: parentShrink(parent, index) }"
        :data-testid="linkTestid(index)"
        @click="follow($event, parent)"
      >{{ parent.label }}</a>
      <button
        v-else
        type="button"
        :class="[linkClass, sizeClass(index)]"
        :title="parent.label"
        :style="{ flexShrink: parentShrink(parent, index) }"
        :data-testid="linkTestid(index)"
        @click="parent.onClick?.()"
      >{{ parent.label }}</button>
      <span class="shrink-0 text-gray-400" :class="collapseClass(index)" aria-hidden="true">/</span>
    </template>
    <span
      class="min-w-0 truncate text-gray-700"
      :style="{ flexShrink: shrinkFor(current) }"
      :class="light ? '' : 'dark:text-gray-200'"
      :title="current"
      aria-current="page"
    >{{ current }}</span>
  </nav>
</template>

<script setup>
import { computed } from 'vue'
import { useRouter } from 'vue-router'

const props = defineProps({
  // Each parent: { label, to?, onClick? }
  parents: { type: Array, default: () => [] },
  current: { type: String, default: '' },
  testid: { type: String, default: 'breadcrumbs' },
  backTestid: { type: String, default: 'breadcrumb-back' },
  light: { type: Boolean, default: false }
})

const router = useRouter()

const linkClass = computed(() => [
  'text-primary-700 hover:underline text-left',
  props.light ? '' : 'dark:text-primary-300'
])

// On a phone, deep trails keep only the first and the nearest parent.
const collapseClass = (index) => (index > 0 && index < props.parents.length - 1 ? 'max-sm:hidden' : '')

const sizeClass = (index) => {
  if (props.parents.length > 1 && index === 0) return 'max-w-[40%] truncate'
  return ['min-w-0 truncate', collapseClass(index)]
}

// Longer labels give up space first, so short ones stay readable.
const shrinkFor = (label) => Math.max(1, String(label || '').length - 8) ** 2

const parentShrink = (parent, index) => {
  const last = props.parents.length - 1
  if (index === 0 && last > 0) return 0
  return shrinkFor(parent.label) * (index === last ? 0.25 : 1)
}

const linkTestid = (index) => (index === props.parents.length - 1 ? props.backTestid : 'breadcrumb-link')

const follow = (event, parent) => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return
  event.preventDefault()
  if (parent.onClick) parent.onClick()
  else router.push(parent.to)
}
</script>
