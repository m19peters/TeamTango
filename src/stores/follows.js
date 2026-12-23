import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'
import { useAssignmentStore } from './assignments.js'

export const useFollowStore = defineStore('follows', () => {
  const follows = ref([])
  const loading = ref(false)
  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()
  const assignmentStore = useAssignmentStore()

  const followKey = (kind, id) => `${kind}:${id}`

  const followedKeys = computed(() => new Set(follows.value.map(row => followKey(row.target_kind, row.target_id))))

  const isFollowing = (kind, id) => followedKeys.value.has(followKey(kind, id))

  const belongsTo = (kind, id) => {
    if (kind === 'tournament') return Boolean(assignmentStore.roleForTournament(id))
    return Boolean(assignmentStore.roleForTeam(id))
  }

  const loadFollows = async () => {
    if (!authStore.user?.id) {
      follows.value = []
      return
    }
    loading.value = true
    const { data, error } = await supabase
      .from('follows')
      .select('id, target_kind, target_id, created_at')
      .eq('user_id', authStore.user.id)
    loading.value = false
    if (error) {
      console.error('Error loading follows:', error)
      follows.value = []
      return
    }
    follows.value = data || []
  }

  const follow = async (kind, id) => {
    if (!authStore.user?.id) {
      notificationStore.info('Sign in to follow', 'Log in, then follow this team or tournament.')
      return { error: new Error('Sign in required') }
    }
    if (belongsTo(kind, id)) {
      notificationStore.info('Already on this assignment', 'You cannot follow a team or tournament you belong to.')
      return { error: new Error('Already a member') }
    }
    const { data, error } = await supabase
      .from('follows')
      .insert([{ user_id: authStore.user.id, target_kind: kind, target_id: id }])
      .select('id, target_kind, target_id, created_at')
      .single()
    if (error) {
      notificationStore.error('Could Not Follow', error.message)
      return { error }
    }
    follows.value = [data, ...follows.value]
    notificationStore.success('Following', 'You will get updates from this assignment.')
    return { data, error: null }
  }

  const unfollow = async (kind, id) => {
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
    return { error: null }
  }

  const toggleFollow = async (kind, id) => {
    if (isFollowing(kind, id)) return unfollow(kind, id)
    return follow(kind, id)
  }

  const clear = () => {
    follows.value = []
  }

  return {
    follows,
    loading,
    isFollowing,
    belongsTo,
    loadFollows,
    follow,
    unfollow,
    toggleFollow,
    clear
  }
})
