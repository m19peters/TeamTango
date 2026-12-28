<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Feed" />
      <TournamentFeed
        v-if="tournament"
        :tournament-id="tournament.id"
        :can-post="assignmentStore.isTournamentStaff"
        :event-kind="tournament.event_kind"
      />
      <div v-if="showThreads" class="space-y-3" data-testid="tournament-team-threads">
        <div class="card">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Team threads</h2>
          <p class="text-sm text-gray-600 dark:text-gray-300">Private staff posts with each team. Players and guardians see public posts only.</p>
        </div>
        <InquiryList kind="tournament" :owner-id="tournament.id" event-kind="tournament" />
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, watch } from 'vue'
import { useAssignmentStore } from '../stores/assignments.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import TournamentFeed from '../components/TournamentFeed.vue'
import InquiryList from '../components/InquiryList.vue'

const assignmentStore = useAssignmentStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const showThreads = computed(() => assignmentStore.isStaff && assignmentStore.currentKind === 'tournament')

onMounted(() => viewingAsTeamStore.validateSelection())
watch(() => viewingAsTeamStore.selectedTournamentId, () => viewingAsTeamStore.validateSelection())
</script>
