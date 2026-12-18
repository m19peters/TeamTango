import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'

export const useScheduleStore = defineStore('schedule', () => {
  const seasons = ref([])
  const games = ref([])
  const notificationStore = useNotificationStore()

  const loadTeamSchedule = async (teamId) => {
    if (!teamId) {
      seasons.value = []
      games.value = []
      return { error: null }
    }

    try {
      const [{ data: seasonRows, error: seasonError }, { data: gameRows, error: gameError }] = await Promise.all([
        supabase
          .from('team_seasons')
          .select('*')
          .eq('team_id', teamId)
          .order('start_date', { ascending: false }),
        supabase
          .from('team_games')
          .select('*')
          .eq('team_id', teamId)
          .order('date', { ascending: true })
      ])

      if (seasonError) throw seasonError
      if (gameError) throw gameError

      seasons.value = seasonRows || []
      games.value = gameRows || []
      return { error: null }
    } catch (error) {
      console.error('Error loading team schedule:', error)
      notificationStore.error('Loading Failed', 'Failed to load the season schedule.')
      return { error }
    }
  }

  const currentSeason = (today = new Date().toISOString().split('T')[0]) => {
    const covering = seasons.value.find(season => season.start_date <= today && season.end_date >= today)
    return covering || seasons.value[0] || null
  }

  const saveSeason = async (teamId, seasonData, seasonId = null) => {
    try {
      if (!seasonData.name?.trim()) throw new Error('Season name is required')
      if (!seasonData.startDate || !seasonData.endDate) throw new Error('Season start and end dates are required')
      if (seasonData.endDate < seasonData.startDate) throw new Error('Season end date must be on or after the start date')

      const payload = {
        team_id: teamId,
        name: seasonData.name.trim(),
        start_date: seasonData.startDate,
        end_date: seasonData.endDate,
        updated_at: new Date().toISOString()
      }

      const query = seasonId
        ? supabase.from('team_seasons').update(payload).eq('id', seasonId).eq('team_id', teamId)
        : supabase.from('team_seasons').insert([payload])

      const { data, error } = await query.select().single()
      if (error) throw error

      await loadTeamSchedule(teamId)
      notificationStore.success('Season Saved', `${data.name} is set from ${data.start_date} to ${data.end_date}.`)
      return { data, error: null }
    } catch (error) {
      console.error('Error saving season:', error)
      notificationStore.error('Season Save Failed', error.message)
      return { data: null, error }
    }
  }

  const saveGame = async (teamId, gameData, gameId = null) => {
    try {
      if (!gameData.date) throw new Error('Game date is required')
      if (!gameData.opponentName?.trim()) throw new Error('Opponent name is required')

      const payload = {
        team_id: teamId,
        season_id: gameData.seasonId || null,
        date: gameData.date,
        time: gameData.time || null,
        opponent_name: gameData.opponentName.trim(),
        location: gameData.location?.trim() || null,
        notes: gameData.notes?.trim() || null,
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

  const deleteSeason = async (teamId, seasonId) => {
    try {
      const { error } = await supabase
        .from('team_seasons')
        .delete()
        .eq('id', seasonId)
        .eq('team_id', teamId)

      if (error) throw error

      seasons.value = seasons.value.filter(season => season.id !== seasonId)
      notificationStore.success('Season Removed', 'The season was removed. Games on those dates stay on the schedule.')
      return { error: null }
    } catch (error) {
      console.error('Error deleting season:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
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
    seasons,
    games,
    loadTeamSchedule,
    currentSeason,
    saveSeason,
    deleteSeason,
    saveGame,
    deleteGame
  }
})
