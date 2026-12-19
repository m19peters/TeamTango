import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase, onAuthStateChange } from '../config/supabase.js'

export const useAuthStore = defineStore('auth', () => {
  // State
  const user = ref(null)
  const session = ref(null)
  const loading = ref(true)
  let initializePromise = null

  // Getters
  const isAuthenticated = computed(() => !!user.value && !!session.value)
  const userEmail = computed(() => user.value?.email)

  // Actions
  const signUp = async (email, password, accountKind = 'manager') => {
    const kind = accountKind === 'player' ? 'player' : 'manager'
    const { data, error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: { account_kind: kind }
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

  const signOut = async () => {
    const { error } = await supabase.auth.signOut()
    if (!error) {
      user.value = null
      session.value = null
    }
    return { error }
  }

  const initialize = () => {
    if (initializePromise) return initializePromise

    initializePromise = supabase.auth.getSession().then(({ data: { session: currentSession } }) => {
      if (currentSession) {
        user.value = currentSession.user
        session.value = currentSession
      } else {
        user.value = null
        session.value = null
      }
      loading.value = false
    })

    onAuthStateChange((event, currentSession) => {
      if (currentSession) {
        user.value = currentSession.user
        session.value = currentSession
      } else {
        user.value = null
        session.value = null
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
    isAuthenticated,
    userEmail,
    signUp,
    signIn,
    signOut,
    initialize,
    waitUntilReady
  }
}) 