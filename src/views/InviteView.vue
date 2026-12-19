<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 flex items-center justify-center px-4 py-12">
    <div class="card max-w-lg w-full">
      <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100 mb-2">Roster invite</h1>
      <p v-if="loading" class="text-gray-600 dark:text-gray-300">Loading invite...</p>
      <p v-else-if="errorMessage" class="text-red-600">{{ errorMessage }}</p>
      <div v-else-if="invite">
        <p class="text-gray-700 dark:text-gray-200 mb-4">
          You were invited as a {{ relationshipLabel }} for
          <strong>{{ invite.player_names || 'a player' }}</strong>
          <span v-if="invite.team_names"> on {{ invite.team_names }}</span>.
        </p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Invited email: {{ invite.email }}</p>
        <p v-if="invite.status !== 'pending'" class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          This invite is {{ invite.status }}.
        </p>
        <div v-if="!authStore.isAuthenticated" class="space-y-3">
          <p class="text-sm text-gray-600 dark:text-gray-300">Sign in or create a parent/guardian account with that email to accept.</p>
          <router-link :to="loginPath" class="btn btn-primary inline-flex">Sign in to accept</router-link>
        </div>
        <button
          v-else-if="invite.status === 'pending'"
          class="btn btn-primary"
          :disabled="accepting"
          @click="accept"
        >
          {{ accepting ? 'Accepting...' : 'Accept invite' }}
        </button>
        <router-link v-else to="/teams" class="btn btn-secondary inline-flex">Go to Home</router-link>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useProfileStore } from '../stores/profile.js'
import { useRosterStore } from '../stores/roster.js'

const route = useRoute()
const router = useRouter()
const authStore = useAuthStore()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()

const loading = ref(true)
const accepting = ref(false)
const invite = ref(null)
const errorMessage = ref('')

const loginPath = computed(() => `/login?redirect=${encodeURIComponent(route.fullPath)}&account=player`)

const relationshipLabel = computed(() => {
  if (invite.value?.relationship === 'player') return 'player'
  if (invite.value?.relationship === 'parent') return 'parent'
  return 'parent or guardian'
})

const loadInvite = async () => {
  loading.value = true
  errorMessage.value = ''
  const { data, error } = await rosterStore.previewInvite(route.params.token)
  loading.value = false
  if (error || !data) {
    errorMessage.value = error?.message || 'Invite not found.'
    return
  }
  invite.value = data
}

const accept = async () => {
  accepting.value = true
  const { error } = await rosterStore.acceptInvite(route.params.token)
  accepting.value = false
  if (!error) {
    await profileStore.loadProfile()
    router.push('/teams')
  }
}

onMounted(async () => {
  if (authStore.isAuthenticated) {
    await profileStore.loadProfile()
  }
  await loadInvite()
})
</script>
