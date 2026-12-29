import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const useInboxNotificationStore = defineStore('inboxNotifications', () => {
  const items = ref([])
  const followerNames = ref({})
  const loading = ref(false)
  let channel = null
  let loadPromise = null

  const authStore = useAuthStore()
  const toastStore = useNotificationStore()

  const unreadCount = computed(() => items.value.filter(item => !item.read_at).length)

  const loadNotifications = async () => {
    if (!authStore.user?.id) {
      items.value = []
      return
    }
    const isCurrent = startSessionCheck()
    loading.value = true
    const request = (async () => {
      const { data, error } = await supabase
        .from('notifications')
        .select('*')
        .eq('user_id', authStore.user.id)
        .order('created_at', { ascending: false })
        .limit(100)
      if (!isCurrent()) return
      if (error) {
        console.error('Error loading notifications:', error)
        items.value = []
        return
      }
      items.value = data || []
      await loadFollowerNames(items.value)
    })()
    loadPromise = request
    try {
      await request
    } finally {
      if (loadPromise === request) loading.value = false
    }
  }

  const loadFollowerNames = async (rows) => {
    const ids = [...new Set(rows.filter(row => row.kind === 'follow' && row.payload?.follower_id).map(row => row.payload.follower_id))]
    const isCurrent = startSessionCheck()
    const next = { ...followerNames.value }
    await Promise.all(ids.map(async (id) => {
      const { data, error } = await supabase.rpc('get_follower_summary', { p_user_id: id })
      if (!error && data?.display_name) next[id] = data.display_name
    }))
    if (isCurrent()) followerNames.value = next
  }

  const markRead = async (id) => {
    if (!authStore.user?.id) return
    const isCurrent = startSessionCheck()
    const readAt = new Date().toISOString()
    const { error } = await supabase
      .from('notifications')
      .update({ read_at: readAt })
      .eq('id', id)
      .eq('user_id', authStore.user.id)
    if (!isCurrent()) return
    if (error) {
      console.error('Error marking notification read:', error)
      return
    }
    items.value = items.value.map(item => item.id === id ? { ...item, read_at: readAt } : item)
  }

  const markAllRead = async () => {
    if (!authStore.user?.id) return
    const isCurrent = startSessionCheck()
    if (loadPromise) await loadPromise
    if (!items.value.length) await loadNotifications()
    if (!isCurrent()) return
    const readAt = new Date().toISOString()
    items.value = items.value.map(item => item.read_at ? item : { ...item, read_at: readAt })
    const { error } = await supabase
      .from('notifications')
      .update({ read_at: readAt })
      .eq('user_id', authStore.user.id)
      .is('read_at', null)
    if (!isCurrent()) return
    if (error) {
      console.error('Error marking notifications read:', error)
      await loadNotifications()
    }
  }

  const subscribe = () => {
    if (!authStore.user?.id || channel) return
    const isCurrent = startSessionCheck()
    channel = supabase
      .channel(`notifications:${authStore.user.id}`)
      .on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'notifications',
        filter: `user_id=eq.${authStore.user.id}`
      }, (payload) => {
        const row = payload.new
        if (!isCurrent() || !row?.id || items.value.some(item => item.id === row.id)) return
        items.value = [row, ...items.value]
        loadFollowerNames([row]).then(() => {
          if (!isCurrent()) return
          const name = row.kind === 'follow' ? followerNames.value[row.payload?.follower_id] : ''
          const followed = String(row.title || '').split(' followed ').slice(1).join(' followed ')
          toastStore.info(name && followed ? `${name} followed ${followed}` : row.title, row.body || '')
        })
      })
      .subscribe()
  }

  const unsubscribe = () => {
    if (channel) {
      supabase.removeChannel(channel)
      channel = null
    }
  }

  const clear = () => {
    unsubscribe()
    loadPromise = null
    loading.value = false
    items.value = []
    followerNames.value = {}
  }

  return {
    items,
    followerNames,
    loading,
    unreadCount,
    loadNotifications,
    markRead,
    markAllRead,
    subscribe,
    unsubscribe,
    clear
  }
})
