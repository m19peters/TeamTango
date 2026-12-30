<template>
  <TrainingCalendarView v-if="viewingAsTeamStore.currentKind === 'training'" />
  <TournamentCalendarView v-else-if="viewingAsTeamStore.currentKind === 'tournament'" />
  <CalendarView v-else />
</template>

<script setup>
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import CalendarView from './CalendarView.vue'
import TournamentCalendarView from './TournamentCalendarView.vue'
import TrainingCalendarView from './TrainingCalendarView.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
</script>
