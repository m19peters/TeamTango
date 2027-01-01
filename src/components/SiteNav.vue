<template>
  <nav aria-label="Main" class="space-y-1">
    <div role="group" :aria-labelledby="headingId">
      <p :id="headingId" class="px-3 pt-1 pb-1 text-sm font-semibold text-gray-500 dark:text-gray-400">My</p>
      <div class="ml-3 pl-2 space-y-1 border-l border-gray-200 dark:border-slate-700">
        <a
          v-for="item in myItems"
          :key="item.to"
          :href="item.to"
          :class="itemClass(item)"
          :aria-current="(item.to === '/help' ? route.path === '/help' || route.path.startsWith('/help/') : route.path === item.to) ? 'page' : undefined"
          @click="go($event, item.to)"
        >
          <span>{{ item.label }}</span>
        </a>
      </div>
    </div>
    <div class="pt-2 space-y-1">
      <a
        v-for="item in otherItems"
        :key="item.to"
        :href="item.to"
        :class="itemClass(item)"
        :aria-current="(item.to === '/help' ? route.path === '/help' || route.path.startsWith('/help/') : route.path === item.to) ? 'page' : undefined"
        @click="go($event, item.to)"
      >
        <span>{{ item.label }}</span>
        <span v-if="item.to === '/feed' && feedStore.forYouUnread" class="min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4 text-center">{{ feedStore.forYouUnread > 99 ? '99+' : feedStore.forYouUnread }}</span>
      </a>
    </div>
  </nav>
</template>

<script setup>
import { useId } from 'vue'
import { useRoute } from 'vue-router'
import { useFeedStore } from '../stores/feeds.js'

const props = defineProps({
  touch: { type: Boolean, default: false }
})
const emit = defineEmits(['navigate'])

const route = useRoute()
const feedStore = useFeedStore()
const headingId = useId()

const myItems = [
  { to: '/teams', label: 'Teams' },
  { to: '/tournaments', label: 'Tournaments' },
  { to: '/training', label: 'Training' }
]
const otherItems = [
  { to: '/feed', label: 'Feed' },
  { to: '/rankings', label: 'Rankings' },
  { to: '/help', label: 'Help' }
]

const itemClass = (item) => [
  'w-full text-left px-3 rounded-lg text-sm flex items-center justify-between',
  props.touch ? 'py-3 font-medium' : 'py-2',
  (item.to === '/help' ? route.path === '/help' || route.path.startsWith('/help/') : route.path === item.to)
    ? 'bg-primary-50 text-primary-700 dark:bg-primary-900/50 dark:text-primary-200'
    : 'text-gray-700 dark:text-gray-200 hover:bg-gray-100 dark:hover:bg-slate-700'
]

const go = (event, to) => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return
  event.preventDefault()
  emit('navigate', to)
}
</script>
