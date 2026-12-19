<template>
  <div class="min-h-screen bg-gray-50 flex flex-col justify-center py-12 sm:px-6 lg:px-8">
    <div class="sm:mx-auto sm:w-full sm:max-w-md">
      <div class="flex justify-center">
        <div class="w-16 h-16 rounded-full overflow-hidden bg-white shadow-lg">
          <img src="@/assets/team_tango_logo.png" alt="TeamTango Logo" class="w-full h-full object-contain">
        </div>
      </div>

      <h2 class="mt-6 text-center text-3xl font-extrabold text-gray-900">
        {{ heading }}
      </h2>
      <p class="mt-2 text-center text-sm text-gray-600">
        {{ subheading }}
      </p>
    </div>

    <div class="mt-8 sm:mx-auto sm:w-full sm:max-w-md">
      <div class="bg-white py-8 px-4 shadow sm:rounded-lg sm:px-10">
        <div v-if="errorMessage" class="mb-4 bg-red-50 border border-red-200 text-red-700 px-4 py-3 rounded relative">
          <span class="block sm:inline">{{ errorMessage }}</span>
        </div>

        <div v-if="successMessage" class="mb-4 bg-green-50 border border-green-200 text-green-700 px-4 py-3 rounded relative">
          <span class="block sm:inline">{{ successMessage }}</span>
        </div>

        <div v-if="mode === 'check-email'" class="space-y-4">
          <p class="text-sm text-gray-700">
            Confirm <strong>{{ pendingEmail }}</strong> before signing in.
            Open only the newest email. Older TeamTango or Supabase emails will not finish this.
          </p>
          <p class="text-sm text-gray-600">
            If nothing new arrived, check junk mail. Then come back here and sign in after you confirm.
          </p>
          <button type="button" class="btn btn-primary w-full" :disabled="loading" @click="resendConfirmation">
            {{ loading ? 'Please wait...' : 'Resend confirmation email' }}
          </button>
          <button type="button" class="w-full text-center text-sm text-primary-600 hover:text-primary-500" @click="showSignIn">
            Back to sign in
          </button>
        </div>

        <form v-else-if="mode === 'forgot'" class="space-y-6" @submit.prevent="sendPasswordReset">
          <div>
            <label for="reset-email" class="block text-sm font-medium text-gray-700">Email address</label>
            <div class="mt-1">
              <input
                id="reset-email"
                v-model="form.email"
                type="email"
                autocomplete="email"
                required
                class="input-field"
                placeholder="you@example.com"
              />
            </div>
          </div>
          <button type="submit" class="btn btn-primary w-full" :disabled="loading">
            {{ loading ? 'Please wait...' : 'Send reset link' }}
          </button>
          <button type="button" class="w-full text-center text-sm text-primary-600 hover:text-primary-500" @click="showSignIn">
            Back to sign in
          </button>
        </form>

        <form v-else-if="mode === 'reset'" class="space-y-6" @submit.prevent="saveNewPassword">
          <div>
            <label for="new-password" class="block text-sm font-medium text-gray-700">New password</label>
            <div class="mt-1">
              <input
                id="new-password"
                v-model="form.password"
                type="password"
                autocomplete="new-password"
                required
                class="input-field"
                placeholder="Enter a new password"
              />
            </div>
          </div>
          <div>
            <label for="confirm-new-password" class="block text-sm font-medium text-gray-700">Confirm new password</label>
            <div class="mt-1">
              <input
                id="confirm-new-password"
                v-model="form.confirmPassword"
                type="password"
                autocomplete="new-password"
                required
                class="input-field"
                placeholder="Confirm the new password"
              />
            </div>
          </div>
          <button type="submit" class="btn btn-primary w-full" :disabled="loading">
            {{ loading ? 'Please wait...' : 'Save new password' }}
          </button>
        </form>

        <form v-else class="space-y-6" @submit.prevent="handleSubmit">
          <div>
            <label for="email" class="block text-sm font-medium text-gray-700">Email address</label>
            <div class="mt-1">
              <input
                id="email"
                name="email"
                type="email"
                v-model="form.email"
                autocomplete="email"
                required
                class="input-field"
                placeholder="you@example.com"
              />
            </div>
          </div>

          <div>
            <label for="password" class="block text-sm font-medium text-gray-700">Password</label>
            <div class="mt-1">
              <input
                id="password"
                name="password"
                type="password"
                v-model="form.password"
                :autocomplete="mode === 'signup' ? 'new-password' : 'current-password'"
                required
                class="input-field"
                placeholder="Enter your password"
              />
            </div>
          </div>

          <div v-if="mode === 'signup'">
            <p class="block text-sm font-medium text-gray-700 mb-2">I am signing up as</p>
            <label class="flex items-start gap-2 text-sm text-gray-700 mb-2">
              <input v-model="form.accountKind" type="radio" value="manager" class="mt-1" />
              <span>A team manager or tournament director</span>
            </label>
            <label class="flex items-start gap-2 text-sm text-gray-700 mb-4">
              <input v-model="form.accountKind" type="radio" value="player" class="mt-1" />
              <span>A parent, guardian, or player</span>
            </label>
            <label for="confirm-password" class="block text-sm font-medium text-gray-700">Confirm Password</label>
            <div class="mt-1">
              <input
                id="confirm-password"
                name="confirm-password"
                type="password"
                v-model="form.confirmPassword"
                required
                class="input-field"
                placeholder="Confirm your password"
              />
            </div>
          </div>

          <button type="submit" class="btn btn-primary w-full flex justify-center" :disabled="loading">
            <svg v-if="loading" class="animate-spin -ml-1 mr-3 h-5 w-5 text-white" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24">
              <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle>
              <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
            </svg>
            {{ loading ? 'Please wait...' : (mode === 'signup' ? 'Create Account' : 'Sign In') }}
          </button>

          <button
            v-if="mode === 'signin'"
            type="button"
            class="w-full text-center text-sm text-primary-600 hover:text-primary-500"
            @click="showForgot"
          >
            Forgot password?
          </button>
        </form>

        <div v-if="mode === 'signin' || mode === 'signup'" class="mt-6">
          <div class="relative">
            <div class="absolute inset-0 flex items-center">
              <div class="w-full border-t border-gray-300" />
            </div>
            <div class="relative flex justify-center text-sm">
              <span class="px-2 bg-white text-gray-500">
                {{ mode === 'signup' ? 'Already have an account?' : "Don't have an account?" }}
              </span>
            </div>
          </div>

          <div class="mt-6">
            <button
              type="button"
              class="w-full text-center text-sm text-primary-600 hover:text-primary-500"
              @click="toggleMode"
            >
              {{ mode === 'signup' ? 'Sign in instead' : 'Create a new account' }}
            </button>
          </div>
        </div>

        <div class="mt-6">
          <router-link to="/" class="block text-center text-sm text-gray-500 hover:text-gray-700">
            ← Back to home
          </router-link>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useNotificationStore } from '../stores/notifications.js'
