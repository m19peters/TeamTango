import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useTournamentStore } from './tournaments.js'
import { useViewingAsTeamStore } from './viewingAsTeam.js'
import { STAFF_ROLES, claimInvites, createStaffInvite, useMembership, withStaffProfiles } from './membership.js'

export const useTournamentMembershipStore = defineStore('tournamentMembership', () => {
  const staff = ref([])

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const tournamentStore = useTournamentStore()
  const viewingAsTeamStore = useViewingAsTeamStore()
  const { roles, hides, loading, loaded, isHidden, loadRoles, loadHides, setHidden, runLoad, clearMembership } = useMembership('tournament')

  const roleFor = (tournamentId) => roles.value.find(row => row.id === tournamentId)?.role || null

  const currentRole = computed(() => {
    if (viewingAsTeamStore.currentKind !== 'tournament') return null
    return roleFor(viewingAsTeamStore.selectedTournamentId)
  })

  // A registered team's director is a team director. Tournament director stays on tournament_staff.
  const remapRegisteredTeamDirectors = async (isCurrent = () => true) => {
    const next = []
    for (const row of roles.value) {
      if (row.role !== 'director') {
        next.push(row)
        continue
      }
      const { data, error } = await supabase.rpc('is_tournament_director', { tournament_uuid: row.id })
      if (!isCurrent()) return
      if (error) {
        console.error('Error checking tournament director:', error)
        next.push(row)
        continue
      }
      next.push(data ? row : { ...row, role: 'manager' })
    }
    if (isCurrent()) roles.value = next
  }

  const loadTournamentRoles = async () => {
    await loadRoles()
    await remapRegisteredTeamDirectors()
  }

  // Includes staff of a registered team, whose role is manager or coach.
  const isStaff = computed(() => STAFF_ROLES.has(currentRole.value))
  const isTournamentStaff = computed(() => currentRole.value === 'director' || currentRole.value === 'staff')
  const isDirector = computed(() => currentRole.value === 'director')
  const isPlayerSide = computed(() => currentRole.value === 'player' || currentRole.value === 'guardian')

  const load = () => runLoad(async (isCurrent) => {
    await claimInvites()
    if (!isCurrent()) return
    await Promise.all([
      loadTournamentRoles(),
      loadHides(),
      tournamentStore.loadMyTournaments()
    ])
    if (isCurrent()) await remapRegisteredTeamDirectors(isCurrent)
  })

  const loadStaff = async (tournamentId) => {
    if (!tournamentId || !authStore.user?.id) {
      staff.value = []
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
      staff.value = []
      return []
    }
    const rows = await withStaffProfiles(data)
    if (!isCurrent()) return []
    staff.value = rows
    return rows
  }

  const inviteStaff = (tournamentId, email, role) => createStaffInvite({ column: 'tournament_id', id: tournamentId, email, role })

  const removeStaff = async (row) => {
    const { error } = await supabase.from('tournament_staff').delete().eq('id', row.id)
    if (error) {
      notificationStore.error('Could Not Remove Staff', error.message)
      return { error }
    }
    await loadStaff(row.tournament_id)
    await loadTournamentRoles()
    return { error: null }
  }

  const clear = () => {
    clearMembership()
    staff.value = []
  }

  return {
    roles,
    hides,
    staff,
    loading,
    loaded,
    currentRole,
    isStaff,
    isTournamentStaff,
    isDirector,
    isPlayerSide,
    roleFor,
    isHidden,
    load,
    loadRoles: loadTournamentRoles,
    loadHides,
    setHidden,
    loadStaff,
    inviteStaff,
    removeStaff,
    clear
  }
})
