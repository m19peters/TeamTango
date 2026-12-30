<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 z-[9990] flex items-center justify-center p-4 bg-black/40"
      data-testid="follower-summary-modal"
      @click.self="close"
    >
      <div
        class="bg-white dark:bg-slate-800 rounded-xl max-w-md w-full max-h-[90dvh] shadow-xl flex flex-col overflow-hidden"
        role="dialog"
        aria-modal="true"
        aria-labelledby="follower-summary-title"
      >
        <div class="shrink-0 px-6 pt-5 pb-3 space-y-3">
          <Breadcrumbs
            :parents="crumbs"
            :current="title"
            testid="follower-summary-breadcrumb"
            back-testid="follower-summary-back"
          />
          <h3 id="follower-summary-title" class="text-lg font-semibold text-gray-900 dark:text-gray-100 break-words">{{ title }}</h3>
          <div v-if="assignments.length" class="space-y-2">
            <label for="follower-summary-search" class="block text-sm font-medium text-gray-700 dark:text-gray-300">Teams, tournaments, and trainings</label>
            <input
              id="follower-summary-search"
              v-model="search"
              type="search"
              class="input-field"
              placeholder="Search teams and tournaments"
              aria-label="Search teams and tournaments"
              data-testid="follower-summary-search"
            />
          </div>
        </div>

        <div class="flex-1 min-h-0 overflow-y-auto overscroll-contain px-6 pb-3 space-y-2" data-testid="follower-summary-list">
          <p v-if="loading" class="text-sm text-gray-500">Loading follower...</p>
          <p v-else-if="errorMessage" class="text-sm text-red-600">{{ errorMessage }}</p>
          <template v-else>
            <div
              v-for="(assignment, index) in filteredAssignments"
              :key="`${assignment.kind}-${assignment.name}-${assignment.role}-${index}`"
              class="rounded-lg border border-gray-200 dark:border-slate-600 p-3"
              data-testid="follower-summary-assignment"
            >
              <p class="font-medium text-gray-900 dark:text-gray-100 break-words">{{ assignment.name }}</p>
              <p class="text-sm text-gray-500 dark:text-gray-400">{{ assignmentLabel(assignment) }}</p>
            </div>
            <p v-if="!assignments.length" class="text-sm text-gray-500">No teams or tournaments.</p>
            <p v-else-if="!filteredAssignments.length" class="text-sm text-gray-500" data-testid="follower-summary-no-match">No teams or tournaments match your search.</p>
          </template>
        </div>

        <div class="shrink-0 px-6 pt-2 pb-5">
          <button type="button" class="btn btn-secondary w-full" data-testid="follower-summary-close" @click="close">Close</button>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { seasonLabel } from '../data/seasonOptions.js'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  userId: { type: String, default: '' },
  name: { type: String, default: '' },
  backLabel: { type: String, default: '' },
  ancestors: { type: Array, default: () => [] }
})
const emit = defineEmits(['close'])

const summary = ref(null)
const loading = ref(false)
const errorMessage = ref('')
const search = ref('')

const title = computed(() => summary.value?.display_name || props.name || 'Follower')
const assignments = computed(() => summary.value?.assignments || [])

const assignmentLabel = (assignment) => {
  const kindLabel = assignment.kind === 'tournament' ? 'Tournament' : assignment.kind === 'training' ? 'Training' : 'Team'
  const parts = [kindLabel, assignment.role]
  if (assignment.kind === 'team') parts.push(seasonLabel(assignment))
  return parts.filter(Boolean).join(', ')
}

const filteredAssignments = computed(() => {
  const query = search.value.trim().toLowerCase()
  if (!query) return assignments.value
  return assignments.value.filter(assignment =>
    `${assignment.name || ''} ${assignmentLabel(assignment)}`.toLowerCase().includes(query)
  )
})

const load = async (userId) => {
  summary.value = null
  errorMessage.value = ''
  search.value = ''
  if (!userId) return
  loading.value = true
  const { data, error } = await supabase.rpc('get_follower_summary', { p_user_id: userId })
  if (userId !== props.userId) return
  loading.value = false
  if (error) {
    errorMessage.value = error.message
    return
  }
  summary.value = data
}

watch(() => props.userId, load, { immediate: true })

const close = () => emit('close')

const crumbs = computed(() => {
  if (!props.backLabel) return []
  const ancestors = props.ancestors.map(ancestor => ({
    label: ancestor.label,
    onClick: () => {
      close()
      ancestor.onClick?.()
    }
  }))
  return [...ancestors, { label: props.backLabel, onClick: close }]
})

const onKeydown = (event) => {
  if (event.key === 'Escape') close()
}

onMounted(() => window.addEventListener('keydown', onKeydown))
onUnmounted(() => window.removeEventListener('keydown', onKeydown))
</script>
