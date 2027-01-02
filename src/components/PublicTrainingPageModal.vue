<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4"
      data-testid="public-training-page-modal"
      @click.self="close"
    >
      <div
        class="bg-gray-50 dark:bg-slate-900 rounded-2xl max-w-3xl w-full max-h-[90vh] overflow-y-auto shadow-2xl"
        role="dialog"
        aria-modal="true"
        :aria-label="dialogLabel"
      >
        <div class="sticky top-0 z-10 flex items-center justify-between gap-3 px-4 py-3 bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
          <Breadcrumbs
            :parents="crumbs"
            :current="dialogLabel"
            testid="modal-breadcrumbs"
          />
          <button
            type="button"
            class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300"
            aria-label="Close training page"
            data-testid="public-training-page-close"
            @click="close"
          >
            <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
            </svg>
          </button>
        </div>
        <div class="p-4">
          <PublicTrainingPage :training-id="trainingId" />
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
import { computed, onMounted, onUnmounted } from 'vue'
import PublicTrainingPage from './PublicTrainingPage.vue'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  trainingId: { type: String, required: true },
  trainingName: { type: String, default: '' },
  backLabel: { type: String, required: true },
  ancestors: { type: Array, default: () => [] }
})

const emit = defineEmits(['close'])
const dialogLabel = computed(() => props.trainingName || 'Training page')
const close = () => emit('close')

const crumbs = computed(() => [
  ...props.ancestors.map(ancestor => ({
    label: ancestor.label,
    onClick: () => {
      close()
      ancestor.onClick?.()
    }
  })),
  { label: props.backLabel, onClick: close }
])

const onKeydown = (event) => {
  if (event.key === 'Escape') close()
}

onMounted(() => {
  document.body.style.overflow = 'hidden'
  window.addEventListener('keydown', onKeydown)
})

onUnmounted(() => {
  document.body.style.overflow = document.documentElement.classList.contains('signed-in-shell') ? 'hidden' : ''
  window.removeEventListener('keydown', onKeydown)
})
</script>
