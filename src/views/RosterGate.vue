<template>
  <TrainingRosterView v-if="viewingAsTeamStore.currentKind === 'training'" />
  <RosterView v-else />
</template>

<script setup>
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import RosterView from './RosterView.vue'
import TrainingRosterView from './TrainingRosterView.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
</script>
