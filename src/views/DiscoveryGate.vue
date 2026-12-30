<template>
  <TrainingDiscoverView v-if="showTrainingDiscover" />
  <DiscoveryView v-else />
</template>

<script setup>
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import DiscoveryView from './DiscoveryView.vue'
import TrainingDiscoverView from './TrainingDiscoverView.vue'

const route = useRoute()
const viewingAsTeamStore = useViewingAsTeamStore()
const showTrainingDiscover = computed(() => route.path === '/training/discover' || viewingAsTeamStore.currentKind === 'training')
</script>
