<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900">
    <header v-if="!authStore.isAuthenticated" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 py-4 flex items-center justify-between gap-4">
        <div class="flex items-center gap-3">
          <BrandLogo class="h-12 w-20" />
          <p class="font-semibold text-gray-900 dark:text-gray-100">TeamTango</p>
        </div>
        <router-link to="/login" class="btn btn-primary">Log in</router-link>
      </div>
    </header>

    <main class="max-w-7xl mx-auto px-4 py-8 space-y-6">
      <h1 class="text-3xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
      <RankingsBrowse show-follow />
    </main>
  </div>
</template>

<script setup>
import { onMounted } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import BrandLogo from '../components/BrandLogo.vue'
import RankingsBrowse from '../components/RankingsBrowse.vue'

const authStore = useAuthStore()
const followStore = useFollowStore()

onMounted(async () => {
  if (authStore.isAuthenticated) {
    await followStore.loadFollows()
  }
})
</script>
