import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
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
  const browseGroups = ref([])
  const browseTeams = ref([])
  const browseTotal = ref(0)
  const ownRanking = ref(null)
  const loading = ref(false)
  const error = ref(null)
  let channel = null
  let reloadTimer = null
  let reloadHandler = null
  let browseRequest = 0

  const loadBrowseGroups = async ({ sportId = '', quiet = false } = {}) => {
    const request = ++browseRequest
    if (!quiet) loading.value = true
    error.value = null
    browseTeams.value = []
    browseTotal.value = 0

    try {
      if (!sportId) {
        browseGroups.value = []
        return { data: [], error: null }
      }
      const { data, error: queryError } = await supabase.rpc('ranking_groups', { p_sport_id: sportId })
      if (request !== browseRequest) return { data: browseGroups.value, error: null }
      if (queryError) throw queryError
      browseGroups.value = data || []
      return { data: browseGroups.value, error: null }
    } catch (loadError) {
      if (request !== browseRequest) return { data: browseGroups.value, error: null }
      console.error('Error loading ranking groups:', loadError)
      error.value = loadError
      browseGroups.value = []
      return { data: [], error: loadError }
    } finally {
      if (request === browseRequest) loading.value = false
    }
  }

  // With an age group and gender, lists that group's ranked teams.
  // Without them, searches every group of the sport by team name.
  const loadBrowseTeams = async ({ sportId = '', ageGroup = '', gender = '', teamName = '', quiet = false } = {}) => {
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
        .eq('sport_id', sportId)

      const mappedGenders = storedGendersForMapped(gender)
      if (ageGroup && mappedGenders) {
        query = query
          .eq('age_group', ageGroup)
          .in('gender', mappedGenders)
          .order('follower_rank', { ascending: true })
          .order('name', { ascending: true })
      } else {
        const nameTerm = String(teamName || '').trim()
        query = query
          .ilike('name', `%${nameTerm}%`)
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
      if (request === browseRequest) loading.value = false
    }
  }

  const loadOwnRanking = async (teamId) => {
    if (!teamId) {
      ownRanking.value = null
      return { data: null, error: null }
    }
    const isCurrent = startSessionCheck()

    const { data, error: queryError } = await supabase
      .from('teams')
      .select('id, name, sport_id, age_group, gender, status, active, rating, follower_count, follower_rank')
      .eq('id', teamId)
      .maybeSingle()

    if (!isCurrent()) return { data: null, error: null }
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
    browseRequest += 1
    browseGroups.value = []
    browseTeams.value = []
    browseTotal.value = 0
    ownRanking.value = null
    error.value = null
    unsubscribeFromRankingUpdates()
  }

  return {
    browseGroups,
    browseTeams,
    browseTotal,
    ownRanking,
    loading,
    error,
    loadBrowseGroups,
    loadBrowseTeams,
    loadOwnRanking,
    subscribeToRankingUpdates,
    unsubscribeFromRankingUpdates,
    clearRankings
  }
})
