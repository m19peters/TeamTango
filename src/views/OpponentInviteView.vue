<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 flex items-center justify-center px-4 py-12">
    <div class="card max-w-lg w-full">
      <Breadcrumbs class="mb-3" :parents="homeCrumbs" current="Claim this team" />
      <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100 mb-2">Claim this team</h1>
      <p v-if="loading" class="text-gray-600 dark:text-gray-300">Loading invite...</p>
      <div v-else-if="errorMessage && !invite" class="space-y-3">
        <p class="text-red-600 dark:text-red-300">{{ errorMessage }}</p>
        <router-link to="/" class="btn btn-secondary inline-flex">Back to home</router-link>
      </div>
      <div v-else-if="invite" class="space-y-4">
        <p class="text-gray-700 dark:text-gray-200">
          You were invited to claim <strong>{{ invite.team_name }}</strong>
          <span v-if="invite.scheduling_team_name"> after a game with {{ invite.scheduling_team_name }}</span>.
        </p>
        <p class="text-sm text-gray-600 dark:text-gray-300">Use this email: {{ invite.email }}</p>
        <p v-if="invite.status !== 'pending'" class="text-sm text-gray-600 dark:text-gray-300">This invite is {{ invite.status }}.</p>
        <div v-if="errorMessage" class="bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-800 text-red-700 dark:text-red-300 px-4 py-3 rounded">
          {{ errorMessage }}
        </div>
        <div v-if="successMessage" class="bg-green-50 dark:bg-green-950/40 border border-green-200 dark:border-green-800 text-green-700 dark:text-green-300 px-4 py-3 rounded">
          {{ successMessage }}
        </div>

        <div v-if="invite.status === 'pending' && authStore.isAuthenticated && !emailMatches" class="space-y-3">
          <p class="text-sm text-gray-700 dark:text-gray-200">
            You are signed in as {{ authStore.userEmail }}. Sign out and use {{ invite.email }} to claim this team.
          </p>
          <button type="button" class="btn btn-secondary" @click="signOutAndStay">Sign out</button>
        </div>

        <div v-else-if="invite.status === 'pending' && authStore.isAuthenticated" class="space-y-3">
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ claiming ? 'Claiming this team...' : 'Finishing your invite...' }}</p>
        </div>

        <form v-else-if="invite.status === 'pending' && !authStore.isAuthenticated" class="space-y-4" novalidate @submit.prevent="submitAccount">
          <p class="text-sm text-gray-600 dark:text-gray-300">
            {{ creatingAccount ? 'Choose a password for this email.' : 'Sign in with this email to claim the team.' }}
          </p>
          <div>
            <FormLabel html-for="opponent-invite-email">Email</FormLabel>
            <input id="opponent-invite-email" :value="invite.email" type="email" class="input-field mt-1" readonly />
          </div>
          <div>
            <FormLabel html-for="opponent-invite-password" required>Password</FormLabel>
            <input id="opponent-invite-password" v-model="password" type="password" class="input-field mt-1" />
          </div>
          <div v-if="creatingAccount">
            <FormLabel html-for="opponent-invite-confirm-password" required>Confirm password</FormLabel>
            <input id="opponent-invite-confirm-password" v-model="confirmPassword" type="password" class="input-field mt-1" autocomplete="new-password" />
          </div>
          <button type="submit" class="btn btn-primary w-full" :disabled="busy">
            {{ busy ? 'Please wait...' : (creatingAccount ? 'Create account and claim' : 'Sign in and claim') }}
          </button>
          <button type="button" class="w-full text-center text-sm text-primary-600 dark:text-primary-300" @click="creatingAccount = !creatingAccount">
            {{ creatingAccount ? 'I already have an account' : 'I need to create an account' }}
          </button>
        </form>

        <router-link v-else to="/teams" class="btn btn-secondary inline-flex">Go to Teams</router-link>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import FormLabel from '../components/FormLabel.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { friendlyAuthError } from '../utils/authMessages.js'

const route = useRoute()
const { homeCrumbs } = usePageBreadcrumbs()
const router = useRouter()
const authStore = useAuthStore()
const teamMembership = useTeamMembershipStore()

const loading = ref(true)
const claiming = ref(false)
const busy = ref(false)
const invite = ref(null)
const errorMessage = ref('')
const successMessage = ref('')
const password = ref('')
const confirmPassword = ref('')
const creatingAccount = ref(true)

const emailMatches = computed(() => {
  const signedIn = String(authStore.userEmail || '').trim().toLowerCase()
  const invited = String(invite.value?.email || '').trim().toLowerCase()
  return Boolean(signedIn && invited && signedIn === invited)
})

const loadInvite = async () => {
  loading.value = true
  errorMessage.value = ''
  const { data, error } = await supabase.rpc('get_opponent_invite_preview', { invite_token: route.params.token })
  loading.value = false
  const row = Array.isArray(data) ? data[0] : data
  if (error || !row) {
    errorMessage.value = 'This invite link is not valid.'
    return
  }
  invite.value = row
}

const claim = async () => {
  if (invite.value?.status !== 'pending' || !authStore.isAuthenticated || !emailMatches.value) return
  claiming.value = true
  const { error } = await supabase.rpc('claim_pending_opponent_invites')
  claiming.value = false
  if (error) {
    errorMessage.value = friendlyAuthError(error.message) || 'Could not claim this team. Please try again.'
    return
  }
  successMessage.value = 'Team claimed. Resolve it from Teams.'
  await teamMembership.load()
  router.push('/teams')
}

const submitAccount = async () => {
  busy.value = true
  errorMessage.value = ''
  if (!password.value) {
    busy.value = false
    errorMessage.value = 'Password is required.'
    return
  }
  if (creatingAccount.value && !confirmPassword.value) {
    busy.value = false
    errorMessage.value = 'Confirm password is required.'
    return
  }
  if (creatingAccount.value && password.value !== confirmPassword.value) {
    busy.value = false
    errorMessage.value = 'Passwords do not match.'
    return
  }
  if (creatingAccount.value && password.value.length < 6) {
    busy.value = false
    errorMessage.value = 'Password must be at least 6 characters long.'
    return
  }
  if (!creatingAccount.value && password.value.length < 6) {
    busy.value = false
    errorMessage.value = 'Password must be at least 6 characters long.'
    return
  }
  if (creatingAccount.value) {
    const created = await supabase.rpc('create_opponent_invite_account', {
      invite_token: route.params.token,
      new_password: password.value
    })
    if (created.error) {
      busy.value = false
      errorMessage.value = friendlyAuthError(created.error.message)
      return
    }
    if (created.data === 'exists') {
      creatingAccount.value = false
      errorMessage.value = 'An account already uses this email. Sign in with the password you already chose.'
      busy.value = false
      return
    }
  }
  const { error } = await authStore.signIn(invite.value.email, password.value)
  busy.value = false
  if (error) {
    errorMessage.value = friendlyAuthError(error.message)
    return
  }
  if (authStore.isAuthenticated) await claim()
}

const signOutAndStay = async () => {
  await authStore.signOut()
}

watch(() => authStore.isAuthenticated, (signedIn) => {
  if (signedIn) claim()
})

onMounted(async () => {
  await loadInvite()
  if (authStore.isAuthenticated) await claim()
})
</script>
