import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useTeamMembershipStore } from './teamMembership.js'
import { useTournamentMembershipStore } from './tournamentMembership.js'
import { useTrainingMembershipStore } from './trainingMembership.js'

export const useFollowStore = defineStore('follows', () => {
  const follows = ref([])
  const followerCounts = ref({})
  const loading = ref(false)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const teamMembership = useTeamMembershipStore()
  const tournamentMembership = useTournamentMembershipStore()
  const trainingMembership = useTrainingMembershipStore()

  const followKey = (kind, id) => `${kind}:${id}`

  const followedKeys = computed(() => new Set(follows.value.map(row => followKey(row.target_kind, row.target_id))))

  const isFollowing = (kind, id) => followedKeys.value.has(followKey(kind, id))

  const followerCount = (kind, id) => {
    const key = followKey(kind, id)
    return Object.prototype.hasOwnProperty.call(followerCounts.value, key) ? followerCounts.value[key] : null
  }

  const setFollowerCount = (kind, id, count) => {
    followerCounts.value = {
      ...followerCounts.value,
      [followKey(kind, id)]: Math.max(0, count)
    }
  }

  const loadFollowCounts = async (kind, ids) => {
    const uniqueIds = [...new Set((ids || []).filter(Boolean))]
    if (!uniqueIds.length) return
    const { data, error } = await supabase.rpc('follow_counts', {
      p_kind: kind,
      p_ids: uniqueIds
    })
    if (error) {
      console.error('Error loading follower counts:', error)
      return
    }
    const next = { ...followerCounts.value }
    for (const id of uniqueIds) next[followKey(kind, id)] = 0
    for (const row of data || []) {
      next[followKey(kind, row.target_id)] = Number(row.follower_count) || 0
    }
    followerCounts.value = next
  }

  const belongsTo = (kind, id) => {
    if (kind === 'trainer') return authStore.user?.id === id
    if (kind === 'tournament') return Boolean(tournamentMembership.roleFor(id))
    if (kind === 'training') return Boolean(trainingMembership.roleFor(id))
    return Boolean(teamMembership.roleFor(id))
  }

  const loadFollows = async () => {
    if (!authStore.user?.id) {
      follows.value = []
      return
    }
    const isCurrent = startSessionCheck()
    loading.value = true
    const { data, error } = await supabase
      .from('follows')
      .select('id, target_kind, target_id, created_at, is_assignment')
      .eq('user_id', authStore.user.id)
    if (!isCurrent()) return
    loading.value = false
    if (error) {
      console.error('Error loading follows:', error)
      follows.value = []
      return { error }
    }
    follows.value = data || []
  }

  const follow = async (kind, id) => {
    if (!authStore.user?.id) {
      notificationStore.info('Sign in to follow', 'Log in, then follow this team, tournament, training, or trainer.')
      return { error: new Error('Sign in required') }
    }
    if (belongsTo(kind, id)) {
      notificationStore.info(
        kind === 'trainer' ? 'This is you' : 'Already on this assignment',
        kind === 'trainer' ? 'You cannot follow yourself.' : 'You cannot follow a team, tournament, or training you belong to.'
      )
      return { error: new Error('Already a member') }
    }
    const { data, error } = await supabase
      .from('follows')
      .insert([{ user_id: authStore.user.id, target_kind: kind, target_id: id }])
      .select('id, target_kind, target_id, created_at, is_assignment')
      .single()
    if (error) {
      notificationStore.error('Could Not Follow', error.message)
      return { error }
    }
    follows.value = [data, ...follows.value]
    const current = followerCount(kind, id)
    if (current != null) setFollowerCount(kind, id, current + 1)
    else await loadFollowCounts(kind, [id])
    const followMessage = kind === 'trainer'
      ? 'This trainer is pinned on Training.'
      : kind === 'team'
        ? 'You will get updates from this team.'
        : kind === 'tournament'
          ? 'You will get updates from this tournament.'
          : kind === 'training'
            ? 'You will get updates from this training.'
            : 'You will get updates from this follow.'
    notificationStore.success('Following', followMessage)
    return { data, error: null }
  }

  const unfollow = async (kind, id) => {
    if (kind === 'training') {
      const { error } = await supabase.rpc('unfollow_training', { p_training_id: id })
      if (error) {
        notificationStore.error('Could Not Unfollow', error.message)
        return { error }
      }
      await loadFollows()
      const current = followerCount(kind, id)
      if (current != null) setFollowerCount(kind, id, current - 1)
      else await loadFollowCounts(kind, [id])
      return { error: null }
    }
    const { error } = await supabase
      .from('follows')
      .delete()
      .eq('user_id', authStore.user.id)
      .eq('target_kind', kind)
      .eq('target_id', id)
    if (error) {
      notificationStore.error('Could Not Unfollow', error.message)
      return { error }
    }
    follows.value = follows.value.filter(row => !(row.target_kind === kind && row.target_id === id))
    const current = followerCount(kind, id)
    if (current != null) setFollowerCount(kind, id, current - 1)
    else await loadFollowCounts(kind, [id])
    return { error: null }
  }

  const toggleFollow = async (kind, id) => {
    if (isFollowing(kind, id)) return unfollow(kind, id)
    return follow(kind, id)
  }

  const clear = () => {
    follows.value = []
    loading.value = false
  }

  return {
    follows,
    loading,
    isFollowing,
    followerCount,
    belongsTo,
    loadFollows,
    loadFollowCounts,
    follow,
    unfollow,
    toggleFollow,
    clear
  }
})
