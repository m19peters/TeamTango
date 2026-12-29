<template>
  <TournamentCalendarView v-if="viewingAsTeamStore.currentKind === 'tournament'" />
  <CalendarView v-else />
</template>

<script setup>
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import CalendarView from './CalendarView.vue'
import TournamentCalendarView from './TournamentCalendarView.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
</script>
