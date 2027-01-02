<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 flex items-center justify-center px-4 py-12">
    <div class="card max-w-lg w-full">
      <Breadcrumbs class="mb-3" :parents="homeCrumbs" current="Join this player" />
      <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100 mb-2">Join this player</h1>
      <p v-if="loading" class="text-gray-600 dark:text-gray-300">Loading invite...</p>
      <div v-else-if="errorMessage && !invite" class="space-y-3">
        <p class="text-red-600 dark:text-red-300">{{ errorMessage }}</p>
        <router-link to="/" class="btn btn-secondary inline-flex">Back to home</router-link>
      </div>
      <div v-else-if="invite">
        <p class="text-gray-700 dark:text-gray-200 mb-4">
          You were invited as a {{ relationshipLabel }} for
          <strong>{{ invite.player_names || 'a player' }}</strong>
          <span v-if="invite.team_names"> on {{ invite.team_names }}</span>.
        </p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Use this email: {{ invite.email }}</p>
        <p v-if="invite.status !== 'pending'" class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          This invite is {{ invite.status }}.
        </p>

        <div v-if="errorMessage" class="mb-4 bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-800 text-red-700 dark:text-red-300 px-4 py-3 rounded">
          {{ errorMessage }}
        </div>
        <div v-if="successMessage" class="mb-4 bg-green-50 dark:bg-green-950/40 border border-green-200 dark:border-green-800 text-green-700 dark:text-green-300 px-4 py-3 rounded">
          {{ successMessage }}
        </div>

        <div v-if="invite.status === 'pending' && waitingForEmail" class="space-y-3">
          <p class="text-sm text-gray-700 dark:text-gray-200">
            Confirm <strong>{{ invite.email }}</strong> with the newest email, then come back to this same invite link.
            Older confirmation or invite emails will not finish this.
          </p>
          <button type="button" class="btn btn-primary" :disabled="busy" @click="resendConfirmation">
            {{ busy ? 'Please wait...' : 'Resend confirmation email' }}
          </button>
        </div>

        <div v-else-if="invite.status === 'pending' && authStore.isAuthenticated && !emailMatches" class="space-y-3">
          <p class="text-sm text-gray-700 dark:text-gray-200">
            You are signed in as {{ authStore.userEmail }}. Sign out and use {{ invite.email }} to accept this invite.
          </p>
          <button type="button" class="btn btn-secondary" :disabled="busy" @click="signOutAndStay">
            Sign out
          </button>
        </div>

        <div v-else-if="invite.status === 'pending' && authStore.isAuthenticated" class="space-y-3">
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ accepting ? 'Joining this player...' : 'Finishing your invite...' }}</p>
          <button v-if="!accepting && errorMessage" type="button" class="btn btn-primary" @click="retryAccept">
            Try again
          </button>
        </div>

        <form v-else-if="invite.status === 'pending' && !authStore.isAuthenticated" class="space-y-4" novalidate @submit.prevent="submitAccount">
          <p class="text-sm text-gray-600 dark:text-gray-300">
            {{ creatingAccount ? 'Choose a password for this email. After that, you are linked to the player.' : 'Sign in with this email and you will be linked to the player.' }}
          </p>
          <div>
            <FormLabel html-for="invite-email">Email</FormLabel>
            <input id="invite-email" :value="invite.email" type="email" class="input-field mt-1" readonly />
          </div>
          <div>
            <FormLabel html-for="invite-password" required>Password</FormLabel>
            <input
              id="invite-password"
              v-model="password"
              type="password"
              class="input-field mt-1"
              :autocomplete="creatingAccount ? 'new-password' : 'current-password'"
              placeholder="Enter your password"
            />
          </div>
          <div v-if="creatingAccount">
            <FormLabel html-for="invite-confirm-password" required>Confirm password</FormLabel>
            <input
              id="invite-confirm-password"
              v-model="confirmPassword"
              type="password"
              class="input-field mt-1"
              autocomplete="new-password"
              placeholder="Confirm your password"
            />
          </div>
          <button type="submit" class="btn btn-primary w-full" :disabled="busy">
            {{ busy ? 'Please wait...' : (creatingAccount ? 'Create account and join' : 'Sign in and join') }}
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
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import FormLabel from '../components/FormLabel.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { useProfileStore } from '../stores/profile.js'
import { useRosterStore } from '../stores/roster.js'
import { friendlyAuthError, readAuthLinkError } from '../utils/authMessages.js'

const route = useRoute()
const { homeCrumbs } = usePageBreadcrumbs()
const router = useRouter()
const authStore = useAuthStore()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()

const loading = ref(true)
const accepting = ref(false)
const busy = ref(false)
const invite = ref(null)
const errorMessage = ref('')
const successMessage = ref('')
const password = ref('')
const confirmPassword = ref('')
const creatingAccount = ref(true)
const waitingForEmail = ref(false)
const acceptStarted = ref(false)

