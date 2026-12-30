<template>
  <TrainingHomeView v-if="viewingAsTeamStore.currentKind === 'training'" />
  <TournamentHomeView v-else-if="viewingAsTeamStore.currentKind === 'tournament'" />
  <TeamHomeView v-else-if="viewingAsTeamStore.currentKind === 'team'" />
  <div v-else class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-2 md:py-6">
      <div class="card text-center py-10">
        <p class="text-gray-700 dark:text-gray-200">Choose a team or tournament first.</p>
        <div class="mt-4 flex justify-center gap-2">
          <router-link to="/teams" class="btn btn-primary inline-flex">Open Teams</router-link>
          <router-link to="/tournaments" class="btn btn-secondary inline-flex">Open Tournaments</router-link>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import TeamHomeView from './TeamHomeView.vue'
import TournamentHomeView from './TournamentHomeView.vue'
import TrainingHomeView from './TrainingHomeView.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
</script>
