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
          <div v-if="membership.isStaff" class="flex flex-col gap-2">
            <button type="button" class="btn btn-secondary text-xs" @click="openEditor(event)">{{ membership.isHeadTrainer ? 'Edit' : 'Open' }}</button>
            <button v-if="membership.isHeadTrainer" type="button" class="btn text-xs bg-red-100 text-red-700" @click="remove(event)">Delete</button>
          </div>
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
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import TrainingEventCard from '../components/TrainingEventCard.vue'
import TrainingEventEditor from '../components/TrainingEventEditor.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
const membership = useTrainingMembershipStore()
const manage = useTrainingManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const editorOpen = ref(false)
const editing = ref(null)
const training = computed(() => viewingAsTeamStore.selectedTraining)
const visibleEvents = computed(() => {
  if (membership.isStaff) return manage.events
  return manage.events.filter(event => event.my_status === 'registered' || event.my_status === 'waitlisted')
})

const openEditor = (event = null) => {
  editing.value = event
  editorOpen.value = true
}

const remove = async (event) => {
  const result = await manage.deleteEvent(event.id)
  if (!result.error) await reload()
}

const reload = async () => {
  editorOpen.value = false
  if (training.value?.id) await manage.loadEvents(training.value.id)
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, reload)
</script>
