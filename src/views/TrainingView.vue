<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-center justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Training</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Choose a training to open it, or search for one.</p>
        </div>
        <button type="button" class="btn btn-secondary text-sm whitespace-nowrap shrink-0" data-testid="training-show-all" @click="showAll = !showAll">
          {{ showAll ? 'Show current' : 'Show all' }}
        </button>
      </div>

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

    <div v-if="itemToDelete" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Training', onClick: () => { itemToDelete = null } }]"
          current="Delete training"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Delete training?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">{{ itemToDelete.name }} will be removed. This cannot be undone.</p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="itemToDelete = null">Cancel</button>
          <button type="button" class="btn flex-1 bg-red-600 text-white" :disabled="savingDelete" data-testid="confirm-delete-training" @click="confirmDelete">
            {{ savingDelete ? 'Deleting...' : 'Delete' }}
          </button>
        </div>
      </div>
    </div>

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
import Breadcrumbs from '../components/Breadcrumbs.vue'
import MembershipRow from '../components/MembershipRow.vue'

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
