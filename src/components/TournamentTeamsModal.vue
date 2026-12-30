<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4"
      data-testid="tournament-teams-modal"
      @click.self="$emit('close')"
    >
      <div
        class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full max-h-[85vh] overflow-hidden shadow-2xl flex flex-col"
        role="dialog"
        aria-modal="true"
        aria-label="Selected teams"
      >
        <div class="shrink-0 px-4 pt-3">
          <Breadcrumbs :parents="crumbs" current="Teams" testid="modal-breadcrumbs" />
        </div>
        <div class="shrink-0 px-4 pt-2 pb-3 flex items-start justify-between gap-3">
          <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ heading }}</h3>
          <button
            type="button"
            class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300"
            aria-label="Close teams"
            data-testid="tournament-teams-modal-close"
            @click="$emit('close')"
          >
            <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
            </svg>
          </button>
        </div>
        <ul class="px-4 pb-4 overflow-y-auto min-h-0 divide-y divide-gray-100 dark:divide-slate-700" data-testid="tournament-teams-modal-list">
          <li v-for="team in teams" :key="team.id" class="py-2 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm">
            <TeamNameLink :team-id="team.id" :name="team.name" />
            <span class="text-xs text-gray-500">{{ team.detail }}</span>
            <span v-if="team.withdrawn" class="text-xs text-gray-500">(withdrawn)</span>
            <button
              v-if="canMessage && !team.withdrawn"
              type="button"
              class="ml-auto text-sm text-primary-700 dark:text-primary-300 underline"
              :data-testid="`tournament-teams-modal-message-${team.id}`"
              @click="$emit('message', team.id)"
            >Message</button>
          </li>
        </ul>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
import { computed, inject, onMounted, onUnmounted } from 'vue'
import Breadcrumbs from './Breadcrumbs.vue'
import TeamNameLink from './TeamNameLink.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'

const props = defineProps({
  teams: { type: Array, default: () => [] },
  canMessage: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'message'])

const { assignmentCrumbs } = usePageBreadcrumbs()
const feedContext = inject('feedTeamLinkContext', null)
const crumbs = computed(() => {
  const ancestors = (feedContext?.ancestors || []).map(ancestor => ({
    label: ancestor.label,
    onClick: () => {
      emit('close')
      ancestor.onClick?.()
    }
  }))
  return [
    ...ancestors,
    {
      label: assignmentCrumbs.value[1]?.label || feedContext?.backLabel || 'Tournament',
      onClick: () => emit('close')
    }
  ]
})
const heading = computed(() => `${props.teams.length} ${props.teams.length === 1 ? 'team' : 'teams'}`)

const onKeydown = (event) => {
  if (event.key === 'Escape') emit('close')
}
onMounted(() => window.addEventListener('keydown', onKeydown))
onUnmounted(() => window.removeEventListener('keydown', onKeydown))
</script>
