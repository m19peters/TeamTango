import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase, onAuthStateChange, abortSessionRequests, clearPersistedSession } from '../config/supabase.js'
import { changeSession } from '../utils/session.js'
import { authRedirectUrl, isPasswordRecoveryLink } from '../utils/authMessages.js'

export const useAuthStore = defineStore('auth', () => {
  // State
  const user = ref(null)
  const session = ref(null)
  const loading = ref(true)
  const passwordRecovery = ref(isPasswordRecoveryLink())
  const signingOut = ref(false)
  let initializePromise = null

  // Getters
  const isAuthenticated = computed(() => !!user.value && !!session.value)
  const userEmail = computed(() => user.value?.email)

  const applySession = (currentSession) => {
    const previousId = user.value?.id || null
    const nextId = currentSession?.user?.id || null
    if (previousId !== nextId) {
      if (previousId) abortSessionRequests()
      changeSession(Boolean(nextId))
    }
    if (currentSession) {
      user.value = currentSession.user
      session.value = currentSession
    } else {
      user.value = null
      session.value = null
    }
  }

  // Actions
  const signUp = async (email, password, accountKind = 'manager', redirectPath = '/login') => {
    const kind = accountKind === 'player' ? 'player' : 'manager'
    const { data, error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: { account_kind: kind },
        emailRedirectTo: authRedirectUrl(redirectPath)
      }
    })
    return { data, error }
  }

  const signIn = async (email, password) => {
    const { data, error } = await supabase.auth.signInWithPassword({
      email,
      password,
    })
    return { data, error }
  }

  const resendSignupEmail = async (email, redirectPath = '/login') => {
    const { data, error } = await supabase.auth.resend({
      type: 'signup',
      email,
      options: {
        emailRedirectTo: authRedirectUrl(redirectPath)
      }
    })
    return { data, error }
  }

  const requestPasswordReset = async (email) => {
    const { data, error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: authRedirectUrl('/login?mode=reset')
    })
    return { data, error }
  }

  const updatePassword = async (password) => {
    const { data, error } = await supabase.auth.updateUser({ password })
    if (!error) passwordRecovery.value = false
    return { data, error }
  }

  const finishLocalSignOut = async () => {
    clearPersistedSession()
    try {
      await supabase.auth.signOut({ scope: 'local' })
    } catch {
      // Local storage is already cleared. The next getSession() reads that.
    }
    applySession(null)
    passwordRecovery.value = false
  }

  const signOut = async () => {
    if (signingOut.value) return { error: null, pending: true }
    signingOut.value = true
    try {
      let error = null
      try {
        ;({ error } = await supabase.auth.signOut())
      } catch (caught) {
        error = caught
      }
      // Always drop the local session so a missing or revoked server session
      // cannot leave the app signed in and unable to sign in again.
      await finishLocalSignOut()
      if (error) {
        console.warn('Signed out locally after the server session could not be closed.', error.message || error)
      }
      return { error: null }
    } finally {
      signingOut.value = false
    }
  }

  const initialize = () => {
    if (initializePromise) return initializePromise

    initializePromise = supabase.auth.getSession().then(async ({ data: { session: currentSession } }) => {
      if (!currentSession) {
        applySession(null)
        loading.value = false
        return
      }
      const { data, error } = await supabase.auth.getUser()
      const sessionGone = error && (
        error.name === 'AuthSessionMissingError'
        || error.status === 401
        || error.status === 403
      )
      if (sessionGone) {
        clearPersistedSession()
        applySession(null)
      } else if (data?.user) {
        applySession({ ...currentSession, user: data.user })
      } else {
        applySession(currentSession)
      }
      loading.value = false
    })

    onAuthStateChange((event, currentSession) => {
      applySession(currentSession)
      if (event === 'PASSWORD_RECOVERY') {
        passwordRecovery.value = true
      }
      if (event === 'SIGNED_OUT') {
        passwordRecovery.value = false
      }
      loading.value = false
    })

    return initializePromise
  }

  const waitUntilReady = async () => {
    if (!loading.value) return
    await initialize()
  }

  return {
    user,
    session,
    loading,
    signingOut,
    passwordRecovery,
    isAuthenticated,
    userEmail,
    signUp,
    signIn,
    resendSignupEmail,
    requestPasswordReset,
    updatePassword,
    signOut,
    initialize,
    waitUntilReady
  }
})
