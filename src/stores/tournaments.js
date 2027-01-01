import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { geocodeAddress, calculateDistance } from '../services/geocoding.js'

const geocodeTournamentLocation = async (city, state) => {
  if (!city || !state) {
    return {
      latitude: null,
      longitude: null,
      geocoded_at: null,
      geocoding_failed: false
    }
  }

  try {
    const result = await geocodeAddress(`${city}, ${state}`)
    if (result.success && result.latitude && result.longitude) {
      return {
        latitude: result.latitude,
        longitude: result.longitude,
        geocoded_at: new Date().toISOString(),
        geocoding_failed: false
      }
    }
    return {
      latitude: null,
      longitude: null,
      geocoded_at: null,
      geocoding_failed: true
    }
  } catch (error) {
    console.error('Tournament geocoding error:', error)
    return {
      latitude: null,
      longitude: null,
      geocoded_at: null,
      geocoding_failed: true
    }
  }
}

export const useTournamentStore = defineStore('tournaments', () => {
  const tournaments = ref([])
  const viewedTournament = ref(null)
  const loading = ref(false)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const attachSport = async (row) => {
    if (!row) return null
    if (!row.sport_id) return { ...row, sports: null }
    const { data: sport } = await supabase.from('sports').select('id, name').eq('id', row.sport_id).maybeSingle()
    return { ...row, sports: sport || null }
  }

  const loadTournament = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      viewedTournament.value = null
      return { data: null, error: null }
    }
    const existing = tournaments.value.find(tournament => tournament.id === tournamentId)
    if (existing) {
      viewedTournament.value = existing
      return { data: existing, error: null }
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('tournaments')
      .select('*')
      .eq('id', tournamentId)
      .maybeSingle()
    if (!isCurrent()) return { data: null, error: null }
    if (error || !data) {
      viewedTournament.value = null
      return { data: null, error: error || new Error('Tournament not found') }
    }
    const row = await attachSport(data)
    if (!isCurrent()) return { data: null, error: null }
    viewedTournament.value = row
    return { data: row, error: null }
  }

  const loadMyTournaments = async () => {
    const userId = authStore.user?.id
    if (!userId) {
      tournaments.value = []
      viewedTournament.value = null
      return { error: null }
    }

    const isCurrent = startSessionCheck()
    loading.value = true
    try {
      const { data, error } = await supabase.rpc('get_my_open_tournaments')
      if (error) throw error
      const rows = data || []
      const sportIds = [...new Set(rows.map(row => row.sport_id).filter(Boolean))]
      let sportsById = {}
      if (sportIds.length) {
        const { data: sports } = await supabase.from('sports').select('id, name').in('id', sportIds)
        sportsById = Object.fromEntries((sports || []).map(sport => [sport.id, sport]))
      }
      if (!isCurrent()) return { error: null }
      tournaments.value = rows.map(row => ({ ...row, sports: sportsById[row.sport_id] || null }))
      return { error: null }
    } catch (error) {
      if (!isCurrent()) return { error: null }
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
      if (!form.name?.trim()) throw new Error(`${form.eventKind === 'training' ? 'Training' : 'Tournament'} name is required`)
      if (!form.startDate || !form.endDate) throw new Error('Start and end dates are required')
      if (form.eventKind !== 'training' && !form.gender) throw new Error('Choose a tournament gender')
      if (form.endDate < form.startDate) throw new Error('End date must be on or after the start date')

      const city = form.city?.trim() || null
      const state = form.state?.trim() || null
      const existing = tournamentId
        ? tournaments.value.find(tournament => tournament.id === tournamentId)
        : null
      const locationChanged = !existing
        || city !== (existing.city || null)
        || state !== (existing.state || null)
        || existing.latitude == null
        || existing.longitude == null
      const geocodeResult = locationChanged
        ? await geocodeTournamentLocation(city, state)
        : {
            latitude: existing.latitude,
            longitude: existing.longitude,
            geocoded_at: existing.geocoded_at,
            geocoding_failed: existing.geocoding_failed
          }

      const payload = {
        user_id: userId,
        name: form.name.trim(),
        sport_id: form.sportId || null,
        start_date: form.startDate,
        end_date: form.endDate,
        city,
        state,
        venue: form.venue?.trim() || null,
        registration: form.registration?.trim() || null,
        details: form.details?.trim() || null,
        published: form.published !== false,
        age_groups: Array.isArray(form.ageGroups) ? form.ageGroups : [],
        skill_levels: Array.isArray(form.skillLevels) ? form.skillLevels : [],
        gender: form.eventKind === 'training' ? null : (form.gender || null),
        latitude: geocodeResult.latitude,
        longitude: geocodeResult.longitude,
        geocoded_at: geocodeResult.geocoded_at,
        geocoding_failed: geocodeResult.geocoding_failed,
        updated_at: new Date().toISOString()
      }

      if (!tournamentId) {
        payload.event_kind = form.eventKind === 'training' ? 'training' : 'tournament'
      }

      const query = tournamentId
        ? supabase.from('tournaments').update(payload).eq('id', tournamentId)
        : supabase.from('tournaments').insert([payload])

      const { data, error } = await query.select('*, sports(name)').single()
      if (error) throw error

      await loadMyTournaments()
      const kindLabel = data.event_kind === 'training' ? 'Training' : 'Tournament'
      notificationStore.success(
        tournamentId ? `${kindLabel} Updated` : `${kindLabel} Added`,
        `${data.name} is saved on this account.`
      )
      return { data, error: null }
    } catch (error) {
      console.error('Error saving tournament:', error)
      notificationStore.error(`${form.eventKind === 'training' ? 'Training' : 'Tournament'} Save Failed`, error.message)
      return { data: null, error }
    }
  }

  const searchPublishedTournamentsForTeam = async (team, filters = {}, openDates = null) => {
    try {
      const today = new Date().toISOString().split('T')[0]
      let query = supabase
        .from('tournaments')
        .select('id, name, sport_id, start_date, end_date, city, state, venue, registration, details, age_groups, skill_levels, gender, event_kind, join_code, published, user_id, latitude, longitude, sports(name)')
        .eq('published', true)
        .eq('event_kind', 'tournament')
        .neq('user_id', authStore.user?.id)
        .gte('end_date', today)
        .order('start_date', { ascending: true })

      if (team?.sport_id) {
        query = query.or(`sport_id.eq.${team.sport_id},sport_id.is.null`)
      }

      const { data, error } = await query.limit(50)
      if (error) throw error

      let tournaments = data || []
      if (openDates) {
        const dates = new Set(openDates.map(row => row.date))
        tournaments = tournaments.filter(tournament => {
          for (const date of dates) {
            if (date >= tournament.start_date && date <= tournament.end_date) return true
          }
          return false
        }).map(tournament => ({
          ...tournament,
          overlappingDates: [...dates].filter(date => date >= tournament.start_date && date <= tournament.end_date).sort()
        }))
      }

      if (filters.teamName) {
        const searchTerm = filters.teamName.toLowerCase()
        tournaments = tournaments.filter(tournament => tournament.name.toLowerCase().includes(searchTerm))
      }

      const origin = team?.latitude && team?.longitude
        ? { latitude: team.latitude, longitude: team.longitude }
        : null

      const withDistance = []
      for (const tournament of tournaments) {
        const distance = origin && tournament.latitude && tournament.longitude
          ? calculateDistance(origin.latitude, origin.longitude, tournament.latitude, tournament.longitude)
          : null
        if (filters.distance && origin) {
          const maxDistance = parseInt(filters.distance, 10)
          if (distance === null || distance > maxDistance) continue
        }
        withDistance.push({ ...tournament, distance })
      }

      return { data: withDistance, error: null }
    } catch (error) {
      console.error('Error searching tournaments for team:', error)
      return { data: null, error }
    }
  }

  const deleteTournament = async (tournamentId) => {
    const userId = authStore.user?.id
    try {
      if (!userId) throw new Error('Sign in to manage tournaments')
      const { error } = await supabase.rpc('delete_tournament', { p_tournament_id: tournamentId })

      if (error) throw error
      const kindLabel = tournaments.value.find(tournament => tournament.id === tournamentId)?.event_kind === 'training'
        ? 'Training'
        : 'Tournament'
      tournaments.value = tournaments.value.filter(tournament => tournament.id !== tournamentId)
      if (viewedTournament.value?.id === tournamentId) viewedTournament.value = null
      notificationStore.success(`${kindLabel} Removed`, `The ${kindLabel.toLowerCase()} was removed from this account.`)
      return { error: null }
    } catch (error) {
      console.error('Error deleting tournament:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
    }
  }

  const clear = () => {
    tournaments.value = []
    viewedTournament.value = null
    loading.value = false
  }

  return {
    clear,
    tournaments,
    viewedTournament,
    loading,
    loadMyTournaments,
    loadTournament,
    saveTournament,
    searchPublishedTournamentsForTeam,
    deleteTournament
  }
})
