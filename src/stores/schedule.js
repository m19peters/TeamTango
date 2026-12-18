import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'

export const useScheduleStore = defineStore('schedule', () => {
  const games = ref([])
  const notificationStore = useNotificationStore()

  const loadTeamSchedule = async (teamId) => {
    if (!teamId) {
      games.value = []
      return { error: null }
    }

    try {
      const { data: gameRows, error: gameError } = await supabase
        .from('team_games')
        .select('*')
        .eq('team_id', teamId)
        .order('date', { ascending: true })

      if (gameError) throw gameError

      games.value = gameRows || []
      return { error: null }
    } catch (error) {
      console.error('Error loading team schedule:', error)
      notificationStore.error('Loading Failed', 'Failed to load the schedule.')
      return { error }
    }
  }

  const saveGame = async (teamId, gameData, gameId = null) => {
    try {
      if (!gameData.date) throw new Error('Game date is required')
      if (!gameData.opponentName?.trim()) throw new Error('Opponent name is required')

      const durationMinutes = gameData.durationMinutes === '' || gameData.durationMinutes == null
        ? 60
        : Number(gameData.durationMinutes)
      if (!Number.isInteger(durationMinutes) || durationMinutes < 1 || durationMinutes > 720) {
        throw new Error('Duration must be between 1 and 720 minutes')
      }

      const homeOrAway = gameData.homeOrAway === 'away' ? 'away' : 'home'

      const payload = {
        team_id: teamId,
        date: gameData.date,
        time: gameData.time || null,
        opponent_name: gameData.opponentName.trim(),
        location: gameData.location?.trim() || null,
        notes: gameData.notes?.trim() || null,
        home_or_away: homeOrAway,
        duration_minutes: durationMinutes,
        updated_at: new Date().toISOString()
      }

      const query = gameId
        ? supabase.from('team_games').update(payload).eq('id', gameId).eq('team_id', teamId)
        : supabase.from('team_games').insert([payload])

      const { data, error } = await query.select().single()
      if (error) throw error

      await loadTeamSchedule(teamId)
      notificationStore.success(gameId ? 'Game Updated' : 'Game Added', `Game against ${data.opponent_name} is on the schedule.`)
      return { data, error: null }
    } catch (error) {
      console.error('Error saving game:', error)
      notificationStore.error('Game Save Failed', error.message)
      return { data: null, error }
    }
  }

  const deleteGame = async (teamId, gameId) => {
    try {
      const { error } = await supabase
        .from('team_games')
        .delete()
        .eq('id', gameId)
        .eq('team_id', teamId)

      if (error) throw error

      games.value = games.value.filter(game => game.id !== gameId)
      notificationStore.success('Game Removed', 'The scheduled game was removed.')
      return { error: null }
    } catch (error) {
      console.error('Error deleting game:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
    }
  }

  return {
    games,
    loadTeamSchedule,
    saveGame,
    deleteGame
  }
})
