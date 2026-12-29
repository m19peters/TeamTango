import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useTeamStore } from './teams.js'
import { useTournamentStore } from './tournaments.js'
import { useRosterStore } from './roster.js'
import { useViewingAsTeamStore } from './viewingAsTeam.js'

const STAFF_ROLES = new Set(['manager', 'coach', 'director', 'staff'])

export const useAssignmentStore = defineStore('assignments', () => {
  const roles = ref([])
  const staff = ref([])
  const tournamentStaff = ref([])
  const hides = ref([])
  const joinRequests = ref([])
  const loading = ref(false)

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const teamStore = useTeamStore()
  const tournamentStore = useTournamentStore()
  const rosterStore = useRosterStore()
  const viewingAsTeamStore = useViewingAsTeamStore()

  const roleForTeam = (teamId) => {
    const staffRole = roles.value.find(row => row.assignment_kind === 'team' && row.assignment_id === teamId && STAFF_ROLES.has(row.role))
    if (staffRole) return staffRole.role
    const rosterRole = roles.value.find(row => row.assignment_kind === 'team' && row.assignment_id === teamId)
    return rosterRole?.role || null
  }

  const roleForTournament = (tournamentId) => {
    return roles.value.find(row => row.assignment_kind === 'tournament' && row.assignment_id === tournamentId)?.role || null
  }

  const currentKind = computed(() => {
    if (viewingAsTeamStore.selectedTournamentId) return 'tournament'
    if (viewingAsTeamStore.selectedTeamId) return 'team'
    return null
  })

  const currentRole = computed(() => {
    if (currentKind.value === 'tournament') return roleForTournament(viewingAsTeamStore.selectedTournamentId)
    if (currentKind.value === 'team') return roleForTeam(viewingAsTeamStore.selectedTeamId)
    return null
  })

  const isStaff = computed(() => STAFF_ROLES.has(currentRole.value))
  const isTournamentStaff = computed(() => currentKind.value === 'tournament' && (currentRole.value === 'director' || currentRole.value === 'staff'))
  const isManager = computed(() => currentRole.value === 'manager')
  const isCoach = computed(() => currentRole.value === 'coach')
  const canCurateTeamMessages = computed(() => isManager.value || isCoach.value)
  const isPlayerSide = computed(() => currentRole.value === 'player' || currentRole.value === 'guardian')
  const assignmentOpen = computed(() => Boolean(currentKind.value))

  const hiddenKeys = computed(() => new Set(hides.value.map(row => `${row.assignment_kind}:${row.assignment_id}`)))

  const isHidden = (kind, id) => hiddenKeys.value.has(`${kind}:${id}`)

  const loadRoles = async () => {
    if (!authStore.user?.id) {
      roles.value = []
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_my_assignment_roles')
    if (!isCurrent()) return
    if (error) {
      console.error('Error loading assignment roles:', error)
      roles.value = []
      return
    }
    roles.value = data || []
  }

  const loadHides = async () => {
    if (!authStore.user?.id) {
      hides.value = []
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('assignment_hides')
      .select('assignment_kind, assignment_id')
      .eq('user_id', authStore.user.id)
    if (!isCurrent()) return
    if (error) {
      console.error('Error loading hidden assignments:', error)
      hides.value = []
      return
    }
    hides.value = data || []
  }

  const loadStaffForTeam = async (teamId) => {
    if (!teamId || !authStore.user?.id) {
      staff.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('team_staff')
      .select('id, team_id, user_id, role, created_at')
      .eq('team_id', teamId)
      .order('created_at', { ascending: true })
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading team staff:', error)
      staff.value = []
      return []
    }

    const rows = []
    for (const row of data || []) {
      const [{ data: displayName }, { data: avatarUrl }] = await Promise.all([
        supabase.rpc('user_display_name', { profile_id: row.user_id }),
        supabase.rpc('user_avatar_url', { profile_id: row.user_id })
      ])
      rows.push({
        ...row,
        display_name: displayName || 'Staff',
        avatar_url: avatarUrl || null
      })
    }
    if (!isCurrent()) return []
    staff.value = rows
    return rows
  }

  const loadStaffForTournament = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      tournamentStaff.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('tournament_staff')
      .select('id, tournament_id, user_id, role, created_at')
      .eq('tournament_id', tournamentId)
      .order('created_at', { ascending: true })
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading tournament staff:', error)
      tournamentStaff.value = []
      return []
    }
    const rows = []
    for (const row of data || []) {
      const [{ data: displayName }, { data: avatarUrl }] = await Promise.all([
        supabase.rpc('user_display_name', { profile_id: row.user_id }),
        supabase.rpc('user_avatar_url', { profile_id: row.user_id })
      ])
      rows.push({
        ...row,
        display_name: displayName || 'Staff',
        avatar_url: avatarUrl || null
      })
    }
    if (!isCurrent()) return []
    tournamentStaff.value = rows
    return rows
  }

  const loadJoinRequests = async (teamId) => {
    if (!teamId || !authStore.user?.id) {
      joinRequests.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('team_join_requests')
      .select('*')
      .eq('team_id', teamId)
      .eq('status', 'pending')
      .order('created_at', { ascending: true })
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading join requests:', error)
      joinRequests.value = []
      return []
    }
    joinRequests.value = data || []
    return joinRequests.value
  }

  const loadAll = async () => {
    if (!authStore.user?.id) return
    const isCurrent = startSessionCheck()
    loading.value = true
    try {
      await supabase.rpc('claim_pending_staff_invites')
      if (!isCurrent()) return
      await supabase.rpc('claim_pending_opponent_invites')
      if (!isCurrent()) return
      await Promise.all([
        loadRoles(),
        loadHides(),
        teamStore.loadUserTeams(),
        rosterStore.loadRosterContext(),
        tournamentStore.loadMyTournaments()
      ])
    } finally {
      if (isCurrent()) loading.value = false
    }
  }

  const setHidden = async (kind, id, hidden) => {
    if (!authStore.user?.id) return
    if (hidden) {
      const { error } = await supabase.from('assignment_hides').insert([{
        user_id: authStore.user.id,
        assignment_kind: kind,
        assignment_id: id
      }])
      if (error && error.code !== '23505') {
        notificationStore.error('Could Not Hide', error.message)
        return
      }
    } else {
      const { error } = await supabase
        .from('assignment_hides')
        .delete()
        .eq('user_id', authStore.user.id)
        .eq('assignment_kind', kind)
        .eq('assignment_id', id)
      if (error) {
        notificationStore.error('Could Not Show', error.message)
        return
      }
    }
    await loadHides()
  }

  const inviteStaff = async ({ teamId, tournamentId, email, role }) => {
    const { data, error } = await supabase
      .from('staff_invites')
      .insert([{
        team_id: teamId || null,
        tournament_id: tournamentId || null,
        email: email.trim().toLowerCase(),
        role,
        invited_by: authStore.user.id
      }])
      .select('token')
      .single()
    if (error) {
      notificationStore.error('Invite Failed', error.message)
      return { error }
    }
    notificationStore.success('Invite Created', 'Share the invite so they can join as staff.')
    return { data, error: null }
  }

  const removeTeamStaff = async (row) => {
    const { error } = await supabase.from('team_staff').delete().eq('id', row.id)
    if (error) {
      notificationStore.error('Could Not Remove Staff', error.message)
      return { error }
    }
    await loadStaffForTeam(row.team_id)
    await loadRoles()
    return { error: null }
  }

  const removeTournamentStaff = async (row) => {
    const { error } = await supabase.from('tournament_staff').delete().eq('id', row.id)
    if (error) {
      notificationStore.error('Could Not Remove Staff', error.message)
      return { error }
    }
    await loadStaffForTournament(row.tournament_id)
    await loadRoles()
    return { error: null }
  }

  const requestJoin = async ({ code, role, firstName, lastName }) => {
    const { data, error } = await supabase.rpc('request_team_join', {
      code_text: code,
      role_text: role,
      first_name_text: firstName || null,
      last_name_text: lastName || null
    })
    if (error) {
      notificationStore.error('Join Request Failed', error.message)
      return { error }
    }
    notificationStore.success('Request Sent', 'Team staff will review your request.')
    return { data, error: null }
  }

  const reviewJoin = async (requestId, approve) => {
    const { error } = await supabase.rpc('review_team_join_request', {
      request_uuid: requestId,
      approve
    })
    if (error) {
      notificationStore.error('Could Not Review Request', error.message)
      return { error }
    }
    notificationStore.success(approve ? 'Request Approved' : 'Request Declined', approve ? 'They are now on the roster.' : 'The join request was declined.')
    return { error: null }
  }

  const clear = () => {
    roles.value = []
    staff.value = []
    tournamentStaff.value = []
    hides.value = []
    joinRequests.value = []
    loading.value = false
  }

  return {
    roles,
    staff,
    tournamentStaff,
    hides,
    joinRequests,
    loading,
    currentKind,
    currentRole,
    isStaff,
    isTournamentStaff,
    isManager,
    isCoach,
    canCurateTeamMessages,
    isPlayerSide,
    assignmentOpen,
    roleForTeam,
    roleForTournament,
    isHidden,
    loadAll,
    loadRoles,
    loadHides,
    loadStaffForTeam,
    loadStaffForTournament,
    loadJoinRequests,
    setHidden,
    inviteStaff,
    removeTeamStaff,
    removeTournamentStaff,
    requestJoin,
    reviewJoin,
    clear
  }
})
