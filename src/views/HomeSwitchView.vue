<template>
  <div v-if="profileStore.loading || !profileStore.profile" class="min-h-screen bg-gray-50 dark:bg-slate-900 flex items-center justify-center">
    <p class="text-gray-600 dark:text-gray-300">Loading teams...</p>
  </div>
  <PlayerHomeView v-else-if="profileStore.isPlayerSide" />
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
