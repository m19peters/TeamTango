import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'

export const useProfileStore = defineStore('profile', () => {
  const profile = ref(null)
  const loading = ref(false)
  const authStore = useAuthStore()

  const accountKind = computed(() => profile.value?.account_kind || 'manager')
  const isPlayerSide = computed(() => accountKind.value === 'player')

  const loadProfile = async () => {
    if (!authStore.user?.id) {
      profile.value = null
      return { data: null, error: null }
    }

    loading.value = true
    try {
      const { data, error } = await supabase
        .from('user_profiles')
        .select('id, email, first_name, last_name, theme_preference, account_kind')
        .eq('id', authStore.user.id)
        .maybeSingle()

      if (error) throw error

      if (!data) {
        const kind = authStore.user.user_metadata?.account_kind === 'player' ? 'player' : 'manager'
        const { data: inserted, error: insertError } = await supabase
          .from('user_profiles')
          .insert([{
            id: authStore.user.id,
            email: authStore.user.email || '',
            account_kind: kind
          }])
          .select('id, email, first_name, last_name, theme_preference, account_kind')
          .single()
        if (insertError) throw insertError
        profile.value = inserted
        return { data: inserted, error: null }
      }

      profile.value = data
      return { data, error: null }
    } catch (error) {
      console.error('Error loading profile:', error)
      profile.value = {
        id: authStore.user.id,
        email: authStore.user.email || '',
        account_kind: authStore.user.user_metadata?.account_kind === 'player' ? 'player' : 'manager'
      }
      return { data: profile.value, error }
    } finally {
      loading.value = false
    }
  }

  const clearProfile = () => {
    profile.value = null
  }

  return {
    profile,
    loading,
    accountKind,
    isPlayerSide,
    loadProfile,
    clearProfile
  }
})
