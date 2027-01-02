<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-6">
      <Breadcrumbs :parents="crumbs" current="Profile" />
      <ProfileEditor />
      <ProfileStripeSetup />

      <div class="card space-y-3">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Appearance</h2>
          <button type="button" class="btn btn-secondary text-sm" @click="themeStore.toggleTheme">
            {{ themeStore.isDark ? 'Light mode' : 'Dark mode' }}
          </button>
        </div>
        <button type="button" class="btn btn-secondary" @click="requestSignOut">Sign out</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, inject } from 'vue'
import ProfileEditor from '../components/ProfileEditor.vue'
import ProfileStripeSetup from '../components/ProfileStripeSetup.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { useThemeStore } from '../stores/theme.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'

const themeStore = useThemeStore()
const { profileCrumbs } = usePageBreadcrumbs()
const crumbs = computed(() => profileCrumbs())
const requestSignOut = inject('requestSignOut')
</script>
