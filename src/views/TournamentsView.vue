<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-center justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Tournaments</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Choose a tournament to open it.</p>
        </div>
        <button type="button" class="btn btn-secondary text-sm whitespace-nowrap shrink-0" data-testid="tournaments-show-all" @click="showAll = !showAll">
          {{ showAll ? 'Show current' : 'Show all' }}
        </button>
      </div>

      <div class="flex flex-wrap items-start gap-2">
        <button type="button" class="btn btn-primary text-sm" data-testid="tournaments-add" @click="openCreate = true">
          Add
        </button>
      </div>

      <p v-if="membership.loading" class="text-gray-600 dark:text-gray-300">Loading tournaments...</p>

      <MembershipRow
        v-for="item in visibleTournaments"
        :key="item.id"
        kind="tournament"
        :item="item"
        :hidden="membership.isHidden(item.id)"
        :menu-open="openMenuId === item.id"
        @open="openTournament"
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
            data-testid="tournament-delete"
            @click="askDelete(item)"
          >
            Delete
          </button>
        </template>
      </MembershipRow>

      <div v-if="!membership.loading && visibleTournaments.length === 0" class="text-center py-10">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No tournaments yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Use Add to create a tournament.</p>
      </div>
    </div>

    <div v-if="itemToDelete" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-md w-full p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Tournaments', onClick: () => { itemToDelete = null } }]"
          current="Delete tournament"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">Delete tournament?</h3>
        <p class="text-gray-600 dark:text-gray-300 mb-6">
          {{ itemToDelete.name }} will be removed. This cannot be undone.
        </p>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="itemToDelete = null">Cancel</button>
          <button type="button" class="btn flex-1 bg-red-600 text-white" :disabled="savingDelete" data-testid="confirm-delete-tournament" @click="confirmDelete">
            {{ savingDelete ? 'Deleting...' : 'Delete' }}
          </button>
        </div>
      </div>
    </div>

    <TournamentEditorModal v-if="openCreate" @close="openCreate = false" @saved="onCreated" />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useFeedStore } from '../stores/feeds.js'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import MembershipRow from '../components/MembershipRow.vue'
import { isTraining } from '../utils/eventKind.js'

const router = useRouter()
const membership = useTournamentMembershipStore()
const tournamentStore = useTournamentStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const feedStore = useFeedStore()

const showAll = ref(false)
const openMenuId = ref(null)
const openCreate = ref(false)
const itemToDelete = ref(null)
const savingDelete = ref(false)

const tournaments = computed(() => tournamentStore.tournaments
  .filter(tournament => !isTraining(tournament))
  .map((tournament) => {
    const role = membership.roleFor(tournament.id)
    const dates = tournament.start_date && tournament.end_date ? `${tournament.start_date} to ${tournament.end_date}` : ''
    return {
      id: tournament.id,
      name: tournament.name,
      logo: null,
      code: tournament.join_code || tournament.id,
      canDelete: role === 'director' || role === 'staff',
      lines: [role || 'staff', tournament.sports?.name, dates, tournament.published === false ? 'Unpublished' : ''].filter(Boolean)
    }
  }))

const visibleTournaments = computed(() => tournaments.value.filter(item => showAll.value || !membership.isHidden(item.id)))

const openTournament = (item) => {
  viewingAsTeamStore.setViewingAsTeam(null)
  viewingAsTeamStore.setViewingAsTournament(item.id)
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
  const result = await tournamentStore.deleteTournament(itemToDelete.value.id)
  savingDelete.value = false
  if (!result.error) {
    if (viewingAsTeamStore.selectedTournamentId === itemToDelete.value.id) {
      viewingAsTeamStore.setViewingAsTournament(null)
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