import { friendlyAuthError, readAuthLinkError, safeRedirectPath } from '../utils/authMessages.js'

const PENDING_EMAIL_KEY = 'teamtango.pendingConfirmEmail'

const router = useRouter()
const route = useRoute()
const authStore = useAuthStore()
const notificationStore = useNotificationStore()

const mode = ref('signin')
const loading = ref(false)
const errorMessage = ref('')
const successMessage = ref('')
const pendingEmail = ref('')

const form = reactive({
  email: '',
  password: '',
  confirmPassword: '',
  accountKind: 'manager'
})

const heading = computed(() => {
  if (mode.value === 'signup') return 'Create your account'
  if (mode.value === 'check-email') return 'Check your email'
  if (mode.value === 'forgot') return 'Reset your password'
  if (mode.value === 'reset') return 'Choose a new password'
  return 'Sign in to TeamTango'
})

const subheading = computed(() => {
  if (mode.value === 'signup') return 'One account is enough. You do not need an older invite email.'
  if (mode.value === 'check-email') return 'Use the newest confirmation email only.'
  if (mode.value === 'forgot') return 'We will email a link so you can choose a new password.'
  if (mode.value === 'reset') return 'Save the new password, then you will be signed in.'
  return 'Welcome back!'
})

const redirectPath = () => safeRedirectPath(route.query.redirect, '/teams')

const confirmationRedirectPath = () => {
  const next = redirectPath()
  return next === '/teams' ? '/login' : `/login?redirect=${encodeURIComponent(next)}`
}

const finishSignIn = (email) => {
  notificationStore.success('Welcome back!', `Signed in as ${email}`)
  router.push(redirectPath())
}

const showSignIn = () => {
  mode.value = 'signin'
  errorMessage.value = ''
  successMessage.value = ''
  form.password = ''
  form.confirmPassword = ''
}

const showForgot = () => {
  mode.value = 'forgot'
  errorMessage.value = ''
  successMessage.value = ''
}

const toggleMode = () => {
  mode.value = mode.value === 'signup' ? 'signin' : 'signup'
  errorMessage.value = ''
  successMessage.value = ''
  form.password = ''
  form.confirmPassword = ''
  form.accountKind = route.query.account === 'player' ? 'player' : form.accountKind
}

const showCheckEmail = (email) => {
  pendingEmail.value = email
  sessionStorage.setItem(PENDING_EMAIL_KEY, email)
  mode.value = 'check-email'
  form.email = email
  form.password = ''
  form.confirmPassword = ''
}

