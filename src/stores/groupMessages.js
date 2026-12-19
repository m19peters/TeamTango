import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const useGroupMessagesStore = defineStore('groupMessages', () => {
  const conversations = ref([])
  const messages = ref([])
  const people = ref([])
  const loading = ref(false)
  const sendingMessage = ref(false)
  const subscription = ref(null)

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const unreadCount = computed(() => {
    return conversations.value.reduce((total, conversation) => total + (conversation.unread_count || 0), 0)
  })

  const messagesFor = (conversationId) => {
    return messages.value
      .filter(message => message.conversation_id === conversationId)
      .sort((a, b) => new Date(a.sent_at) - new Date(b.sent_at))
  }

  const ensureTeamGroup = async (teamId) => {
    if (!teamId) return { data: null, error: null }
    const { data, error } = await supabase.rpc('sync_team_group_members', { team_uuid: teamId })
    return { data, error }
  }

  const loadPeople = async (teamId) => {
    if (!teamId) {
      people.value = []
      return { data: [], error: null }
    }
    const { data, error } = await supabase.rpc('get_team_group_people', { team_uuid: teamId })
    people.value = data || []
    return { data: people.value, error }
  }

  const loadConversations = async (teamId = null) => {
    loading.value = true
    try {
      if (teamId) {
        await ensureTeamGroup(teamId)
      }

      let query = supabase
        .from('group_conversation_list')
        .select('*')
        .order('last_activity_at', { ascending: false })

      if (teamId) query = query.eq('team_id', teamId)

      const { data, error } = await query
      if (error) throw error
      conversations.value = (data || []).map(conversation => ({
        ...conversation,
        kind: 'group'
      }))
      return { data: conversations.value, error: null }
    } catch (error) {
      console.error('Error loading group conversations:', error)
      return { data: [], error }
    } finally {
      loading.value = false
    }
  }

  const loadMessages = async (conversationId) => {
    const { data, error } = await supabase
      .from('group_messages')
      .select('*')
      .eq('conversation_id', conversationId)
      .order('sent_at', { ascending: true })

    if (error) {
      notificationStore.error('Messages Failed', error.message)
      return { data: [], error }
    }

    messages.value = messages.value.filter(message => message.conversation_id !== conversationId)
    messages.value.push(...(data || []))
    return { data, error: null }
  }

  const sendMessage = async (conversationId, text) => {
    sendingMessage.value = true
    try {
      const { data, error } = await supabase
        .from('group_messages')
        .insert([{
          conversation_id: conversationId,
          sender_user_id: authStore.user.id,
          message: text
        }])
        .select('*')
        .single()
      if (error) throw error
      messages.value.push(data)
      await markRead(conversationId)
      await loadConversations()
      return { data, error: null }
    } catch (error) {
      notificationStore.error('Send Failed', error.message)
      return { data: null, error }
    } finally {
      sendingMessage.value = false
    }
  }

  const markRead = async (conversationId) => {
    await supabase
      .from('group_conversation_members')
      .update({ last_read_at: new Date().toISOString() })
      .eq('conversation_id', conversationId)
      .eq('user_id', authStore.user.id)

    conversations.value = conversations.value.map(conversation => (
      conversation.id === conversationId ? { ...conversation, unread_count: 0 } : conversation
    ))
  }

  const createGroup = async ({ teamId, title, memberIds }) => {
    const { data, error } = await supabase.rpc('create_group_conversation', {
      team_uuid: teamId,
      conversation_title: title,
      member_ids: memberIds
    })
    if (error) {
      notificationStore.error('Could Not Create Group', error.message)
      return { data: null, error }
    }
    await loadConversations(teamId)
    notificationStore.success('Group Created', 'The group conversation is ready.')
    return { data, error: null }
  }

  const setupRealtimeSubscription = () => {
    cleanupSubscription()
    subscription.value = supabase
      .channel('group-messages')
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'group_messages' }, async (payload) => {
        const incoming = payload.new
        if (!incoming) return
        const known = conversations.value.some(conversation => conversation.id === incoming.conversation_id)
        if (!known) {
          await loadConversations()
          return
        }
        if (!messages.value.some(message => message.id === incoming.id)) {
          messages.value.push(incoming)
        }
        await loadConversations()
      })
      .subscribe()
  }

  const cleanupSubscription = () => {
    if (subscription.value) {
      supabase.removeChannel(subscription.value)
      subscription.value = null
    }
  }

  const clear = () => {
    conversations.value = []
    messages.value = []
    people.value = []
    cleanupSubscription()
  }

  return {
    conversations,
    messages,
    people,
    loading,
    sendingMessage,
    unreadCount,
    messagesFor,
    ensureTeamGroup,
    loadPeople,
    loadConversations,
    loadMessages,
    sendMessage,
    markRead,
    createGroup,
    setupRealtimeSubscription,
    cleanupSubscription,
    clear
  }
})
