import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { storedGendersForMapped } from '../data/teamGender.js'

// Public team fields, including the rating, follower count, and stored rank.
const RANKING_TEAM_SELECT = `
  id,
  user_id,
  name,
  sport_id,
  age_group,
  gender,
  skill_level,
  city,
  state,
  logo_url,
  status,
  active,
  season,
  season_year,
  rating,
  follower_count,
  follower_rank,
  listing_status,
  sport:sports(*)
`

export const useRankingsStore = defineStore('rankings', () => {
  const browseTeams = ref([])
  const browseTotal = ref(0)
  const ownRanking = ref(null)
  const loading = ref(false)
  const error = ref(null)
  let channel = null
  let reloadTimer = null
  let reloadHandler = null
  let browseRequest = 0

  const loadBrowseTeams = async ({ sportId = '', ageGroup = '', gender = '', skillLevel = '', teamName = '', quiet = false } = {}) => {
    const request = ++browseRequest
    if (!quiet) loading.value = true
    error.value = null

    try {
      let query = supabase
        .from('teams')
        .select(RANKING_TEAM_SELECT, { count: 'exact' })
        .eq('status', 'Active')
        .eq('active', true)
        .eq('listing_status', 'official')
        .not('follower_rank', 'is', null)

      if (sportId) {
        query = query.eq('sport_id', sportId)
      }
      if (ageGroup) {
        query = query.eq('age_group', ageGroup)
      }
      const mappedGenders = storedGendersForMapped(gender)
      if (mappedGenders) {
        query = query.in('gender', mappedGenders)
      }
      if (skillLevel) {
        query = query.eq('skill_level', skillLevel)
      }
      const nameTerm = String(teamName || '').trim()
      if (nameTerm) {
        query = query.ilike('name', `%${nameTerm}%`)
      }

      if (ageGroup && gender) {
        query = query
          .order('follower_rank', { ascending: true })
          .order('name', { ascending: true })
      } else {
        query = query
          .order('rating', { ascending: false })
          .order('follower_count', { ascending: false })
          .order('name', { ascending: true })
      }

      const { data, error: queryError, count } = await query.limit(100)
      if (request !== browseRequest) return { data: browseTeams.value, error: null }
      if (queryError) throw queryError

      browseTeams.value = data || []
      browseTotal.value = count || browseTeams.value.length
      return { data: browseTeams.value, error: null }
    } catch (loadError) {
      if (request !== browseRequest) return { data: browseTeams.value, error: null }
      console.error('Error loading ranking browse teams:', loadError)
      error.value = loadError
      browseTeams.value = []
      browseTotal.value = 0
      return { data: [], error: loadError }
    } finally {
      if (!quiet && request === browseRequest) loading.value = false
    }
  }

  const loadOwnRanking = async (teamId) => {
    if (!teamId) {
      ownRanking.value = null
      return { data: null, error: null }
    }

    const { data, error: queryError } = await supabase
      .from('teams')
      .select('id, name, sport_id, age_group, gender, status, active, rating, follower_count, follower_rank')
      .eq('id', teamId)
      .maybeSingle()

    if (queryError) {
      console.error('Error loading own team ranking:', queryError)
      ownRanking.value = null
      return { data: null, error: queryError }
    }

    ownRanking.value = data
    return { data, error: null }
  }

  const subscribeToRankingUpdates = (onChange) => {
    reloadHandler = onChange
    if (channel) return

    channel = supabase
      .channel('rankings-teams')
      .on('postgres_changes', {
        event: '*',
        schema: 'public',
        table: 'teams'
      }, () => {
        if (!reloadHandler) return
        clearTimeout(reloadTimer)
        reloadTimer = setTimeout(() => {
          reloadHandler?.()
        }, 200)
      })
      .subscribe()
  }

  const unsubscribeFromRankingUpdates = () => {
    reloadHandler = null
    clearTimeout(reloadTimer)
    reloadTimer = null
    if (channel) {
      supabase.removeChannel(channel)
      channel = null
    }
  }

  const clearRankings = () => {
    browseTeams.value = []
    browseTotal.value = 0
    ownRanking.value = null
    error.value = null
    unsubscribeFromRankingUpdates()
  }

  return {
    browseTeams,
    browseTotal,
    ownRanking,
    loading,
    error,
    loadBrowseTeams,
    loadOwnRanking,
    subscribeToRankingUpdates,
    unsubscribeFromRankingUpdates,
    clearRankings
  }
})
