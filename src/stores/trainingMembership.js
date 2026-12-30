import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useTrainingStore } from './trainings.js'
import { useViewingAsTeamStore } from './viewingAsTeam.js'
import { claimInvites, useMembership, withStaffProfiles } from './membership.js'

export const TRAINING_STAFF_ROLES = new Set(['head_trainer', 'trainer'])

export const useTrainingMembershipStore = defineStore('trainingMembership', () => {
  const staff = ref([])
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const trainingStore = useTrainingStore()
  const viewingAsTeamStore = useViewingAsTeamStore()
  const { roles, hides, loading, loaded, isHidden, loadRoles, loadHides, setHidden, runLoad, clearMembership } = useMembership('training')

  const roleFor = (trainingId) => roles.value.find(row => row.id === trainingId)?.role || null

  const currentRole = computed(() => {
    if (viewingAsTeamStore.currentKind !== 'training') return null
    return roleFor(viewingAsTeamStore.selectedTrainingId)
  })

  const isStaff = computed(() => TRAINING_STAFF_ROLES.has(currentRole.value))
  const isHeadTrainer = computed(() => currentRole.value === 'head_trainer')
  const isPlayerSide = computed(() => currentRole.value === 'player' || currentRole.value === 'guardian')

  const load = () => runLoad(async (isCurrent) => {
    await claimInvites()
    if (!isCurrent()) return
    await Promise.all([
      loadRoles(),
      loadHides(),
      trainingStore.loadMyTrainings()
    ])
  })

  const loadStaff = async (trainingId) => {
    if (!trainingId || !authStore.user?.id) {
      staff.value = []
      return []
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('training_staff')
      .select('id, training_id, user_id, role, created_at')
      .eq('training_id', trainingId)
      .order('created_at', { ascending: true })
    if (!isCurrent()) return []
    if (error) {
      console.error('Error loading training staff:', error)
      staff.value = []
      return []
    }
    const rows = await withStaffProfiles(data)
    if (!isCurrent()) return []
    staff.value = rows
    return rows
  }

  const inviteStaff = async (trainingId, email, role) => {
    const { data, error } = await supabase
      .from('staff_invites')
      .insert([{
        training_id: trainingId,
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

  const removeStaff = async (row) => {
    const { error } = await supabase.from('training_staff').delete().eq('id', row.id)
    if (error) {
      notificationStore.error('Could Not Remove Staff', error.message)
      return { error }
    }
    await loadStaff(row.training_id)
    await loadRoles()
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
    isHeadTrainer,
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
    clear
  }
})
