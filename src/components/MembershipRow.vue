<template>
  <div
    class="w-full bg-white dark:bg-slate-800 rounded-2xl border border-gray-200 dark:border-slate-700 px-4 py-4 flex items-center gap-3"
    :class="{ 'opacity-75': item.inactive || hidden }"
    :data-testid="`${kind}-row-${item.id}`"
  >
    <button
      type="button"
      class="min-w-0 flex-1 text-left flex items-center gap-4"
      @click="emit('open', item)"
    >
      <div class="w-14 h-14 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
        <img v-if="item.logo" :src="item.logo" :alt="`${item.name} logo`" class="w-full h-full object-cover" />
        <span v-else>{{ item.name.charAt(0).toUpperCase() }}</span>
      </div>
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2 min-w-0">
          <p class="text-lg font-semibold text-gray-900 dark:text-gray-100 truncate">{{ item.name }}</p>
          <span v-if="item.inactive" class="shrink-0 text-xs px-2 py-1 rounded-full bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200">Inactive</span>
        </div>
        <p v-for="line in item.lines" :key="line" class="text-sm text-gray-500 dark:text-gray-400 truncate">{{ line }}</p>
        <p v-if="item.unofficial" class="text-xs font-medium text-amber-700 dark:text-amber-300">Unofficial</p>
      </div>
      <span v-if="unread" class="min-w-[18px] h-5 px-1 rounded-full bg-red-500 text-white text-[10px] leading-5 text-center">{{ unread }}</span>
    </button>
    <div class="relative row-menu-root shrink-0">
      <button
        type="button"
        class="p-2 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
        :aria-label="`${item.name} actions`"
        :aria-expanded="menuOpen"
        aria-haspopup="menu"
        :data-testid="`${kind}-row-menu`"
        @click.stop="emit('toggle-menu', item)"
      >
        <svg viewBox="0 0 24 24" class="w-5 h-5" fill="currentColor" aria-hidden="true">
          <circle cx="12" cy="6" r="1.6" />
          <circle cx="12" cy="12" r="1.6" />
          <circle cx="12" cy="18" r="1.6" />
        </svg>
      </button>
      <div
        v-if="menuOpen"
        class="absolute right-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg z-30 py-1"
        role="menu"
        :data-testid="`${kind}-row-menu-panel`"
        @click.stop
      >
        <button
          type="button"
          class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
          role="menuitem"
          :data-testid="`${kind}-copy-id`"
          @click="copyId"
        >
          Copy ID
        </button>
        <button
          v-if="!item.inactive"
          type="button"
          class="w-full text-left px-3 py-2 text-sm text-gray-800 dark:text-gray-100 hover:bg-gray-50 dark:hover:bg-slate-700"
          role="menuitem"
          :data-testid="`${kind}-hide`"
          @click="emit('toggle-hide', item)"
        >
          {{ hidden ? 'Show' : 'Hide' }}
        </button>
        <slot name="actions" />
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import { useNotificationStore } from '../stores/notifications.js'

const props = defineProps({
  kind: { type: String, required: true },
  item: { type: Object, required: true },
  hidden: { type: Boolean, default: false },
  menuOpen: { type: Boolean, default: false }
})
const emit = defineEmits(['open', 'toggle-menu', 'toggle-hide', 'close-menu'])

const feedStore = useFeedStore()
const notificationStore = useNotificationStore()
const unread = computed(() => feedStore.assignmentUnread(props.kind, props.item.id))

const copyId = async () => {
  emit('close-menu')
  await navigator.clipboard.writeText(props.item.code)
  notificationStore.success('Copied', `${props.item.name} ID copied.`)
}
</script>