const handleSubmit = async () => {
  errorMessage.value = ''
  successMessage.value = ''

  if (mode.value === 'signup' && form.password !== form.confirmPassword) {
    errorMessage.value = 'Passwords do not match'
    return
  }

  if (form.password.length < 6) {
    errorMessage.value = 'Password must be at least 6 characters long'
    return
  }

  loading.value = true

  try {
    if (mode.value === 'signup') {
      const result = await authStore.signUp(
        form.email.trim(),
        form.password,
        form.accountKind,
        confirmationRedirectPath()
      )
      if (result.error) {
        errorMessage.value = friendlyAuthError(result.error.message)
        return
      }
      if (result.data?.session) {
        notificationStore.success('Account created', `Signed in as ${result.data.user.email}`)
        router.push(redirectPath())
        return
      }
      if (result.data?.user && Array.isArray(result.data.user.identities) && result.data.user.identities.length === 0) {
        mode.value = 'signin'
        errorMessage.value = 'An account already uses this email. Sign in, or reset the password if you do not remember it.'
        return
      }
      showCheckEmail(form.email.trim())
      successMessage.value = 'Account created. Confirm it with the newest email.'
      return
    }

    const result = await authStore.signIn(form.email.trim(), form.password)
    if (result.error) {
      const message = friendlyAuthError(result.error.message)
      errorMessage.value = message
      if (String(result.error.message).toLowerCase().includes('email not confirmed')) {
        showCheckEmail(form.email.trim())
        errorMessage.value = message
      }
      return
    }
    if (result.data?.session) {
      sessionStorage.removeItem(PENDING_EMAIL_KEY)
      finishSignIn(result.data.user.email)
    }
  } catch (error) {
    errorMessage.value = 'An unexpected error occurred. Please try again.'
  } finally {
    loading.value = false
  }
}

const resendConfirmation = async () => {
  errorMessage.value = ''
  successMessage.value = ''
  if (!pendingEmail.value) {
    errorMessage.value = 'Enter the email you used to sign up, then try again.'
    mode.value = 'signin'
    return
  }
  loading.value = true
  try {
    const { error } = await authStore.resendSignupEmail(pendingEmail.value, confirmationRedirectPath())
    if (error) {
      errorMessage.value = friendlyAuthError(error.message)
      return
    }
    successMessage.value = 'A new confirmation email is on the way. Open only that newest email.'
  } catch (error) {
    errorMessage.value = 'Could not resend the confirmation email. Please try again.'
  } finally {
    loading.value = false
  }
}

const sendPasswordReset = async () => {
  errorMessage.value = ''
  successMessage.value = ''
  loading.value = true
  try {
    const { error } = await authStore.requestPasswordReset(form.email.trim())
    if (error) {
      errorMessage.value = friendlyAuthError(error.message)
      return
    }
    successMessage.value = 'If that email has an account, a reset link is on the way. Open only the newest email.'
  } catch (error) {
    errorMessage.value = 'Could not send a reset email. Please try again.'
  } finally {
    loading.value = false
  }
}

const saveNewPassword = async () => {
  errorMessage.value = ''
  successMessage.value = ''
  if (form.password !== form.confirmPassword) {
    errorMessage.value = 'Passwords do not match'
    return
  }
  if (form.password.length < 6) {
    errorMessage.value = 'Password must be at least 6 characters long'
    return
  }
  loading.value = true
  try {
    const { error } = await authStore.updatePassword(form.password)
    if (error) {
      errorMessage.value = friendlyAuthError(error.message)
      return
    }
    notificationStore.success('Password updated', 'You are signed in with the new password.')
    router.push(redirectPath())
  } catch (error) {
    errorMessage.value = 'Could not save the new password. Please try again.'
  } finally {
    loading.value = false
  }
}

watch(() => authStore.passwordRecovery, (recovering) => {
  if (recovering) {
    mode.value = 'reset'
    errorMessage.value = ''
    successMessage.value = ''
  }
})

const applyLinkError = () => {
  const linkError = readAuthLinkError()
  if (!linkError) return
  errorMessage.value = linkError
  const savedEmail = sessionStorage.getItem(PENDING_EMAIL_KEY)
  if (savedEmail) showCheckEmail(savedEmail)
}

onMounted(async () => {
  window.addEventListener('hashchange', applyLinkError)
  await authStore.waitUntilReady()
  applyLinkError()

  if (authStore.passwordRecovery || route.query.mode === 'reset') {
    mode.value = 'reset'
    return
  }

  if (authStore.isAuthenticated) {
    router.push(redirectPath())
    return
  }

  if (route.query.signup === 'true' || route.query.account === 'player') {
    mode.value = 'signup'
  }
  if (route.query.account === 'player') {
    form.accountKind = 'player'
  }

  const savedEmail = sessionStorage.getItem(PENDING_EMAIL_KEY)
  if (savedEmail && route.query.check === 'email') {
    showCheckEmail(savedEmail)
  }
})

onUnmounted(() => {
  window.removeEventListener('hashchange', applyLinkError)
})
</script>
