<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Calendar" />
      <div class="card space-y-3">
        <div class="flex items-center justify-between gap-3">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Calendar</h1>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ membership.isStaff ? 'Training events.' : 'Events your players are registered or wait-listed for.' }}</p>
          </div>
          <button v-if="membership.isHeadTrainer" type="button" class="btn btn-primary text-sm" data-testid="training-event-add" @click="openEditor()">+ Add</button>
        </div>
      </div>

      <TrainingEventCard v-for="event in visibleEvents" :key="event.id" :event="event" show-meta :testid="`training-event-${event.id}`">
        <template #actions>
          <div v-if="membership.isHeadTrainer" class="relative row-menu-root shrink-0 self-start" data-testid="training-event-menu" @click.stop>
            <button
              type="button"
              class="p-1 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
              :aria-label="`Event actions for ${event.event_date}`"
              :aria-expanded="openMenuId === event.id"
              aria-haspopup="menu"
              :data-testid="`training-event-menu-${event.id}`"
              @click="toggleMenu(event.id)"
            >
              <svg viewBox="0 0 24 24" class="w-5 h-5" fill="currentColor" aria-hidden="true">
                <circle cx="6" cy="12" r="1.6" />
                <circle cx="12" cy="12" r="1.6" />
                <circle cx="18" cy="12" r="1.6" />
              </svg>
            </button>
            <div
              v-if="openMenuId === event.id"
              class="absolute right-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
              role="menu"
              :data-testid="`training-event-menu-panel-${event.id}`"
            >
              <button
                type="button"
                class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
                role="menuitem"
                data-testid="training-event-edit"
                @click="editFromMenu(event)"
              >
                Edit
              </button>
              <button
                type="button"
                class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                role="menuitem"
                data-testid="training-event-delete"
                @click="remove(event)"
              >
                Delete
              </button>
            </div>
          </div>
          <button
            v-else-if="membership.isStaff"
            type="button"
            class="btn btn-secondary text-xs"
            @click="openEditor(event)"
          >
            Open
          </button>
        </template>
      </TrainingEventCard>
      <p v-if="!visibleEvents.length" class="card text-sm text-gray-600 dark:text-gray-300">No events yet.</p>
    </div>

    <TrainingEventEditor
      v-if="editorOpen && training"
      :training="training"
      :event="editing"
      @close="editorOpen = false"
      @saved="reload"
    />
    <ConfirmDialog
      v-if="eventToDelete"
      title="Delete event?"
      :message="`${formatTrainingDate(eventToDelete.event_date)} ${formatTrainingTime(eventToDelete.event_time)} will be removed.`"
      :parents="[{ label: 'Calendar', onClick: () => { eventToDelete = null } }]"
      current="Delete event"
      confirm-label="Delete"
      danger
      confirm-testid="confirm-delete-training-event"
      @cancel="eventToDelete = null"
      @confirm="confirmDelete"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import TrainingEventCard from '../components/TrainingEventCard.vue'
import TrainingEventEditor from '../components/TrainingEventEditor.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import { formatTrainingDate, formatTrainingTime } from '../utils/trainingFormat.js'

const viewingAsTeamStore = useViewingAsTeamStore()
const membership = useTrainingMembershipStore()
const manage = useTrainingManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const editorOpen = ref(false)
const editing = ref(null)
const openMenuId = ref(null)
const eventToDelete = ref(null)
const training = computed(() => viewingAsTeamStore.selectedTraining)
const visibleEvents = computed(() => {
  if (membership.isStaff) return manage.events
  return manage.events.filter(event => event.my_status === 'registered' || event.my_status === 'waitlisted')
})

const openEditor = (event = null) => {
  openMenuId.value = null
  editing.value = event
  editorOpen.value = true
}

const toggleMenu = (eventId) => {
  openMenuId.value = openMenuId.value === eventId ? null : eventId
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}

const editFromMenu = (event) => {
  openEditor(event)
}

const remove = (event) => {
  openMenuId.value = null
  eventToDelete.value = event
}

const confirmDelete = async () => {
  if (!eventToDelete.value) return
  const result = await manage.deleteEvent(eventToDelete.value.id)
  eventToDelete.value = null
  if (!result.error) await reload()
}

const reload = async () => {
  editorOpen.value = false
  openMenuId.value = null
  if (training.value?.id) await manage.loadEvents(training.value.id)
}

onMounted(() => {
  document.addEventListener('click', onDocumentClick)
  reload()
})
onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
watch(() => viewingAsTeamStore.selectedTrainingId, reload)
</script>
