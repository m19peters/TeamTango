import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useTeamStore } from './teams.js'
import { useRosterStore } from './roster.js'
import { useViewingAsTeamStore } from './viewingAsTeam.js'
import { STAFF_ROLES, claimInvites, createStaffInvite, useMembership, withStaffProfiles } from './membership.js'

export const useTeamMembershipStore = defineStore('teamMembership', () => {
  const staff = ref([])
  const joinRequests = ref([])

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const teamStore = useTeamStore()
  const rosterStore = useRosterStore()
  const viewingAsTeamStore = useViewingAsTeamStore()
  const { roles, hides, loading, loaded, isHidden, loadRoles, loadHides, setHidden, runLoad, clearMembership } = useMembership('team')

  const roleFor = (teamId) => {
    const teamRoles = roles.value.filter(row => row.id === teamId)
    const staffRole = teamRoles.find(row => STAFF_ROLES.has(row.role))
    return (staffRole || teamRoles[0])?.role || null
  }

  const currentRole = computed(() => {
    if (viewingAsTeamStore.currentKind !== 'team') return null
    return roleFor(viewingAsTeamStore.selectedTeamId)
  })

  const isStaff = computed(() => STAFF_ROLES.has(currentRole.value))
  const isDirector = computed(() => currentRole.value === 'director')
  const isManager = computed(() => currentRole.value === 'director' || currentRole.value === 'manager')
  const isCoach = computed(() => currentRole.value === 'coach')
  const canCurateTeamMessages = computed(() => isManager.value || isCoach.value)
  const isPlayerSide = computed(() => currentRole.value === 'player' || currentRole.value === 'guardian')

  const load = () => runLoad(async (isCurrent) => {
    await claimInvites()
    if (!isCurrent()) return
    await Promise.all([
      loadRoles(),
      loadHides(),
      teamStore.loadUserTeams(),
      rosterStore.loadRosterContext()
    ])
  })

  const loadStaff = async (teamId) => {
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
    const rows = await withStaffProfiles(data)
    if (!isCurrent()) return []
    staff.value = rows
    return rows
  }

  const inviteStaff = (teamId, email, role) => createStaffInvite({ column: 'team_id', id: teamId, email, role })

  const removeStaff = async (row) => {
    const { error } = await supabase.from('team_staff').delete().eq('id', row.id)
    if (error) {
      notificationStore.error('Could Not Remove Staff', error.message)
      return { error }
    }
    await loadStaff(row.team_id)
    await loadRoles()
    return { error: null }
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
    clearMembership()
    staff.value = []
    joinRequests.value = []
  }

  return {
    roles,
    hides,
    staff,
    joinRequests,
    loading,
    loaded,
    currentRole,
    isStaff,
    isDirector,
    isManager,
    isCoach,
    canCurateTeamMessages,
    isPlayerSide,
    roleFor,
    isHidden,
    load,
    loadRoles,
    loadHides,
    setHidden,
    loadStaff,
    inviteStaff,
    removeStaff,
    loadJoinRequests,
    requestJoin,
    reviewJoin,
    clear
  }
})
