import { defineStore } from 'pinia'
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'

// Public team fields only. Rank, rating, and record are not stored or computed here.
const RANKING_TEAM_SELECT = `
  id,
  user_id,
  name,
  sport_id,
  age_group,
  skill_level,
  city,
  state,
  logo_url,
  status,
  active,
  season,
  season_year,
  sport:sports(*)
`

export const useRankingsStore = defineStore('rankings', () => {
  const browseTeams = ref([])
  const loading = ref(false)
  const error = ref(null)

  const loadBrowseTeams = async ({ sportId = '', ageGroup = '', skillLevel = '' } = {}) => {
    loading.value = true
    error.value = null

    try {
      let query = supabase
        .from('teams')
        .select(RANKING_TEAM_SELECT)
        .eq('status', 'Active')
        .eq('active', true)
        .order('name')

      if (sportId) {
        query = query.eq('sport_id', sportId)
      }
      if (ageGroup) {
        query = query.eq('age_group', ageGroup)
      }
      if (skillLevel) {
        query = query.eq('skill_level', skillLevel)
      }

      const { data, error: queryError } = await query
      if (queryError) throw queryError

      browseTeams.value = data || []
      return { data: browseTeams.value, error: null }
    } catch (loadError) {
      console.error('Error loading ranking browse teams:', loadError)
      error.value = loadError
      browseTeams.value = []
      return { data: [], error: loadError }
    } finally {
      loading.value = false
    }
  }

  const clearRankings = () => {
    browseTeams.value = []
    error.value = null
  }

  return {
    browseTeams,
    loading,
    error,
    loadBrowseTeams,
    clearRankings
  }
})
