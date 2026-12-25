<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
      <RankingsBrowse persist-for-user />
    </div>
  </div>
</template>

<script setup>
import { onMounted } from 'vue'
import { useAssignmentStore } from '../stores/assignments.js'
import { useFollowStore } from '../stores/follows.js'
import RankingsBrowse from '../components/RankingsBrowse.vue'

const assignmentStore = useAssignmentStore()
const followStore = useFollowStore()

onMounted(async () => {
  if (!assignmentStore.roles.length) {
    await assignmentStore.loadAll()
  }
  await followStore.loadFollows()
})
</script>