const relationshipLabel = computed(() => {
  if (invite.value?.relationship === 'player') return 'player'
  if (invite.value?.relationship === 'parent') return 'parent'
  return 'parent or guardian'
})

const emailMatches = computed(() => {
  const signedIn = String(authStore.userEmail || '').trim().toLowerCase()
  const invited = String(invite.value?.email || '').trim().toLowerCase()
  return Boolean(signedIn && invited && signedIn === invited)
})

const invitePath = computed(() => route.fullPath)

const loadInvite = async () => {
  loading.value = true
  errorMessage.value = ''
  const { data, error } = await rosterStore.previewInvite(route.params.token)
  loading.value = false
  if (error || !data) {
    errorMessage.value = 'This invite link is not valid.'
    return
  }
  invite.value = data
}

const accept = async () => {
  if (acceptStarted.value || invite.value?.status !== 'pending') return
  acceptStarted.value = true
  accepting.value = true
  errorMessage.value = ''
  await profileStore.loadProfile()
  const { error } = await rosterStore.acceptInvite(route.params.token)
  accepting.value = false
  if (error) {
    acceptStarted.value = false
    errorMessage.value = friendlyAuthError(error.message)
    return
  }
  await profileStore.loadProfile()
  router.push('/teams')
}

const maybeAccept = async () => {
  if (!invite.value || invite.value.status !== 'pending' || !authStore.isAuthenticated || !emailMatches.value) return
  await accept()
}

const submitAccount = async () => {
  errorMessage.value = ''
  successMessage.value = ''
  if (!password.value) {
    errorMessage.value = 'Password is required.'
    return
  }
  if (creatingAccount.value && !confirmPassword.value) {
    errorMessage.value = 'Confirm password is required.'
    return
  }
  if (password.value.length < 6) {
    errorMessage.value = 'Password must be at least 6 characters long.'
    return
  }
  if (creatingAccount.value && password.value !== confirmPassword.value) {
    errorMessage.value = 'Passwords do not match.'
    return
  }

  busy.value = true
  try {
    if (creatingAccount.value) {
      const result = await authStore.signUp(invite.value.email, password.value, 'player', invitePath.value)
      if (result.error) {
        const message = friendlyAuthError(result.error.message)
        errorMessage.value = message
        if (String(result.error.message).toLowerCase().includes('already')) {
          creatingAccount.value = false
        }
        return
      }
      if (result.data?.session) {
        await maybeAccept()
        return
      }
      if (result.data?.user && Array.isArray(result.data.user.identities) && result.data.user.identities.length === 0) {
        creatingAccount.value = false
        errorMessage.value = 'An account already uses this email. Sign in with the password you already chose.'
        return
      }
      waitingForEmail.value = true
      successMessage.value = 'Account created. Confirm it with the newest email, then open this invite link again.'
      return
    }

    const result = await authStore.signIn(invite.value.email, password.value)
    if (result.error) {
      const raw = String(result.error.message || '')
      errorMessage.value = friendlyAuthError(raw)
      if (raw.toLowerCase().includes('email not confirmed')) {
        waitingForEmail.value = true
      }
      return
    }
    await maybeAccept()
  } catch (error) {
    errorMessage.value = 'Could not finish this invite. Please try again.'
  } finally {
    busy.value = false
  }
}

const resendConfirmation = async () => {
  errorMessage.value = ''
  successMessage.value = ''
  busy.value = true
  try {
    const { error } = await authStore.resendSignupEmail(invite.value.email, invitePath.value)
    if (error) {
      errorMessage.value = friendlyAuthError(error.message)
      return
    }
    successMessage.value = 'A new confirmation email is on the way. Open only that newest email.'
  } catch (error) {
    errorMessage.value = 'Could not resend the confirmation email. Please try again.'
  } finally {
    busy.value = false
  }
}

const retryAccept = async () => {
  acceptStarted.value = false
  await accept()
}

const signOutAndStay = async () => {
  busy.value = true
  await authStore.signOut()
  profileStore.clearProfile()
  busy.value = false
}

watch(() => [authStore.isAuthenticated, invite.value?.status, emailMatches.value], () => {
  maybeAccept()
})

const applyLinkError = () => {
  const linkError = readAuthLinkError()
  if (!linkError) return
  errorMessage.value = linkError
  if (invite.value?.status === 'pending' && !authStore.isAuthenticated) {
    waitingForEmail.value = true
  }
}

onMounted(async () => {
  window.addEventListener('hashchange', applyLinkError)
  await authStore.waitUntilReady()
  applyLinkError()
  if (authStore.isAuthenticated) {
    await profileStore.loadProfile()
  }
  await loadInvite()
  applyLinkError()
  await maybeAccept()
})

onUnmounted(() => {
  window.removeEventListener('hashchange', applyLinkError)
})
</script>
