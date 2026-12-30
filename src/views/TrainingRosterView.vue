<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Roster" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Roster</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Players who have signed up for this training.</p>
        <input v-model="search" class="input-field" placeholder="Filter by player name" data-testid="training-roster-search" />
      </div>
      <button
        v-for="row in visibleRoster"
        :key="row.id"
        type="button"
        class="card w-full text-left flex items-center gap-3"
        :data-testid="`training-roster-${row.player_id}`"
        @click="selected = row.player"
      >
        <UserAvatar :src="row.player?.avatar_url" :name="playerDisplayName(row.player)" />
        <span class="font-medium">{{ playerDisplayName(row.player) }}</span>
      </button>
      <p v-if="!visibleRoster.length" class="card text-sm text-gray-600 dark:text-gray-300">No players match this filter.</p>
    </div>
    <TrainingPlayerModal
      v-if="selected && training"
      :training-id="training.id"
      :player="selected"
      @close="selected = null"
      @changed="onChanged"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import UserAvatar from '../components/UserAvatar.vue'
import TrainingPlayerModal from '../components/TrainingPlayerModal.vue'
import { playerDisplayName } from '../utils/trainingFormat.js'

const viewingAsTeamStore = useViewingAsTeamStore()
const manage = useTrainingManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const search = ref('')
const selected = ref(null)
const training = computed(() => viewingAsTeamStore.selectedTraining)
const visibleRoster = computed(() => {
  const query = search.value.trim().toLowerCase()
  return manage.roster.filter(row => !query || playerDisplayName(row.player).toLowerCase().includes(query))
})

const reload = async () => {
  if (training.value?.id) await manage.loadRoster(training.value.id)
}

const onChanged = async () => {
  selected.value = null
  await reload()
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, reload)
</script>
