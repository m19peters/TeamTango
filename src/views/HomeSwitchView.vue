<template>
  <PlayerHomeView v-if="profileStore.isPlayerSide" />
  <TeamManagementView v-else />
</template>

<script setup>
import { onMounted } from 'vue'
import { useProfileStore } from '../stores/profile.js'
import PlayerHomeView from './PlayerHomeView.vue'
import TeamManagementView from './TeamManagementView.vue'

const profileStore = useProfileStore()

onMounted(() => {
  profileStore.loadProfile()
})
</script>
