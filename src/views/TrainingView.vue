<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <ListPageHeader
        title="Training"
        subtitle="Choose a training to open it, or search for one."
        :show-all="showAll"
        show-all-testid="training-show-all"
        @toggle-show-all="showAll = !showAll"
      />

      <div class="flex flex-wrap items-start gap-2">
        <button type="button" class="btn btn-primary text-sm" data-testid="training-add" @click="openCreate = true">Add</button>
        <router-link to="/training/discover" class="btn btn-secondary text-sm" data-testid="training-search">Search</router-link>
      </div>

      <p v-if="membership.loading" class="text-gray-600 dark:text-gray-300">Loading trainings...</p>

      <MembershipRow
        v-for="item in visibleTrainings"
        :key="item.id"
        kind="training"
        :item="item"
        :hidden="membership.isHidden(item.id)"
        :menu-open="openMenuId === item.id"
        @open="openTraining"
        @toggle-menu="toggleRowMenu"
        @toggle-hide="toggleHide"
        @close-menu="openMenuId = null"
      >
        <template #actions>
          <button
            v-if="item.canDelete"
            type="button"
            class="w-full text-left px-3 py-2 text-sm text-red-700 dark:text-red-300 hover:bg-gray-50 dark:hover:bg-slate-700"
            role="menuitem"
            data-testid="training-delete"
            @click="askDelete(item)"
          >
            Delete
          </button>
        </template>
      </MembershipRow>

      <div v-if="!membership.loading && visibleTrainings.length === 0" class="text-center py-10">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No trainings yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Use Add to create a training, or Search to find one.</p>
      </div>
    </div>

    <ConfirmDialog
      v-if="itemToDelete"
      title="Delete training?"
      :message="`${itemToDelete.name} will be removed. This cannot be undone.`"
      :parents="[{ label: 'Training', onClick: () => { itemToDelete = null } }]"
      current="Delete training"
      confirm-label="Delete"
      busy-label="Deleting..."
      :busy="savingDelete"
      danger
      confirm-testid="confirm-delete-training"
      @cancel="itemToDelete = null"
      @confirm="confirmDelete"
    />

    <TrainingEditorModal v-if="openCreate" @close="openCreate = false" @saved="onCreated" />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useFeedStore } from '../stores/feeds.js'
import TrainingEditorModal from '../components/TrainingEditorModal.vue'
import MembershipRow from '../components/MembershipRow.vue'
import ListPageHeader from '../components/ListPageHeader.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'

const router = useRouter()
const membership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const feedStore = useFeedStore()

const showAll = ref(false)
const openMenuId = ref(null)
const openCreate = ref(false)
const itemToDelete = ref(null)
const savingDelete = ref(false)

const trainings = computed(() => trainingStore.trainings.map((training) => {
  const role = membership.roleFor(training.id)
  return {
    id: training.id,
    name: training.name,
    logo: training.logo_url,
    code: training.join_code || training.id,
    canDelete: role === 'head_trainer',
    lines: [roleLabel(role), training.sports?.name].filter(Boolean)
  }
}))

const visibleTrainings = computed(() => trainings.value.filter(item => showAll.value || !membership.isHidden(item.id)))

const roleLabel = (role) => {
  if (role === 'head_trainer') return 'Head trainer'
  if (role === 'trainer') return 'Trainer'
  return role || ''
}

const openTraining = (item) => {
  viewingAsTeamStore.setViewingAsTraining(item.id)
  router.push('/home')
}

const toggleRowMenu = (item) => {
  openMenuId.value = openMenuId.value === item.id ? null : item.id
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}

const toggleHide = async (item) => {
  openMenuId.value = null
  await membership.setHidden(item.id, !membership.isHidden(item.id))
}

const askDelete = (item) => {
  openMenuId.value = null
  itemToDelete.value = item
}

const confirmDelete = async () => {
  if (!itemToDelete.value) return
  savingDelete.value = true
  const result = await trainingStore.deleteTraining(itemToDelete.value.id)
  savingDelete.value = false
  if (!result.error) {
    if (viewingAsTeamStore.selectedTrainingId === itemToDelete.value.id) {
      viewingAsTeamStore.setViewingAsTraining(null)
    }
    itemToDelete.value = null
    await membership.load()
  }
}

const onCreated = async () => {
  openCreate.value = false
  await membership.load()
}

onMounted(async () => {
  document.addEventListener('click', onDocumentClick)
  await membership.load()
  await feedStore.loadUnread()
})

onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
</script>
