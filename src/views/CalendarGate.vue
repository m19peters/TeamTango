<template>
  <TournamentCalendarView v-if="assignmentStore.currentKind === 'tournament'" />
  <CalendarView v-else />
</template>

<script setup>
import { useAssignmentStore } from '../stores/assignments.js'
import CalendarView from './CalendarView.vue'
import TournamentCalendarView from './TournamentCalendarView.vue'

const assignmentStore = useAssignmentStore()
</script>
