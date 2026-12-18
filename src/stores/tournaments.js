import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const useTournamentStore = defineStore('tournaments', () => {
  const tournaments = ref([])
  const loading = ref(false)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const loadMyTournaments = async () => {
    const userId = authStore.user?.id
    if (!userId) {
      tournaments.value = []
      return { error: null }
    }

    loading.value = true
    try {
      const { data, error } = await supabase
        .from('tournaments')
        .select('*, sports(name)')
        .eq('user_id', userId)
        .order('start_date', { ascending: true })

      if (error) throw error
      tournaments.value = data || []
      return { error: null }
    } catch (error) {
      console.error('Error loading tournaments:', error)
      notificationStore.error('Loading Failed', 'Failed to load tournaments.')
      return { error }
    } finally {
      loading.value = false
    }
  }

  const saveTournament = async (form, tournamentId = null) => {
    const userId = authStore.user?.id
    try {
      if (!userId) throw new Error('Sign in to manage tournaments')
      if (!form.name?.trim()) throw new Error('Tournament name is required')
      if (!form.startDate || !form.endDate) throw new Error('Start and end dates are required')
      if (form.endDate < form.startDate) throw new Error('End date must be on or after the start date')

      const payload = {
        user_id: userId,
        name: form.name.trim(),
        sport_id: form.sportId || null,
        start_date: form.startDate,
        end_date: form.endDate,
        city: form.city?.trim() || null,
        state: form.state?.trim() || null,
        venue: form.venue?.trim() || null,
        registration: form.registration?.trim() || null,
        details: form.details?.trim() || null,
        published: form.published !== false,
        updated_at: new Date().toISOString()
      }

      const query = tournamentId
        ? supabase.from('tournaments').update(payload).eq('id', tournamentId).eq('user_id', userId)
        : supabase.from('tournaments').insert([payload])

      const { data, error } = await query.select('*, sports(name)').single()
      if (error) throw error

      await loadMyTournaments()
      notificationStore.success(
        tournamentId ? 'Tournament Updated' : 'Tournament Added',
        `${data.name} is saved on this account.`
      )
      return { data, error: null }
    } catch (error) {
      console.error('Error saving tournament:', error)
      notificationStore.error('Tournament Save Failed', error.message)
      return { data: null, error }
    }
  }

  const deleteTournament = async (tournamentId) => {
    const userId = authStore.user?.id
    try {
      if (!userId) throw new Error('Sign in to manage tournaments')
      const { error } = await supabase
        .from('tournaments')
        .delete()
        .eq('id', tournamentId)
        .eq('user_id', userId)

      if (error) throw error
      tournaments.value = tournaments.value.filter(tournament => tournament.id !== tournamentId)
      notificationStore.success('Tournament Removed', 'The tournament was removed from this account.')
      return { error: null }
    } catch (error) {
      console.error('Error deleting tournament:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
    }
  }

  return {
    tournaments,
    loading,
    loadMyTournaments,
    saveTournament,
    deleteTournament
  }
})
