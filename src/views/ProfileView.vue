<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-6">
      <ProfileEditor />

      <div class="card space-y-3">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Appearance</h2>
          <button type="button" class="btn btn-secondary text-sm" @click="themeStore.toggleTheme">
            {{ themeStore.isDark ? 'Light mode' : 'Dark mode' }}
          </button>
        </div>
        <button type="button" class="btn btn-secondary" @click="signOut">Sign out</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { useRouter } from 'vue-router'
import ProfileEditor from '../components/ProfileEditor.vue'
import { useThemeStore } from '../stores/theme.js'
import { useAuthStore } from '../stores/auth.js'
import { useNotificationStore } from '../stores/notifications.js'

const themeStore = useThemeStore()
const authStore = useAuthStore()
const notificationStore = useNotificationStore()
const router = useRouter()

const signOut = async () => {
  const result = await authStore.signOut()
  if (result.error) {
    notificationStore.error('Could not sign out', result.error.message || 'Please try again.')
    return
  }
  router.push('/')
}
</script>
