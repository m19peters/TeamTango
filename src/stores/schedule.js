import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'

const EVENT_TYPES = ['game', 'practice', 'other']
const OUTCOMES = ['win', 'loss', 'tie']

const isBlank = (value) => value === '' || value == null

const parseOptionalScore = (value, label) => {
  if (isBlank(value)) return null
  const score = Number(value)
  if (!Number.isInteger(score) || score < 0) {
    throw new Error(`${label} must be a whole number of 0 or more`)
  }
  return score
}

const scheduledEventLabel = (event) => {
  const type = event.event_type || 'game'
  if (type === 'practice') return 'Practice'
  if (type === 'other') return event.title || 'Event'
  return `Game against ${event.opponent_name}`
}

export const useScheduleStore = defineStore('schedule', () => {
  const games = ref([])
  const notificationStore = useNotificationStore()
  const authStore = useAuthStore()

  const loadTeamSchedule = async (teamId) => {
    if (!teamId || !authStore.user?.id) {
      games.value = []
      return { error: null }
    }
    const isCurrent = startSessionCheck()

    try {
      const { data: gameRows, error: gameError } = await supabase
        .from('team_games')
        .select('*')
        .eq('team_id', teamId)
        .order('date', { ascending: true })

      if (gameError) throw gameError

      if (!isCurrent()) return { error: null }
      games.value = gameRows || []
      return { error: null }
    } catch (error) {
      if (!isCurrent()) return { error: null }
      console.error('Error loading team schedule:', error)
      notificationStore.error('Loading Failed', 'Failed to load the schedule.')
      return { error }
    }
  }

  const saveGame = async (teamId, gameData, gameId = null) => {
    try {
      if (!gameData.date) throw new Error('Event date is required')

      const eventType = EVENT_TYPES.includes(gameData.eventType) ? gameData.eventType : 'game'
      const durationMinutes = gameData.durationMinutes === '' || gameData.durationMinutes == null
        ? 60
        : Number(gameData.durationMinutes)
      if (!Number.isInteger(durationMinutes) || durationMinutes < 1 || durationMinutes > 720) {
        throw new Error('Duration must be between 1 and 720 minutes')
      }

      let opponentName = null
      let title = null
      let homeOrAway = null
      let outcome = null
      let teamScore = null
      let opponentScore = null

      if (eventType === 'game') {
        const creating = Boolean(gameData.createUnofficial)
        const opponentNameValue = creating
          ? (gameData.createName || gameData.opponentName || '').trim()
          : (gameData.opponentName || '').trim()
        if (!gameData.opponentTeamId && !creating) throw new Error('Choose an opponent or create a team')
        if (creating && !opponentNameValue) throw new Error('Opponent name is required')
        opponentName = opponentNameValue
        homeOrAway = gameData.homeOrAway === 'away' ? 'away' : 'home'
        if (!isBlank(gameData.outcome)) {
          if (!OUTCOMES.includes(gameData.outcome)) throw new Error('Outcome must be win, loss, or tie')
          outcome = gameData.outcome
        }
        teamScore = parseOptionalScore(gameData.teamScore, 'Team score')
        opponentScore = parseOptionalScore(gameData.opponentScore, 'Opponent score')
        if (!outcome && teamScore != null && opponentScore != null) {
          outcome = teamScore > opponentScore ? 'win' : (teamScore < opponentScore ? 'loss' : 'tie')
        }

        const { data, error } = await supabase.rpc('save_mapped_game', {
          p_team_id: teamId,
          p_team_game_id: gameId,
          p_date: gameData.date,
          p_time: gameData.time || null,
          p_opponent_team_id: creating ? null : gameData.opponentTeamId,
          p_create_unofficial: creating,
          p_opponent_name: opponentName,
          p_contact_email: creating ? (gameData.contactEmail || null) : null,
          p_home_or_away: homeOrAway,
          p_duration_minutes: durationMinutes,
          p_location: gameData.location?.trim() || null,
          p_notes: gameData.notes?.trim() || null,
          p_outcome: outcome,
          p_team_score: teamScore,
          p_opponent_score: opponentScore
        })
        if (error) throw error

        await loadTeamSchedule(teamId)
        const savedGame = data?.game || data
        const saved = gameId ? 'Event Updated' : 'Event Added'
        notificationStore.success(saved, `${scheduledEventLabel(savedGame)} is on the schedule.`)
        return {
          data: savedGame,
          inviteToken: data?.invite_token || null,
          error: null
        }
      } else {
        title = (gameData.title || '').trim() || (eventType === 'practice' ? 'Practice' : '')
        if (!title) throw new Error('Title is required')
      }

      const payload = {
        team_id: teamId,
        date: gameData.date,
        time: gameData.time || null,
        event_type: eventType,
        title,
        opponent_name: opponentName,
        location: gameData.location?.trim() || null,
        notes: gameData.notes?.trim() || null,
        home_or_away: homeOrAway,
        duration_minutes: durationMinutes,
        outcome,
        team_score: teamScore,
        opponent_score: opponentScore,
        updated_at: new Date().toISOString()
      }

      const query = gameId
        ? supabase.from('team_games').update(payload).eq('id', gameId).eq('team_id', teamId)
        : supabase.from('team_games').insert([payload])

      const { data, error } = await query.select().single()
      if (error) throw error

      await loadTeamSchedule(teamId)
      const saved = gameId ? 'Event Updated' : 'Event Added'
      notificationStore.success(saved, `${scheduledEventLabel(data)} is on the schedule.`)
      return { data, inviteToken: null, error: null }
    } catch (error) {
      console.error('Error saving scheduled event:', error)
      notificationStore.error('Event Save Failed', error.message)
      return { data: null, inviteToken: null, error }
    }
  }

  const deleteGame = async (teamId, gameId) => {
    try {
      const existing = games.value.find(game => game.id === gameId)
      if (existing?.tournament_event_id) {
        throw new Error('A team cannot reschedule a tournament game.')
      }
      const { error } = await supabase
        .from('team_games')
        .delete()
        .eq('id', gameId)
        .eq('team_id', teamId)

      if (error) throw error

      games.value = games.value.filter(game => game.id !== gameId)
      notificationStore.success('Event Removed', 'The scheduled event was removed.')
      return { error: null }
    } catch (error) {
      console.error('Error deleting scheduled event:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
    }
  }

  const opponentInviteLink = (token) => `${window.location.origin}/opponent-invite/${token}`

  const clear = () => {
    games.value = []
  }

  return {
    clear,
    games,
    loadTeamSchedule,
    saveGame,
    deleteGame,
    opponentInviteLink
  }
})
