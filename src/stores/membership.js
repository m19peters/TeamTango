import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { sessionGeneration, startSessionCheck } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const STAFF_ROLES = new Set(['manager', 'coach', 'director', 'staff', 'head_trainer', 'trainer'])

// The database serves teams and tournaments from the same calls, so concurrent loads share one request.
const inFlight = new Map()

const shared = (name, run) => {
  const key = `${sessionGeneration()}:${name}`
  if (inFlight.has(key)) return inFlight.get(key)
  const request = Promise.resolve(run()).finally(() => inFlight.delete(key))
  inFlight.set(key, request)
  return request
}

// Claimed opponent invites can add tournament roles through registered teams.
export const claimInvites = () => shared('claim', async () => {
  const isCurrent = startSessionCheck()
  await supabase.rpc('claim_pending_staff_invites')
  if (!isCurrent()) return
  await supabase.rpc('claim_pending_opponent_invites')
})

export const withStaffProfiles = async (rows) => {
  const staff = []
  for (const row of rows || []) {
    const [{ data: displayName }, { data: avatarUrl }] = await Promise.all([
      supabase.rpc('user_display_name', { profile_id: row.user_id }),
      supabase.rpc('user_avatar_url', { profile_id: row.user_id })
    ])
    staff.push({
      ...row,
      display_name: displayName || 'Staff',
      avatar_url: avatarUrl || null
    })
  }
  return staff
}

export const createStaffInvite = async ({ column, id, email, role }) => {
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const { data, error } = await supabase
    .from('staff_invites')
    .insert([{
      [column]: id,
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

// Roles and hidden rows for one kind of membership.
export const useMembership = (kind) => {
  const roles = ref([])
  const hides = ref([])
  const loading = ref(false)
  const loaded = ref(false)

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const hiddenIds = computed(() => new Set(hides.value))
  const isHidden = (id) => hiddenIds.value.has(id)

  const loadRoles = async () => {
    if (!authStore.user?.id) {
      roles.value = []
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await shared('roles', () => supabase.rpc('get_my_assignment_roles'))
    if (!isCurrent()) return
    if (error) {
      console.error(`Error loading ${kind} roles:`, error)
      roles.value = []
      return
    }
    roles.value = (data || [])
      .filter(row => row.assignment_kind === kind)
      .map(row => ({ id: row.assignment_id, role: row.role }))
  }

  const loadHides = async () => {
    if (!authStore.user?.id) {
      hides.value = []
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase
      .from('assignment_hides')
      .select('assignment_id')
      .eq('user_id', authStore.user.id)
      .eq('assignment_kind', kind)
    if (!isCurrent()) return
    if (error) {
      console.error(`Error loading hidden ${kind}s:`, error)
      hides.value = []
      return
    }
    hides.value = (data || []).map(row => row.assignment_id)
  }

  const setHidden = async (id, hidden) => {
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

  const runLoad = async (work) => {
    if (!authStore.user?.id) return
    const isCurrent = startSessionCheck()
    loading.value = true
    try {
      await work(isCurrent)
      if (isCurrent()) loaded.value = true
    } finally {
      if (isCurrent()) loading.value = false
    }
  }

  const clearMembership = () => {
    roles.value = []
    hides.value = []
    loading.value = false
    loaded.value = false
  }

  return { roles, hides, loading, loaded, isHidden, loadRoles, loadHides, setHidden, runLoad, clearMembership }
}
