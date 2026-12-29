import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'

export const divisionLabel = (division) => {
  if (!division) return ''
  const age = division.age_group || ''
  const name = (division.division_name || '').trim()
  return name ? `${age} · ${name}` : age
}

export const GAME_TYPES = [
  { value: 'preliminary', label: 'Preliminary' },
  { value: 'quarterfinal', label: 'Quarterfinal' },
  { value: 'semifinal', label: 'Semifinal' },
  { value: 'final', label: 'Final' }
]

export const gameTypeLabel = (value) => {
  const match = GAME_TYPES.find(row => row.value === value)
  return match ? match.label : 'Preliminary'
}

export const useTournamentManageStore = defineStore('tournamentManage', () => {
  const divisions = ref([])
  const registrations = ref([])
  const events = ref([])
  const standings = ref([])
  const notificationStore = useNotificationStore()
  const authStore = useAuthStore()

  const loadDivisions = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      divisions.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('tournament_divisions')
      .select('*')
      .eq('tournament_id', tournamentId)
      .order('age_group')
      .order('division_name')
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading divisions:', error)
      divisions.value = []
      return []
    }
    divisions.value = data || []
    return divisions.value
  }

  const loadRegistrations = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      registrations.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('tournament_registrations')
      .select('*, teams(id, name, join_code, age_group, gender, skill_level, city, state), tournament_divisions(*)')
      .eq('tournament_id', tournamentId)
      .order('created_at')
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading registrations:', error)
      registrations.value = []
      return []
    }
    registrations.value = data || []
    return registrations.value
  }

  const loadEvents = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      events.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('tournament_events')
      .select('*, tournament_divisions(*), home_team:teams!tournament_events_home_team_id_fkey(id, name), away_team:teams!tournament_events_away_team_id_fkey(id, name)')
      .eq('tournament_id', tournamentId)
      .order('event_date')
      .order('event_time')
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading tournament events:', error)
      events.value = []
      return []
    }
    events.value = data || []
    return events.value
  }

  const loadStandings = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      standings.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_tournament_standings', { p_tournament_id: tournamentId })
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading standings:', error)
      standings.value = []
      return []
    }
    standings.value = data || []
    return standings.value
  }

  const addDivision = async (tournamentId, { ageGroup, divisionName }) => {
    const { data, error } = await supabase.rpc('save_tournament_division', {
      p_tournament_id: tournamentId,
      p_age_group: ageGroup,
      p_division_name: divisionName
    })
    if (error) {
      notificationStore.error('Could Not Add Division', error.message)
      return { error }
    }
    await loadDivisions(tournamentId)
    return { data, error: null }
  }

  const splitDivision = async (tournamentId, divisionId, names) => {
    const { error } = await supabase.rpc('split_tournament_division', {
      p_division_id: divisionId,
      p_names: names
    })
    if (error) {
      notificationStore.error('Could Not Split Division', error.message)
      return { error }
    }
    await loadDivisions(tournamentId)
    return { error: null }
  }

  const removeDivision = async (tournamentId, divisionId) => {
    const { error } = await supabase.rpc('delete_tournament_division', { p_division_id: divisionId })
    if (error) {
      notificationStore.error('Could Not Remove Division', error.message)
      return { error }
    }
    await loadDivisions(tournamentId)
    return { error: null }
  }

  const lookupTeam = async (tournamentId, query) => {
    const { data, error } = await supabase.rpc('lookup_tournament_team', {
      p_tournament_id: tournamentId,
      p_query: query
    })
    if (error) {
      notificationStore.error('Team Lookup Failed', error.message)
      return { data: [], error }
    }
    return {
      data: (data || []).map(row => ({
        id: row.team_id,
        name: row.team_name,
        join_code: row.team_join_code,
        age_group: row.team_age_group,
        gender: row.team_gender,
        skill_level: row.team_skill_level,
        city: row.team_city,
        state: row.team_state
      })),
      error: null
    }
  }

  const registerTeam = async (tournamentId, teamId, ageGroup) => {
    const { data, error } = await supabase.rpc('register_tournament_team', {
      p_tournament_id: tournamentId,
      p_team_id: teamId,
      p_age_group: ageGroup
    })
    if (error) {
      notificationStore.error('Could Not Register Team', error.message)
      return { error }
    }
    await loadRegistrations(tournamentId)
    notificationStore.success('Team Registered', 'The team is registered in that age group.')
    return { data, error: null }
  }

  const setRegistrationAge = async (tournamentId, teamId, ageGroup) => {
    const { data, error } = await supabase.rpc('set_tournament_registration_age', {
      p_tournament_id: tournamentId,
      p_team_id: teamId,
      p_age_group: ageGroup
    })
    if (error) {
      notificationStore.error('Could Not Change Age Group', error.message)
      await loadRegistrations(tournamentId)
      return { error }
    }
    await loadRegistrations(tournamentId)
    return { data, error: null }
  }

  const assignDivision = async (tournamentId, teamId, divisionId) => {
    const { data, error } = await supabase.rpc('assign_tournament_team_division', {
      p_tournament_id: tournamentId,
      p_team_id: teamId,
      p_division_id: divisionId
    })
    if (error) {
      notificationStore.error('Could Not Assign Division', error.message)
      await loadRegistrations(tournamentId)
      return { error }
    }
    await loadRegistrations(tournamentId)
    return { data, error: null }
  }

  const withdrawTeam = async (tournamentId, teamId) => {
    const { error } = await supabase.rpc('withdraw_tournament_team', {
      p_tournament_id: tournamentId,
      p_team_id: teamId
    })
    if (error) {
      notificationStore.error('Could Not Withdraw Team', error.message)
      return { error }
    }
    await Promise.all([loadRegistrations(tournamentId), loadEvents(tournamentId)])
    notificationStore.success('Team Withdrawn', 'Future games for that team were removed.')
    return { error: null }
  }

  const saveEvent = async (tournamentId, form, eventId = null) => {
    const { data, error } = await supabase.rpc('save_tournament_event', {
      p_tournament_id: tournamentId,
      p_event_id: eventId,
      p_event_type: form.eventType,
      p_division_id: form.divisionId || null,
      p_title: form.title || null,
      p_date: form.date,
      p_time: form.time || null,
      p_duration_minutes: Number(form.durationMinutes) || 60,
      p_location: form.location || null,
      p_notes: form.notes || null,
      p_home_team_id: form.homeTeamId || null,
      p_away_team_id: form.awayTeamId || null,
      p_game_type: form.eventType === 'game' ? (form.gameType || 'preliminary') : null
    })
    if (error) {
      notificationStore.error('Could Not Save Event', error.message)
      return { error }
    }
    await loadEvents(tournamentId)
    const conflicts = data?.conflicts || []
    if (conflicts.length) {
      notificationStore.info(
        'Schedule Conflict',
        conflicts.map(row => `${row.team_name}: ${row.event_label}`).join('; ')
      )
    } else {
      notificationStore.success('Event Saved', 'The tournament calendar is updated.')
    }
    return { data, error: null }
  }

  const removeEvent = async (tournamentId, eventId) => {
    const { error } = await supabase.rpc('delete_tournament_event', { p_event_id: eventId })
    if (error) {
      notificationStore.error('Could Not Remove Event', error.message)
      return { error }
    }
    await loadEvents(tournamentId)
    return { error: null }
  }

  const recordOutcome = async (tournamentId, eventId, homeScore, awayScore, homePoints, awayPoints) => {
    const { error } = await supabase.rpc('record_tournament_outcome', {
      p_event_id: eventId,
      p_home_score: homeScore,
      p_away_score: awayScore,
      p_home_points: homePoints,
      p_away_points: awayPoints
    })
    if (error) {
      notificationStore.error('Could Not Record Score', error.message)
      return { error }
    }
    await Promise.all([loadEvents(tournamentId), loadStandings(tournamentId)])
    notificationStore.success('Official Score Saved', 'Standings now use this score.')
    return { error: null }
  }

  const ensureTeamThread = async (tournamentId, teamId) => {
    const { data, error } = await supabase.rpc('ensure_tournament_team_thread', {
      tournament_uuid: tournamentId,
      team_uuid: teamId
    })
    if (error) {
      notificationStore.error('Could Not Open Thread', error.message)
      return { data: null, error }
    }
    return { data, error: null }
  }

  const checkConflicts = async (teamIds, date, time, ignoreEventId = null) => {
    const { data, error } = await supabase.rpc('tournament_game_conflicts', {
      p_team_ids: teamIds,
      p_date: date,
      p_time: time || null,
      p_ignore_event_id: ignoreEventId
    })
    if (error) return []
    return data || []
  }

  const clear = () => {
    divisions.value = []
    registrations.value = []
    events.value = []
    standings.value = []
  }

  return {
    clear,
    divisions,
    registrations,
    events,
    standings,
    loadDivisions,
    loadRegistrations,
    loadEvents,
    loadStandings,
    addDivision,
    splitDivision,
    removeDivision,
    lookupTeam,
    registerTeam,
    setRegistrationAge,
    assignDivision,
    withdrawTeam,
    saveEvent,
    removeEvent,
    recordOutcome,
    checkConflicts,
    ensureTeamThread
  }
})
