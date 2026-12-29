import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useProfileStore } from './profile.js'

const PUBLIC_TEAM_SELECT = `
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
  join_code,
  season,
  season_year,
  rating,
  created_at,
  updated_at,
  sport:sports(*)
`

export const useRosterStore = defineStore('roster', () => {
  const rosterTeams = ref([])
  const myPlayers = ref([])
  const teamRoster = ref([])
  const invites = ref([])
  const loading = ref(false)

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const rosterTeamIds = computed(() => rosterTeams.value.map(team => team.id))

  const playerName = (player) => {
    if (!player) return ''
    return `${player.first_name} ${player.last_name}`.trim()
  }

  const inviteLink = (token) => `${window.location.origin}/invite/${token}`

  const claimPendingInvites = async () => {
    if (!authStore.user?.id) return { data: 0, error: null }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('claim_pending_player_invites')
    if (!isCurrent()) return { data: 0, error: null }
    if (error) {
      console.error('Error claiming roster invites:', error)
      return { data: 0, error }
    }
    return { data: data || 0, error: null }
  }

  const loadRosterContext = async () => {
    if (!authStore.user?.id) {
      rosterTeams.value = []
      myPlayers.value = []
      return { error: null }
    }

    const isCurrent = startSessionCheck()
    try {
      const { data: links, error: linkError } = await supabase
        .from('player_users')
        .select('player_id, relationship, player:players(id, first_name, last_name, avatar_url)')
        .eq('user_id', authStore.user.id)
      if (!isCurrent()) return { error: null }

      if (linkError) throw linkError

      myPlayers.value = (links || []).map(link => ({
        ...(link.player || {}),
        relationship: link.relationship
      })).filter(player => player.id)

      const playerIds = myPlayers.value.map(player => player.id)
      if (!playerIds.length) {
        rosterTeams.value = []
        return { error: null }
      }

      const { data: rosterRows, error: rosterError } = await supabase
        .from('team_roster')
        .select(`team_id, player_id, jersey_number, team:teams(${PUBLIC_TEAM_SELECT})`)
        .in('player_id', playerIds)

      if (rosterError) throw rosterError

      const teamsById = {}
      for (const row of rosterRows || []) {
        if (row.team && row.team.active !== false) {
          teamsById[row.team.id] = row.team
        }
      }
      if (!isCurrent()) return { error: null }
      rosterTeams.value = Object.values(teamsById)
      return { error: null }
    } catch (error) {
      if (!isCurrent()) return { error: null }
      console.error('Error loading roster context:', error)
      return { error }
    }
  }

  const loadPlayerDetails = async (teamId, playerId) => {
    const { data, error } = await supabase.rpc('get_roster_player_details', {
      team_uuid: teamId,
      player_uuid: playerId
    })
    if (error) return { data: null, error }
    const row = Array.isArray(data) ? data[0] : data
    return { data: row || null, error: null }
  }

  const loadTeamRoster = async (teamId) => {
    if (!teamId || !authStore.user?.id) {
      teamRoster.value = []
      return { data: [], error: null }
    }
    const isCurrent = startSessionCheck()

    loading.value = true
    try {
      const { data, error } = await supabase
        .from('team_roster')
        .select('id, team_id, player_id, jersey_number, created_at, player:players(id, first_name, last_name, avatar_url, created_by)')
        .eq('team_id', teamId)
        .order('created_at', { ascending: true })

      if (error) throw error

      const rows = []
      for (const row of data || []) {
        const { data: linkedUsers } = await supabase.rpc('get_roster_linked_users', {
          player_uuid: row.player_id
        })
        rows.push({
          ...row,
          linkedUsers: linkedUsers || []
        })
      }

      if (!isCurrent()) return { data: [], error: null }
      teamRoster.value = rows
      return { data: rows, error: null }
    } catch (error) {
      if (!isCurrent()) return { data: [], error: null }
      console.error('Error loading team roster:', error)
      notificationStore.error('Roster Failed', error.message)
      return { data: null, error }
    } finally {
      if (isCurrent()) loading.value = false
    }
  }

  const loadManagedPlayers = async () => {
    if (!authStore.user?.id) return []
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('players')
      .select('id, first_name, last_name, avatar_url, created_by')
      .order('last_name')
    if (!isCurrent()) return []
    if (error) throw error
    return data || []
  }

  const addPlayerToTeam = async ({ teamId, firstName, lastName, email, guardianEmail, jerseyNumber, existingPlayerId, photoFile }) => {
    try {
      let playerId = existingPlayerId || null
      const playerEmail = email?.trim().toLowerCase() || ''
      const guardian = guardianEmail?.trim().toLowerCase() || ''

      if (!playerId && !playerEmail && !guardian) {
        throw new Error('Enter a parent or guardian email, a player email, or both. The player email can be left blank.')
      }
      if (playerEmail && !playerEmail.includes('@')) throw new Error('Enter a valid player email')
      if (guardian && !guardian.includes('@')) throw new Error('Enter a valid parent or guardian email')

      if (!playerId) {
        const { data: player, error: playerError } = await supabase
          .from('players')
          .insert([{
            first_name: firstName.trim(),
            last_name: lastName.trim(),
            email: playerEmail || null,
            created_by: authStore.user.id
          }])
          .select('id')
          .single()
        if (playerError) throw playerError
        playerId = player.id
      }

      const { error: rosterError } = await supabase
        .from('team_roster')
        .insert([{
          team_id: teamId,
          player_id: playerId,
          jersey_number: jerseyNumber?.trim() || null
        }])

      if (rosterError) throw rosterError

      const contacts = []
      if (guardian) contacts.push(guardian)
      if (playerEmail && playerEmail !== guardian) contacts.push(playerEmail)

      const links = []
      for (const contact of contacts) {
        const linked = await linkPlayerEmail({ teamId, playerId, email: contact, quiet: true })
        if (linked.error) throw linked.error
        links.push(linked.data)
      }

      if (photoFile && playerId) {
        const photoResult = await useProfileStore().savePlayerAvatar(playerId, photoFile)
        if (photoResult.error) throw photoResult.error
      }

      await supabase.rpc('sync_team_group_members', { team_uuid: teamId })
      const waiting = links.filter(link => link?.status === 'invited').map(link => link.email)
      notificationStore.success(
        'Player Added',
        waiting.length
          ? `${waiting.join(' and ')} can sign in with that email to see this team.`
          : 'The player is on this team roster.'
      )
      return { error: null, playerId, links }
    } catch (error) {
      console.error('Error adding player:', error)
      notificationStore.error('Could Not Add Player', error.message)
      return { error }
    }
  }

  const loadManagerTeamRoster = async (teamId) => {
    if (!teamId || !authStore.user?.id) {
      teamRoster.value = []
      return { data: [], error: null }
    }
    const isCurrent = startSessionCheck()

    if (teamRoster.value.some(row => row.team_id !== teamId)) {
      teamRoster.value = []
    }
    const showLoading = teamRoster.value.length === 0
    if (showLoading) loading.value = true
    try {
      const { data, error } = await supabase.rpc('get_manager_team_roster', { team_uuid: teamId })
      if (error) throw error

      const rows = (data || []).map(row => ({
        id: row.roster_id,
        team_id: teamId,
        player_id: row.player_id,
        jersey_number: row.jersey_number,
        player: {
          id: row.player_id,
          first_name: row.first_name,
          last_name: row.last_name,
          email: row.email,
          avatar_url: row.avatar_url
        },
        linkedUsers: Array.isArray(row.linked_users) ? row.linked_users : [],
        pendingInvites: Array.isArray(row.pending_invites) ? row.pending_invites : []
      }))

      if (!isCurrent()) return { data: [], error: null }
      teamRoster.value = rows
      return { data: rows, error: null }
    } catch (error) {
      if (!isCurrent()) return { data: [], error: null }
      console.error('Error loading manager roster:', error)
      notificationStore.error('Roster Failed', error.message)
      return { data: null, error }
    } finally {
      if (showLoading && isCurrent()) loading.value = false
    }
  }

  const updateRosterPlayer = async ({ teamId, playerId, firstName, lastName, email, jerseyNumber, photoFile }) => {
    try {
      const { error } = await supabase.rpc('manager_update_roster_player', {
        team_uuid: teamId,
        player_uuid: playerId,
        first_name_text: firstName,
        last_name_text: lastName,
        email_text: email || '',
        jersey_text: jerseyNumber || ''
      })
      if (error) throw error
      if (photoFile && playerId) {
        const photoResult = await useProfileStore().savePlayerAvatar(playerId, photoFile)
        if (photoResult.error) throw photoResult.error
      }
      notificationStore.success('Player Updated', 'Roster details were saved.')
      return { error: null }
    } catch (error) {
      notificationStore.error('Could Not Update Player', error.message)
      return { error }
    }
  }

  const linkPlayerEmail = async ({ teamId, playerId, email, quiet = false }) => {
    try {
      const { data, error } = await supabase.rpc('manager_link_player_email', {
        team_uuid: teamId,
        player_uuid: playerId,
        email_text: email
      })
      if (error) throw error
      if (!quiet) {
        if (data?.status === 'linked') {
          notificationStore.success('User Linked', `${data.email} is now linked to this player.`)
        } else {
          notificationStore.success('Invite Created', `${data.email} can sign in with that email to see this team.`)
        }
      }
      return { data, error: null }
    } catch (error) {
      if (!quiet) notificationStore.error('Could Not Link User', error.message)
      return { data: null, error }
    }
  }

  const unlinkPlayerUser = async ({ teamId, playerId, userId }) => {
    try {
      const { error } = await supabase.rpc('manager_unlink_player_user', {
        team_uuid: teamId,
        player_uuid: playerId,
        linked_user_uuid: userId
      })
      if (error) throw error
      notificationStore.success('User Removed', 'That account is no longer linked to this player.')
      return { error: null }
    } catch (error) {
      notificationStore.error('Could Not Remove User', error.message)
      return { error }
    }
  }

  const removePlayerInvite = async ({ teamId, playerId, inviteId }) => {
    try {
      const { error } = await supabase.rpc('manager_remove_player_invite', {
        team_uuid: teamId,
        player_uuid: playerId,
        invite_uuid: inviteId
      })
      if (error) throw error
      notificationStore.success('Invite Removed', 'That invited email was removed.')
      return { error: null }
    } catch (error) {
      notificationStore.error('Could Not Remove Invite', error.message)
      return { error }
    }
  }

  const removePlayerFromTeam = async (teamId, rosterId) => {
    try {
      const { error } = await supabase
        .from('team_roster')
        .delete()
        .eq('id', rosterId)
        .eq('team_id', teamId)
      if (error) throw error
      await supabase.rpc('sync_team_group_members', { team_uuid: teamId })
      notificationStore.success('Player Removed', 'The player is no longer on this roster.')
      return { error: null }
    } catch (error) {
      notificationStore.error('Could Not Remove Player', error.message)
      return { error }
    }
  }

  const loadInvitesForPlayers = async (playerIds) => {
    if (!playerIds?.length || !authStore.user?.id) {
      invites.value = []
      return { data: [], error: null }
    }
    const isCurrent = startSessionCheck()

    try {
      const { data: invitePlayers, error } = await supabase
        .from('player_invite_players')
        .select('invite_id, player_id, invite:player_invites(id, token, email, relationship, status, created_at, invited_by)')
        .in('player_id', playerIds)

      if (error) throw error

      const byId = {}
      for (const row of invitePlayers || []) {
        if (!row.invite) continue
        if (!byId[row.invite.id]) {
          byId[row.invite.id] = { ...row.invite, playerIds: [] }
        }
        byId[row.invite.id].playerIds.push(row.player_id)
      }
      if (!isCurrent()) return { data: [], error: null }
      invites.value = Object.values(byId).sort((a, b) => new Date(b.created_at) - new Date(a.created_at))
      return { data: invites.value, error: null }
    } catch (error) {
      console.error('Error loading invites:', error)
      return { data: [], error }
    }
  }

  const createInvite = async ({ email, relationship, playerIds, teamIds }) => {
    try {
      const normalizedEmail = email.trim().toLowerCase()
      if (!normalizedEmail) throw new Error('Email is required')
      if (!playerIds?.length) throw new Error('Choose at least one player')

      const { data: invite, error } = await supabase
        .from('player_invites')
        .insert([{
          email: normalizedEmail,
          invited_by: authStore.user.id,
          relationship: relationship || 'guardian'
        }])
        .select('id, token, email, relationship, status')
        .single()
      if (error) throw error

      const { error: playerError } = await supabase
        .from('player_invite_players')
        .insert(playerIds.map(playerId => ({ invite_id: invite.id, player_id: playerId })))
      if (playerError) throw playerError

      if (teamIds?.length) {
        const { error: teamError } = await supabase
          .from('player_invite_teams')
          .insert(teamIds.map(teamId => ({ invite_id: invite.id, team_id: teamId })))
        if (teamError) throw teamError
      }

      notificationStore.success('Invite Created', 'Send the invite link. They can join from that page.')
      return { data: invite, error: null }
    } catch (error) {
      notificationStore.error('Invite Failed', error.message)
      return { data: null, error }
    }
  }

  const cancelInvite = async (inviteId) => {
    const { error } = await supabase
      .from('player_invites')
      .update({ status: 'cancelled' })
      .eq('id', inviteId)
    if (error) {
      notificationStore.error('Cancel Failed', error.message)
      return { error }
    }
    return { error: null }
  }

  const previewInvite = async (token) => {
    const { data, error } = await supabase.rpc('get_player_invite_preview', { invite_token: token })
    if (error) return { data: null, error }
    return { data: Array.isArray(data) ? data[0] : data, error: null }
  }

  const acceptInvite = async (token) => {
    const { data, error } = await supabase.rpc('accept_player_invite', { invite_token: token })
    if (error) {
      notificationStore.error('Could Not Accept Invite', error.message)
      return { error }
    }
    await loadRosterContext()
    notificationStore.success('Invite Accepted', 'You are now linked to this player.')
    return { data, error: null }
  }

  const clearRoster = () => {
    rosterTeams.value = []
    myPlayers.value = []
    teamRoster.value = []
    invites.value = []
    loading.value = false
  }

  return {
    rosterTeams,
    myPlayers,
    teamRoster,
    invites,
    loading,
    rosterTeamIds,
    playerName,
    inviteLink,
    claimPendingInvites,
    loadRosterContext,
    loadPlayerDetails,
    loadTeamRoster,
    loadManagedPlayers,
    addPlayerToTeam,
    loadManagerTeamRoster,
    updateRosterPlayer,
    linkPlayerEmail,
    unlinkPlayerUser,
    removePlayerInvite,
    removePlayerFromTeam,
    loadInvitesForPlayers,
    createInvite,
    cancelInvite,
    previewInvite,
    acceptInvite,
    clearRoster
  }
})
