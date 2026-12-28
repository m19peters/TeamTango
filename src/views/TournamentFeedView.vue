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
      <TournamentTeamThreads
        v-if="showThreads && tournament"
        :tournament-id="tournament.id"
      />
      <InquiryList
        v-if="assignmentStore.isTournamentStaff && tournament"
        kind="tournament"
        :owner-id="tournament.id"
        event-kind="tournament"
        pre-registration-only
      />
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
import TournamentTeamThreads from '../components/TournamentTeamThreads.vue'
import InquiryList from '../components/InquiryList.vue'

const assignmentStore = useAssignmentStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const showThreads = computed(() => assignmentStore.isStaff && assignmentStore.currentKind === 'tournament')

onMounted(() => viewingAsTeamStore.validateSelection())
watch(() => viewingAsTeamStore.selectedTournamentId, () => viewingAsTeamStore.validateSelection())
</script>
