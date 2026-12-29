import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useMessagesStore } from './messages.js'
import { geocodeAddress } from '../services/geocoding.js'
import { skillDistance } from '../data/sportOptions.js'
import { allowedSeasonYears } from '../data/seasonOptions.js'
import { normalizeTeamRating } from '../data/teamRating.js'
import { resolvedTeamGender, storedGendersForMapped } from '../data/teamGender.js'

const PUBLIC_TEAM_COLUMNS = `
  id,
  user_id,
  name,
  sport_id,
  age_group,
  gender,
  skill_level,
  city,
  state,
  zip,
  home_venue,
  description,
  logo_url,
  status,
  active,
  latitude,
  longitude,
  geocoded_at,
  geocoding_failed,
  season,
  season_year,
  rating,
  join_code,
  requires_guardian,
  listing_status,
  created_at,
  updated_at
`

const PUBLIC_TEAM_SELECT = `
  ${PUBLIC_TEAM_COLUMNS},
  sport:sports(*)
`

const MATCH_REQUEST_TEAM_SELECT = `
  *,
  requesting_team:teams!requesting_team_id(${PUBLIC_TEAM_SELECT}),
  target_team:teams!target_team_id(${PUBLIC_TEAM_SELECT})
`

export const useTeamStore = defineStore('teams', () => {
  // State
  const teams = ref([])
  let teamsWriteVersion = 0
  const sports = ref([])
  const loading = ref(false)
  const selectedTeam = ref(null)

  // Get auth and notification stores
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  // Getters
  const userTeams = computed(() => teams.value)
  const activeTeams = computed(() => userTeams.value.filter(team => team.status === 'Active'))

  // Sports Management
  const loadSports = async () => {
    try {
      const { data, error } = await supabase
        .from('sports')
        .select('*')
        .order('name')

      if (error) throw error
      sports.value = data
      return { data, error: null }
    } catch (error) {
      console.error('Error loading sports:', error)
      return { data: null, error }
    }
  }

  const getSportById = (sportId) => {
    return sports.value.find(sport => sport.id === sportId)
  }

  const getSportByName = (sportName) => {
    return sports.value.find(sport => sport.name === sportName)
  }

  const attachOwnPrivateFields = async (teamRows) => {
    if (!teamRows?.length) return teamRows || []

    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_own_team_private_fields')
    if (!isCurrent()) return teamRows
    if (error) {
      console.warn('Could not load private team fields:', error)
      return teamRows
    }

    const privateById = Object.fromEntries((data || []).map(row => [row.id, row]))
    return teamRows.map(team => ({
      ...team,
      phone: privateById[team.id]?.phone ?? null,
      venue_address: privateById[team.id]?.venue_address ?? null
    }))
  }

  const todayDateString = () => new Date().toISOString().split('T')[0]

  const getTeamIdsMatchingAvailability = async (availability) => {
    if (!availability) return null

    const { data, error } = await supabase
      .from('team_availability')
      .select('team_id, type')
      .gte('date', todayDateString())
      .in('type', availability === 'host' ? ['available'] : availability === 'travel' ? ['travel'] : ['available', 'travel'])

    if (error) throw error

    const typesByTeam = {}
    for (const row of data || []) {
      if (!typesByTeam[row.team_id]) typesByTeam[row.team_id] = new Set()
      typesByTeam[row.team_id].add(row.type)
    }

    return Object.entries(typesByTeam)
      .filter(([, types]) => {
        if (availability === 'host') return types.has('available')
        if (availability === 'travel') return types.has('travel')
        if (availability === 'both') return types.has('available') && types.has('travel')
        return true
      })
      .map(([teamId]) => teamId)
  }

  // Geocoding helper function
  const geocodeTeamLocation = async (city, state) => {
    if (!city || !state) {
      return {
        latitude: null,
        longitude: null,
        geocoded_at: null,
        geocoding_failed: false
      }
    }

    try {
      const address = `${city}, ${state}`
      console.log(`Geocoding team location: ${address}`)
      
      const result = await geocodeAddress(address)
      
      if (result.success && result.latitude && result.longitude) {
        return {
          latitude: result.latitude,
          longitude: result.longitude,
          geocoded_at: new Date().toISOString(),
          geocoding_failed: false
        }
      } else {
        console.warn('Geocoding failed:', result.error)
        return {
          latitude: null,
          longitude: null,
          geocoded_at: null,
          geocoding_failed: true
        }
      }
    } catch (error) {
      console.error('Geocoding error:', error)
      return {
        latitude: null,
        longitude: null,
        geocoded_at: null,
        geocoding_failed: true
      }
    }
  }

  // Logo Management
  const uploadTeamLogo = async (file, teamId) => {
    try {
      // Validate file type
      const allowedTypes = ['image/jpeg', 'image/png', 'image/gif', 'image/webp']
      if (!allowedTypes.includes(file.type)) {
        throw new Error('Please upload a valid image file (JPEG, PNG, GIF, or WebP)')
      }

      // Validate file size (max 5MB)
      const maxSize = 5 * 1024 * 1024 // 5MB
      if (file.size > maxSize) {
        throw new Error('File size must be less than 5MB')
      }

      // Create unique filename
      const fileExt = file.name.split('.').pop().toLowerCase()
      const fileName = `${authStore.user.id}/${teamId}.${fileExt}`

      // Upload to Supabase storage
      const { data: uploadData, error: uploadError } = await supabase.storage
        .from('team-logos')
        .upload(fileName, file, {
          cacheControl: '3600',
          upsert: true // Replace existing file
        })

      if (uploadError) throw uploadError

      // Get public URL
      const { data: urlData } = supabase.storage
        .from('team-logos')
        .getPublicUrl(fileName)

      return { data: urlData.publicUrl, error: null }
    } catch (error) {
      console.error('Error uploading logo:', error)
      notificationStore.error('Upload Failed', error.message)
      return { data: null, error }
    }
  }

  const deleteTeamLogo = async (teamId) => {
    try {
      // List all files for this team to find the logo
      const { data: files, error: listError } = await supabase.storage
        .from('team-logos')
        .list(`${authStore.user.id}`, {
          search: teamId
        })

      if (listError) throw listError

      // Delete all logo files for this team
      if (files && files.length > 0) {
        const filesToDelete = files
          .filter(file => file.name.startsWith(teamId))
          .map(file => `${authStore.user.id}/${file.name}`)

        if (filesToDelete.length > 0) {
          const { error: deleteError } = await supabase.storage
            .from('team-logos')
            .remove(filesToDelete)

          if (deleteError) throw deleteError
        }
      }

      return { error: null }
    } catch (error) {
      console.error('Error deleting logo:', error)
      notificationStore.error('Delete Failed', error.message)
      return { error }
    }
  }

  // Team CRUD Operations
  const createTeam = async (teamData) => {
    try {
      loading.value = true

      // Get sport ID from sport name
      const sport = getSportByName(teamData.sport)
      if (!sport) {
        throw new Error('Invalid sport selected')
      }

      // Geocode the team location
      const geocodeResult = await geocodeTeamLocation(teamData.city, teamData.state)

      const season = String(teamData.season || '').trim()
      const seasonYear = Number(teamData.seasonYear)
      if (!season) throw new Error('Season is required')
      if (!allowedSeasonYears().includes(seasonYear)) {
        throw new Error('Season year must be the current year or next year')
      }
      if (!resolvedTeamGender(teamData.sport, teamData.gender)) {
        throw new Error('Gender is required')
      }

      const rating = normalizeTeamRating(teamData.rating)

      const newTeam = {
        user_id: authStore.user.id,
        name: teamData.name,
        sport_id: sport.id,
        age_group: teamData.ageGroup,
        gender: resolvedTeamGender(teamData.sport, teamData.gender) || null,
        skill_level: teamData.skillLevel,
        season,
        season_year: seasonYear,
        rating,
        phone: teamData.phone,
        city: teamData.city,
        state: teamData.state,
        zip: teamData.zip,
        home_venue: teamData.homeVenue,
        venue_address: teamData.venueAddress,
        description: teamData.description,
        requires_guardian: teamData.requiresGuardian !== false,
        requires_guardian_confirmed: true,
        status: 'Active',
        listing_status: 'official',
        // Add geocoding results
        latitude: geocodeResult.latitude,
        longitude: geocodeResult.longitude,
        geocoded_at: geocodeResult.geocoded_at,
        geocoding_failed: geocodeResult.geocoding_failed
      }

      const { data, error } = await supabase
        .from('teams')
        .insert([newTeam])
        .select(PUBLIC_TEAM_SELECT)
        .single()

      if (error) throw error
      data.phone = teamData.phone
      data.venue_address = teamData.venueAddress

      // Handle logo upload if provided
      let logoUrl = null
      if (teamData.logo && teamData.logo instanceof File) {
        const logoResult = await uploadTeamLogo(teamData.logo, data.id)
        if (logoResult.error) {
          // Log error but don't fail team creation
          console.warn('Logo upload failed:', logoResult.error)
        } else {
          logoUrl = logoResult.data
          
          // Update team with logo URL
          const { error: updateError } = await supabase
            .from('teams')
            .update({ logo_url: logoUrl })
            .eq('id', data.id)

          if (updateError) {
            console.warn('Failed to update team with logo URL:', updateError)
          } else {
            data.logo_url = logoUrl
          }
        }
      }

      // Add to local teams array
      teamsWriteVersion += 1
      teams.value.push(data)
      
      notificationStore.success('Team Created! 🎉', `${teamData.name} has been successfully created.`)
      return { data, error: null }
    } catch (error) {
      console.error('Error creating team:', error)
      notificationStore.error('Creation Failed', error.message)
      return { data: null, error }
    } finally {
      loading.value = false
    }
  }

  const updateTeam = async (teamId, teamData) => {
    try {
      loading.value = true

      // Get sport ID from sport name if sport is being updated
      let updateData = { ...teamData }
      if (teamData.sport) {
        const sport = getSportByName(teamData.sport)
        if (!sport) {
          throw new Error('Invalid sport selected')
        }
        updateData.sport_id = sport.id
        delete updateData.sport // Remove sport name, use sport_id
      }

      // Handle logo upload if provided
      let logoUrl = updateData.logo_url // Keep existing logo URL
      if (teamData.logo && teamData.logo instanceof File) {
        const logoResult = await uploadTeamLogo(teamData.logo, teamId)
        if (logoResult.error) {
          throw new Error(`Logo upload failed: ${logoResult.error.message}`)
        } else {
          logoUrl = logoResult.data
        }
      } else if (teamData.deleteLogo) {
        // Delete existing logo if requested
        await deleteTeamLogo(teamId)
        logoUrl = null
      }

      // Check if location has changed and geocode if needed
      let geocodeResult = {}
      if (updateData.city || updateData.state) {
        // Find the existing team to compare location
        const existingTeam = teams.value.find(t => t.id === teamId)
        const locationChanged = existingTeam && (
          (updateData.city && updateData.city !== existingTeam.city) ||
          (updateData.state && updateData.state !== existingTeam.state)
        )
        
        if (locationChanged || !existingTeam?.latitude) {
          // Location changed or coordinates missing, geocode again
          const city = updateData.city || existingTeam?.city
          const state = updateData.state || existingTeam?.state
          geocodeResult = await geocodeTeamLocation(city, state)
        }
      }

      // Map form fields to database fields
      const season = String(updateData.season || '').trim()
      const seasonYear = Number(updateData.seasonYear)
      const existingTeam = teams.value.find(t => t.id === teamId)
      if (!season) throw new Error('Season is required')
      if (!allowedSeasonYears(existingTeam?.season_year).includes(seasonYear)) {
        throw new Error('Season year must be the current year or next year')
      }
      const sportName = updateData.sport || getSportById(updateData.sport_id)?.name || existingTeam?.sport?.name
      if (!resolvedTeamGender(sportName, updateData.gender)) {
        throw new Error('Gender is required')
      }

      const rating = normalizeTeamRating(updateData.rating)

      const dbUpdateData = {
        name: updateData.name,
        sport_id: updateData.sport_id,
        age_group: updateData.ageGroup,
        gender: resolvedTeamGender(sportName, updateData.gender) || null,
        skill_level: updateData.skillLevel,
        season,
        season_year: seasonYear,
        rating,
        phone: updateData.phone,
        city: updateData.city,
        state: updateData.state,
        zip: updateData.zip,
        home_venue: updateData.homeVenue,
        venue_address: updateData.venueAddress,
        description: updateData.description,
        requires_guardian: updateData.requiresGuardian !== false,
        requires_guardian_confirmed: true,
        logo_url: logoUrl,
        updated_at: new Date().toISOString(),
        // Add geocoding results if location was updated
        ...geocodeResult
      }

      // Remove undefined values
      Object.keys(dbUpdateData).forEach(key => 
        dbUpdateData[key] === undefined && delete dbUpdateData[key]
      )

      const { data, error } = await supabase
        .from('teams')
        .update(dbUpdateData)
        .eq('id', teamId)
        .select(PUBLIC_TEAM_SELECT)
        .single()

      if (error) throw error
      data.phone = updateData.phone
      data.venue_address = updateData.venueAddress

      // Update local teams array
      teamsWriteVersion += 1
      const index = teams.value.findIndex(team => team.id === teamId)
      if (index !== -1) {
        teams.value[index] = data
      }

      notificationStore.success('Team Updated! ✅', `${data.name} has been successfully updated.`)
      return { data, error: null }
    } catch (error) {
      console.error('Error updating team:', error)
      notificationStore.error('Update Failed', error.message)
      return { data: null, error }
    } finally {
      loading.value = false
    }
  }

  const deleteTeam = async (teamId) => {
    try {
      loading.value = true

      // Soft delete: mark team as inactive instead of deleting
      const { error } = await supabase
        .from('teams')
        .update({ active: false })
        .eq('id', teamId)

      if (error) throw error

      // Remove from local teams array (since we only show active teams)
      teamsWriteVersion += 1
      teams.value = teams.value.filter(team => team.id !== teamId)

      notificationStore.success('Team Deactivated', 'Team has been deactivated and will no longer appear in searches.')
      return { error: null }
    } catch (error) {
      console.error('Error deactivating team:', error)
      notificationStore.error('Deactivation Failed', error.message)
      return { error }
    } finally {
      loading.value = false
    }
  }

  const reactivateTeam = async (teamId) => {
    try {
      loading.value = true

      // Reactivate: mark team as active
      const { error } = await supabase
        .from('teams')
        .update({ active: true })
        .eq('id', teamId)

      if (error) throw error

      notificationStore.success('Team Reactivated', 'Team has been reactivated and will appear in searches again.')
      return { error: null }
    } catch (error) {
      console.error('Error reactivating team:', error)
      notificationStore.error('Reactivation Failed', error.message)
      return { error }
    } finally {
      loading.value = false
    }
  }

  const loadInactiveTeams = async () => {
    const userId = authStore.user?.id
    if (!userId) return { data: [], error: null }
    const isCurrent = startSessionCheck()
    try {
      loading.value = true

      const { data: staffRows, error: staffError } = await supabase
        .from('team_staff')
        .select('team_id')
        .eq('user_id', userId)
      if (!isCurrent()) return { data: [], error: null }
      if (staffError) throw staffError
      const staffTeamIds = (staffRows || []).map(row => row.team_id)
      if (!staffTeamIds.length) {
        return { data: [], error: null }
      }

      const { data, error } = await supabase
        .from('teams')
        .select(`
          ${PUBLIC_TEAM_COLUMNS},
          sport:sports(*)
        `)
        .in('id', staffTeamIds)
        .eq('active', false) // Only load inactive teams
        .order('updated_at', { ascending: false })

      if (error) throw error

      if (!isCurrent()) return { data: [], error: null }
      const rows = await attachOwnPrivateFields(data || [])
      return { data: isCurrent() ? rows : [], error: null }
    } catch (error) {
      if (!isCurrent()) return { data: [], error: null }
      console.error('Error loading inactive teams:', error)
      notificationStore.error('Loading Failed', 'Failed to load inactive teams.')
      return { data: null, error }
    } finally {
      loading.value = false
    }
  }

  const loadUserTeams = async () => {
    const userId = authStore.user?.id
    if (!userId) {
      teams.value = []
      return { data: [], error: null }
    }
    const isCurrent = startSessionCheck()
    const version = teamsWriteVersion
    try {
      loading.value = true

      const { data: staffRows, error: staffError } = await supabase
        .from('team_staff')
        .select('team_id')
        .eq('user_id', userId)
      if (!isCurrent()) return { data: [], error: null }
      if (staffError) throw staffError
      const staffTeamIds = (staffRows || []).map(row => row.team_id)
      if (!staffTeamIds.length) {
        teams.value = []
        return { data: [], error: null }
      }

      const { data, error } = await supabase
        .from('teams')
        .select(`
          ${PUBLIC_TEAM_COLUMNS},
          sport:sports(*),
          match_requests_made:match_requests!requesting_team_id(count),
          match_requests_received:match_requests!target_team_id(count)
        `)
        .in('id', staffTeamIds)
        .eq('active', true) // Only load active teams
        .order('created_at', { ascending: false })

      if (error) throw error

      if (!isCurrent()) return { data: [], error: null }
      const teamsWithPrivateFields = await attachOwnPrivateFields(data || [])
      if (!isCurrent()) return { data: [], error: null }
      // A team saved while this load was running would be replaced by older data.
      if (version !== teamsWriteVersion) return loadUserTeams()
      teams.value = teamsWithPrivateFields.map(team => ({
        ...team,
        // Add computed fields for the UI
        totalMatches: (team.match_requests_made?.[0]?.count || 0) + (team.match_requests_received?.[0]?.count || 0)
      }))

      return { data: teams.value, error: null }
    } catch (error) {
      if (!isCurrent()) return { data: [], error: null }
      console.error('Error loading teams:', error)
      notificationStore.error('Loading Failed', 'Failed to load your teams.')
      return { data: null, error }
    } finally {
      loading.value = false
    }
  }

  const getTeamById = async (teamId) => {
    try {
      const { data, error } = await supabase
        .from('teams')
        .select(`
          ${PUBLIC_TEAM_SELECT},
          availability:team_availability(*)
        `)
        .eq('id', teamId)
        .single()

      if (error) throw error

      if (teams.value.some(team => team.id === data?.id) || data?.user_id === authStore.user?.id) {
        const [teamWithPrivateFields] = await attachOwnPrivateFields([data])
        return { data: teamWithPrivateFields, error: null }
      }

      return { data, error: null }
    } catch (error) {
      console.error('Error fetching team:', error)
      return { data: null, error }
    }
  }

  // Team Availability Management
  const addTeamAvailability = async (teamId, availabilityData, suppressNotification = false) => {
    try {
      const insertData = {
        team_id: teamId,
        date: availabilityData.date,
        type: availabilityData.type,
        notes: availabilityData.notes,
        all_day: availabilityData.allDay || false
      }

      // Only add time and duration for host availability when not all day
      if (availabilityData.type === 'available' && !availabilityData.allDay) {
        if (!availabilityData.time) {
          throw new Error('Start time is required for hosting availability when not all-day')
        }
        insertData.time = availabilityData.time
        insertData.duration = parseFloat(availabilityData.duration) || 2
      } else {
        // Explicitly set time and duration to null for travel and other types
        insertData.time = null
        insertData.duration = null
      }

      const { data, error } = await supabase
        .from('team_availability')
        .insert([insertData])
        .select()
        .single()

      if (error) {
        // Provide more specific error messages
        if (error.code === '23505') {
          throw new Error('Availability already exists for this date and team')
        } else if (error.code === '23503') {
          throw new Error('Invalid team ID')
        } else if (error.code === '23514') {
          throw new Error('Invalid data format - please check all required fields')
        } else {
          throw new Error(`Database error: ${error.message}`)
        }
      }

      if (!suppressNotification) {
        notificationStore.success('Availability Added', 'Team availability has been updated.')
      }
      return { data, error: null }
    } catch (error) {
      console.error('Error adding availability:', error)
      if (!suppressNotification) {
        notificationStore.error('Failed to Add Availability', error.message)
      }
      return { data: null, error }
    }
  }

  const updateTeamAvailability = async (availabilityId, availabilityData) => {
    try {
      const updateData = {
        date: availabilityData.date,
        type: availabilityData.type,
        notes: availabilityData.notes,
        all_day: availabilityData.allDay || false
      }

      // Only add time and duration for host availability when not all day
      if (availabilityData.type === 'available' && !availabilityData.allDay) {
        updateData.time = availabilityData.time
        updateData.duration = parseFloat(availabilityData.duration)
      } else {
        // Clear time and duration for travel or all-day availability
        updateData.time = null
        updateData.duration = null
      }

      const { data, error } = await supabase
        .from('team_availability')
        .update(updateData)
        .eq('id', availabilityId)
        .select()
        .single()

      if (error) throw error

      notificationStore.success('Availability Updated', 'Team availability has been updated.')
      return { data, error: null }
    } catch (error) {
      console.error('Error updating availability:', error)
      notificationStore.error('Failed to Update Availability', error.message)
      return { data: null, error }
    }
  }

  const deleteTeamAvailability = async (availabilityId) => {
    try {
      const { error } = await supabase
        .from('team_availability')
        .delete()
        .eq('id', availabilityId)

      if (error) throw error

      notificationStore.success('Availability Removed', 'Team availability has been removed.')
      return { error: null }
    } catch (error) {
      console.error('Error deleting availability:', error)
      notificationStore.error('Failed to Remove Availability', error.message)
      return { error }
    }
  }

  const getTeamAvailability = async (teamId, startDate = null, endDate = null) => {
    try {
      let query = supabase
        .from('team_availability')
        .select('*')
        .eq('team_id', teamId)
        .order('date', { ascending: true })

      if (startDate) {
        query = query.gte('date', startDate)
      }
      if (endDate) {
        query = query.lte('date', endDate)
      }

      const { data, error } = await query

      if (error) throw error
      return { data, error: null }
    } catch (error) {
      console.error('Error fetching team availability:', error)
      return { data: null, error }
    }
  }

  // Match Request Management
  const sendMatchRequest = async (requestData) => {
    try {
      const messagesStore = useMessagesStore()
      await messagesStore.loadBlocks()
      if (messagesStore.isBlockedPair(requestData.requestingTeamId, requestData.targetTeamId)) {
        throw new Error('This conversation is blocked after a report.')
      }

      // Check if a match request already exists between these teams (in either direction)
      const { data: existingRequests, error: checkError } = await supabase
        .from('match_requests')
        .select('id')
        .or(`and(requesting_team_id.eq.${requestData.requestingTeamId},target_team_id.eq.${requestData.targetTeamId}),and(requesting_team_id.eq.${requestData.targetTeamId},target_team_id.eq.${requestData.requestingTeamId})`)

      if (checkError) throw checkError

      if (existingRequests && existingRequests.length > 0) {
        // Return the existing match request instead of creating a new one
        const { data: existingRequest, error: fetchError } = await supabase
          .from('match_requests')
          .select(MATCH_REQUEST_TEAM_SELECT)
          .eq('id', existingRequests[0].id)
          .single()

        if (fetchError) throw fetchError

        // Return the existing request with a flag to indicate it's existing
        return { 
          data: existingRequest, 
          error: null, 
          isExisting: true,
          newMessage: requestData.message,
          sendingTeamId: requestData.requestingTeamId,
          receivingTeamId: requestData.targetTeamId
        }
      }

      // No existing request found, create a new one
      const { data, error } = await supabase
        .from('match_requests')
        .insert([{
          requesting_team_id: requestData.requestingTeamId,
          target_team_id: requestData.targetTeamId,
          preferred_dates: requestData.preferredDates,
          message: requestData.message
        }])
        .select(MATCH_REQUEST_TEAM_SELECT)
        .single()

      if (error) throw error

      return { data, error: null }
    } catch (error) {
      console.error('Error sending match request:', error)
      notificationStore.error('Failed to Send Request', error.message)
      return { data: null, error }
    }
  }

  // Get combined availability for multiple teams (for match request dropdowns)
  const getCombinedAvailability = async (teamIds, startDate = null, endDate = null) => {
    try {
      let query = supabase
        .from('team_availability')
        .select(`
          *,
          team:teams(id, name)
        `)
        .in('team_id', teamIds)
        .in('type', ['available', 'travel']) // Only show available dates, not unavailable
        .order('date', { ascending: true })

      if (startDate) {
        query = query.gte('date', startDate)
      } else {
        // Default to today onwards
        query = query.gte('date', new Date().toISOString().split('T')[0])
      }
      
      if (endDate) {
        query = query.lte('date', endDate)
      }

      const { data, error } = await query

      if (error) throw error

      // Group by date and format for dropdown
      const groupedByDate = {}
      data.forEach(availability => {
        const date = availability.date
        if (!groupedByDate[date]) {
          groupedByDate[date] = {
            date,
            teams: [],
            formatted: formatDateForDropdown(date)
          }
        }
        groupedByDate[date].teams.push({
          ...availability,
          team_name: availability.team.name
        })
      })

      // Convert to array and sort
      const availableDates = Object.values(groupedByDate)
        .sort((a, b) => new Date(a.date) - new Date(b.date))

      return { data: availableDates, error: null }
    } catch (error) {
      console.error('Error fetching combined availability:', error)
      return { data: null, error }
    }
  }

  // Get future available dates for a team in a simple format
  const getFutureAvailableDates = async (teamId, limit = 10) => {
    try {
      const { data, error } = await supabase
        .from('team_availability')
        .select('date, time, type, notes')
        .eq('team_id', teamId)
        .in('type', ['available', 'travel'])
        .gte('date', new Date().toISOString().split('T')[0])
        .order('date', { ascending: true })
        .limit(limit)

      if (error) throw error
      return { data, error: null }
    } catch (error) {
      console.error('Error fetching future available dates:', error)
      return { data: null, error }
    }
  }

  // Helper function to format dates for dropdown
  const formatDateForDropdown = (dateString) => {
    const date = new Date(dateString)
    const now = new Date()
    const tomorrow = new Date(now)
    tomorrow.setDate(tomorrow.getDate() + 1)
    
    if (date.toDateString() === now.toDateString()) {
      return 'Today'
    } else if (date.toDateString() === tomorrow.toDateString()) {
      return 'Tomorrow'
    } else {
      return date.toLocaleDateString('en-US', { 
        weekday: 'short', 
        month: 'short', 
        day: 'numeric',
        year: date.getFullYear() !== now.getFullYear() ? 'numeric' : undefined
      })
    }
  }

  const getMatchRequests = async (type = 'all') => {
    try {
      let query = supabase
        .from('match_requests')
        .select(MATCH_REQUEST_TEAM_SELECT)
        .order('created_at', { ascending: false })

      if (type === 'sent') {
        query = query.in('requesting_team_id', userTeams.value.map(t => t.id))
      } else if (type === 'received') {
        query = query.in('target_team_id', userTeams.value.map(t => t.id))
      } else {
        // Get both sent and received
        const userTeamIds = userTeams.value.map(t => t.id)
        query = query.or(`requesting_team_id.in.(${userTeamIds.join(',')}),target_team_id.in.(${userTeamIds.join(',')})`)
      }

      const { data, error } = await query

      if (error) throw error
      return { data, error: null }
    } catch (error) {
      console.error('Error fetching match requests:', error)
      return { data: null, error }
    }
  }

  const updateMatchRequestStatus = async (requestId, status, responseMessage = null) => {
    try {
      const updateData = { 
        status,
        updated_at: new Date().toISOString()
      }
      
      if (responseMessage) {
        updateData.response_message = responseMessage
      }

      const { data, error } = await supabase
        .from('match_requests')
        .update(updateData)
        .eq('id', requestId)
        .select(MATCH_REQUEST_TEAM_SELECT)
        .single()

      if (error) throw error

      const statusMessages = {
        accepted: 'Match request accepted! 🎉',
        declined: 'Match request declined.',
        cancelled: 'Match request cancelled.'
      }

      notificationStore.success('Request Updated', statusMessages[status] || 'Match request status updated.')
      return { data, error: null }
    } catch (error) {
      console.error('Error updating match request:', error)
      notificationStore.error('Failed to Update Request', error.message)
      return { data: null, error }
    }
  }

  const getOpenDates = async (teamId) => {
    const { data, error } = await supabase
      .from('team_availability')
      .select('date, type')
      .eq('team_id', teamId)
      .gte('date', todayDateString())
      .in('type', ['available', 'travel'])
      .order('date', { ascending: true })

    if (error) throw error
    return data || []
  }

  const compatibleOverlap = (viewerType, otherType) => {
    return (viewerType === 'available' && otherType === 'travel')
      || (viewerType === 'travel' && otherType === 'available')
  }

  // Teams that can host when this team travels, or travel when this team hosts, on the same date.
  const getCompatibleOpponentOverlaps = async (teamId) => {
    const openDates = await getOpenDates(teamId)
    if (openDates.length === 0) {
      return { hasOpenDates: false, overlapsByTeam: {} }
    }

    const dates = [...new Set(openDates.map(row => row.date))]
    const viewerByDate = {}
    for (const row of openDates) {
      viewerByDate[row.date] = row.type
    }

    const { data, error } = await supabase
      .from('team_availability')
      .select('team_id, date, type')
      .in('date', dates)
      .in('type', ['available', 'travel'])
      .neq('team_id', teamId)

    if (error) throw error

    const overlapsByTeam = {}
    for (const row of data || []) {
      if (!compatibleOverlap(viewerByDate[row.date], row.type)) continue
      if (!overlapsByTeam[row.team_id]) overlapsByTeam[row.team_id] = []
      overlapsByTeam[row.team_id].push({
        date: row.date,
        viewerType: viewerByDate[row.date],
        otherType: row.type
      })
    }

    return { hasOpenDates: true, openDates, overlapsByTeam }
  }

  const discoverForTeam = async (teamId, filters = {}) => {
    const { data, error } = await supabase.rpc('discover_for_team', {
      p_team_id: teamId,
      p_age_group: filters.ageGroup || null,
      p_skill_level: filters.skillLevel || null,
      p_distance_miles: filters.distance ? parseInt(filters.distance, 10) : null,
      p_availability: filters.availability || null,
      p_gender: filters.gender || null
    })
    if (error) return { data: null, error }
    return { data, error: null }
  }

  const discoverForTournament = async (tournamentId, filters = {}) => {
    const { data, error } = await supabase.rpc('discover_for_tournament', {
      p_tournament_id: tournamentId,
      p_age_group: filters.ageGroup || null,
      p_skill_level: filters.skillLevel || null,
      p_distance_miles: filters.distance ? parseInt(filters.distance, 10) : null,
      p_availability: filters.availability || null,
      p_gender: filters.gender || null,
      p_team_name: filters.teamName?.trim() || null
    })
    if (error) return { data: null, error }
    return { data, error: null }
  }

  // Discovery/Search Functions
  const searchTeams = async (filters = {}, userTeamSports = [], userTeamCoordinates = null) => {
    try {
      const availabilityTeamIds = await getTeamIdsMatchingAvailability(filters.availability)
      if (availabilityTeamIds && availabilityTeamIds.length === 0) {
        return { data: [], error: null }
      }

      if (filters.teamIds && filters.teamIds.length === 0) {
        return { data: [], error: null }
      }

      let query = supabase
        .from('teams')
        .select(PUBLIC_TEAM_SELECT)
        .neq('user_id', authStore.user?.id) // Don't show own teams
        .eq('status', 'Active')
        .eq('active', true) // Only show active teams
        .eq('listing_status', 'official')

      if (availabilityTeamIds) {
        query = query.in('id', availabilityTeamIds)
      }

      if (filters.teamIds) {
        query = query.in('id', filters.teamIds)
      }

      // IMPORTANT: Only show teams from sports that the user's teams play
      // This ensures volleyball teams never see hockey teams, etc.
      if (userTeamSports.length > 0) {
        query = query.in('sport_id', userTeamSports)
      }

      if (filters.sport) {
        const sport = getSportByName(filters.sport)
        if (sport) {
          query = query.eq('sport_id', sport.id)
        }
      }

      if (filters.ageGroup) {
        query = query.eq('age_group', filters.ageGroup)
      }

      const searchGenders = storedGendersForMapped(filters.gender)
      if (searchGenders) {
        query = query.in('gender', searchGenders)
      }

      if (filters.skillLevel) {
        query = query.eq('skill_level', filters.skillLevel)
      }

      if (filters.city) {
        query = query.ilike('city', `%${filters.city}%`)
      }

      if (filters.state) {
        query = query.ilike('state', `%${filters.state}%`)
      }

      // Distance filtering using PostGIS
      if (filters.distance && userTeamCoordinates && userTeamCoordinates.latitude && userTeamCoordinates.longitude) {
        const maxDistanceMiles = parseInt(filters.distance)
        
        // Use PostGIS to filter by distance
        // ST_DWithin uses meters, so convert miles to meters
        const maxDistanceMeters = maxDistanceMiles * 1609.34
        
        query = query.not('latitude', 'is', null)
                    .not('longitude', 'is', null)
        
        // Use RPC to call a custom function for distance filtering
        const { data: distanceFilteredData, error: distanceError } = await supabase
          .rpc('teams_within_distance', {
            user_lat: userTeamCoordinates.latitude,
            user_lng: userTeamCoordinates.longitude,
            max_distance_miles: maxDistanceMiles,
            sport_ids: userTeamSports.length > 0 ? userTeamSports : null,
            user_id_to_exclude: authStore.user?.id,
            age_group_filter: filters.ageGroup || null,
            skill_level_filter: filters.skillLevel || null,
            city_filter: filters.city || null,
            state_filter: filters.state || null,
            sport_name_filter: filters.sport || null,
            availability_filter: filters.availability || null,
            team_id_filter: filters.teamIds || null,
            gender_filter: filters.gender || null
          })
        
        if (distanceError) {
          console.warn('Distance filtering failed, falling back to basic search:', distanceError)
          // Fall back to basic search without distance
        } else {
          const allowedIds = availabilityTeamIds ? new Set(availabilityTeamIds) : null
          const overlapIds = filters.teamIds ? new Set(filters.teamIds) : null
          const teamsWithSport = (distanceFilteredData || [])
            .filter(team => !allowedIds || allowedIds.has(team.id))
            .filter(team => !overlapIds || overlapIds.has(team.id))
            .map(team => ({
              ...team,
              sport: team.sport || { name: team.sport_name || 'Unknown' }
            }))
          return { data: teamsWithSport, error: null }
        }
      }

      const { data, error } = await query.limit(50)

      if (error) throw error

      // If we have user coordinates but no distance filter, add distance info for sorting
      if (userTeamCoordinates && userTeamCoordinates.latitude && userTeamCoordinates.longitude) {
        const teamsWithDistance = data.map(team => {
          if (team.latitude && team.longitude) {
            // Calculate distance using Haversine formula
            const distance = calculateDistanceBetweenPoints(
              userTeamCoordinates.latitude,
              userTeamCoordinates.longitude,
              team.latitude,
              team.longitude
            )
            return { ...team, distance }
          }
          return { ...team, distance: null }
        })
        return { data: teamsWithDistance, error: null }
      }

      return { data, error: null }
    } catch (error) {
      console.error('Error searching teams:', error)
      return { data: null, error }
    }
  }

  // Tournament directors discover teams that marked host or travel on a tournament date.
  const searchTeamsForTournament = async (tournament, filters = {}) => {
    try {
      if (!tournament?.start_date || !tournament?.end_date) {
        return { data: [], error: null }
      }

      const availability = filters.availability
      const types = availability === 'host'
        ? ['available']
        : availability === 'travel'
          ? ['travel']
          : ['available', 'travel']

      const { data: availabilityRows, error: availabilityError } = await supabase
        .from('team_availability')
        .select('team_id, type, date')
        .gte('date', tournament.start_date)
        .lte('date', tournament.end_date)
        .in('type', types)
        .order('date', { ascending: true })

      if (availabilityError) throw availabilityError

      const datesByTeam = {}
      const typesByTeam = {}
      for (const row of availabilityRows || []) {
        if (!datesByTeam[row.team_id]) datesByTeam[row.team_id] = []
        if (!typesByTeam[row.team_id]) typesByTeam[row.team_id] = new Set()
        datesByTeam[row.team_id].push({ date: row.date, type: row.type })
        typesByTeam[row.team_id].add(row.type)
      }

      const teamIds = Object.keys(typesByTeam).filter(teamId => {
        const teamTypes = typesByTeam[teamId]
        if (availability === 'both') return teamTypes.has('available') && teamTypes.has('travel')
        return true
      })

      if (teamIds.length === 0) {
        return { data: [], error: null }
      }

      let query = supabase
        .from('teams')
        .select(PUBLIC_TEAM_SELECT)
        .in('id', teamIds)
        .neq('user_id', authStore.user?.id)
        .eq('status', 'Active')
        .eq('active', true)
        .eq('listing_status', 'official')

      if (tournament.sport_id) {
        query = query.eq('sport_id', tournament.sport_id)
      }
      if (filters.ageGroup) {
        query = query.eq('age_group', filters.ageGroup)
      }
      const tournamentGenders = storedGendersForMapped(filters.gender)
      if (tournamentGenders) {
        query = query.in('gender', tournamentGenders)
      }
      if (filters.skillLevel) {
        query = query.eq('skill_level', filters.skillLevel)
      }

      const { data, error } = await query.limit(50)
      if (error) throw error

      const origin = tournament.latitude && tournament.longitude
        ? { latitude: tournament.latitude, longitude: tournament.longitude }
        : null

      let teams = (data || []).map(team => {
        const distance = origin && team.latitude && team.longitude
          ? calculateDistanceBetweenPoints(origin.latitude, origin.longitude, team.latitude, team.longitude)
          : null
        return {
          ...team,
          distance,
          availableDates: datesByTeam[team.id] || []
        }
      })

      if (filters.distance && origin) {
        const maxDistance = parseInt(filters.distance, 10)
        teams = teams.filter(team => team.distance !== null && team.distance <= maxDistance)
      }

      return { data: teams, error: null }
    } catch (error) {
      console.error('Error searching teams for tournament:', error)
      return { data: null, error }
    }
  }

  // Helper function to calculate distance between two points (Haversine formula)
  const calculateDistanceBetweenPoints = (lat1, lng1, lat2, lng2) => {
    const R = 3959 // Earth's radius in miles
    const dLat = (lat2 - lat1) * Math.PI / 180
    const dLng = (lng2 - lng1) * Math.PI / 180
    const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
              Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
              Math.sin(dLng / 2) * Math.sin(dLng / 2)
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
    return R * c
  }

  // Calculate why two teams might be a good match
  const calculateMatchReasons = (yourTeam, theirTeam) => {
    const reasons = []
    
    // Helper function to get sport icon
    const getSportIcon = (sportName) => {
      const sportIcons = {
        'Soccer': '⚽',
        'Football': '🏈', 
        'Basketball': '🏀',
        'Baseball': '⚾',
        'Tennis': '🎾',
        'Volleyball': '🏐',
        'Hockey': '🏒',
        'Golf': '⛳',
        'Swimming': '🏊',
        'Track': '🏃',
        'Wrestling': '🤼',
        'Lacrosse': '🥍',
        'Softball': '🥎',
        'Field Hockey': '🏑'
      }
      return sportIcons[sportName] || '⚽'
    }
    
    // Same sport (should always be true now)
    if (yourTeam.sport_id === theirTeam.sport_id) {
      const sportName = theirTeam.sport?.name || 'the same sport'
      reasons.push({
        type: 'sport',
        icon: getSportIcon(sportName),
        title: 'Same Sport',
        description: `Both teams play ${sportName}`
      })
    }

    // Age group compatibility
    if (yourTeam.age_group === theirTeam.age_group) {
      reasons.push({
        type: 'age',
        icon: '👥',
        title: 'Same Age Group',
        description: `Both teams are ${yourTeam.age_group}`
      })
    } else if (yourTeam.age_group && theirTeam.age_group) {
      // Check for compatible age groups (within 1-2 years)
      const yourAge = parseInt(yourTeam.age_group.replace(/[^\d]/g, ''), 10)
      const theirAge = parseInt(theirTeam.age_group.replace(/[^\d]/g, ''), 10)
      
      if (Number.isFinite(yourAge) && Number.isFinite(theirAge) && Math.abs(yourAge - theirAge) <= 2) {
        reasons.push({
          type: 'age',
          icon: '👦',
          title: 'Compatible Ages',
          description: `Close age groups: ${yourTeam.age_group} vs ${theirTeam.age_group}`
        })
      }
    }

    // Skill level compatibility
    const skillDiff = skillDistance(yourTeam.sport?.name, yourTeam.skill_level, theirTeam.skill_level)

    if (yourTeam.skill_level === theirTeam.skill_level) {
      reasons.push({
        type: 'skill',
        icon: '🎯',
        title: 'Perfect Skill Match',
        description: `Both teams are ${yourTeam.skill_level} level`
      })
    } else if (skillDiff === 1) {
      reasons.push({
        type: 'skill',
        icon: '⚖️',
        title: 'Compatible Skill Level',
        description: `Close skill levels: ${yourTeam.skill_level} vs ${theirTeam.skill_level}`
      })
    }

    // Geographic proximity
    if (yourTeam.state === theirTeam.state) {
      if (yourTeam.city === theirTeam.city) {
        reasons.push({
          type: 'location',
          icon: '📍',
          title: 'Same City',
          description: `Both teams are in ${yourTeam.city}, ${yourTeam.state}`
        })
      } else {
        reasons.push({
          type: 'location',
          icon: '🗺️',
          title: 'Same State',
          description: `Both teams are in ${yourTeam.state}`
        })
      }
    }

    // Hosting capabilities
    if (yourTeam.home_venue && theirTeam.home_venue) {
      reasons.push({
        type: 'hosting',
        icon: '🏟️',
        title: 'Both Can Host',
        description: 'Flexible venue options for games'
      })
    } else if (yourTeam.home_venue && !theirTeam.home_venue) {
      reasons.push({
        type: 'hosting',
        icon: '🏠',
        title: 'You Can Host',
        description: `Play at ${yourTeam.home_venue}`
      })
    } else if (!yourTeam.home_venue && theirTeam.home_venue) {
      reasons.push({
        type: 'hosting',
        icon: '✈️',
        title: 'They Can Host',
        description: `Play at ${theirTeam.home_venue}`
      })
    }

    // If we have very few reasons, add a general compatibility note
    if (reasons.length === 1) {
      reasons.push({
        type: 'general',
        icon: '🤝',
        title: 'Looking for Matches',
        description: 'Both teams are actively seeking games'
      })
    }

    return reasons
  }

  // Utility Functions
  const refreshTeams = () => {
    return loadUserTeams()
  }

  const clearTeams = () => {
    teams.value = []
    selectedTeam.value = null
    loading.value = false
  }

  // Auto-load sports when store is created
  loadSports()

  return {
    // State
    teams,
    sports,
    loading,
    selectedTeam,
    
    // Getters
    userTeams,
    activeTeams,
    
    // Sports
    loadSports,
    getSportById,
    getSportByName,
    
    // Logo
    uploadTeamLogo,
    deleteTeamLogo,
    
    // Team CRUD
    createTeam,
    updateTeam,
    deleteTeam,
    reactivateTeam,
    loadUserTeams,
    loadInactiveTeams,
    getTeamById,
    
    // Availability
    addTeamAvailability,
    updateTeamAvailability,
    deleteTeamAvailability,
    getTeamAvailability,
    getCombinedAvailability,
    getFutureAvailableDates,
    
    // Match Requests
    sendMatchRequest,
    getMatchRequests,
    updateMatchRequestStatus,
    
    // Discovery
    searchTeams,
    searchTeamsForTournament,
    discoverForTeam,
    discoverForTournament,
    getOpenDates,
    getCompatibleOpponentOverlaps,
    
    // Geocoding utilities
    geocodeTeamLocation,
    calculateDistanceBetweenPoints,
    
    // Retroactive geocoding for existing teams
    geocodeExistingTeams: async () => {
      try {
        // Find teams without coordinates
        const { data: teamsToGeocode, error } = await supabase
          .from('teams')
          .select('id, city, state, latitude, longitude')
          .eq('user_id', authStore.user?.id)
          .or('latitude.is.null,longitude.is.null')
          .not('geocoding_failed', 'eq', true) // Skip previously failed attempts
        
        if (error) throw error
        
        if (teamsToGeocode.length === 0) {
          notificationStore.info('All Set!', 'All your teams already have location data.')
          return { updated: 0, failed: 0 }
        }
        
        let updated = 0
        let failed = 0
        
        for (const team of teamsToGeocode) {
          if (team.city && team.state) {
            const geocodeResult = await geocodeTeamLocation(team.city, team.state)
            
            const { error: updateError } = await supabase
              .from('teams')
              .update({
                latitude: geocodeResult.latitude,
                longitude: geocodeResult.longitude,
                geocoded_at: geocodeResult.geocoded_at,
                geocoding_failed: geocodeResult.geocoding_failed
              })
              .eq('id', team.id)
            
            if (updateError) {
              console.error(`Failed to update team ${team.id}:`, updateError)
              failed++
            } else {
              updated++
            }
            
            // Rate limiting - wait 1 second between requests
            await new Promise(resolve => setTimeout(resolve, 1000))
          }
        }
        
        notificationStore.success(
          'Location Update Complete',
          `Updated ${updated} teams${failed > 0 ? `, ${failed} failed` : ''}.`
        )
        
        return { updated, failed }
      } catch (error) {
        console.error('Error geocoding existing teams:', error)
        notificationStore.error('Geocoding Error', error.message)
        return { updated: 0, failed: 0 }
      }
    },
    calculateMatchReasons,
    
    // Utilities
    refreshTeams,
    clearTeams
  }
})