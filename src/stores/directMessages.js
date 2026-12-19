import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useNotificationStore } from './notifications.js'

export const useDirectMessagesStore = defineStore('directMessages', () => {
  const conversations = ref([])
  const messages = ref([])
  const recipients = ref([])
  const supervisedThreads = ref([])
  const loading = ref(false)
  const sendingMessage = ref(false)
  const subscription = ref(null)

  const notificationStore = useNotificationStore()

  const unreadCount = computed(() => {
    return conversations.value.reduce((total, conversation) => total + (conversation.unread_count || 0), 0)
  })

  const messagesFor = (conversationId) => {
    return messages.value
      .filter(message => message.conversation_id === conversationId)
      .sort((a, b) => new Date(a.sent_at) - new Date(b.sent_at))
  }

  const loadConversations = async () => {
    loading.value = true
    try {
      const { data, error } = await supabase.rpc('get_direct_conversation_list')
      if (error) throw error
      conversations.value = (data || []).map(conversation => ({
        ...conversation,
        kind: 'direct',
        last_activity_at: conversation.last_activity_at
      }))
      return { data: conversations.value, error: null }
    } catch (error) {
      console.error('Error loading direct conversations:', error)
      return { data: [], error }
    } finally {
      loading.value = false
    }
  }

  const loadSupervisedThreads = async () => {
    const { data, error } = await supabase.rpc('get_supervised_message_threads')
    if (error) {
      console.error('Error loading player messages:', error)
      supervisedThreads.value = []
      return { data: [], error }
    }
    supervisedThreads.value = (data || []).map(thread => ({
      ...thread,
      kind: thread.kind === 'group' ? 'supervised-group' : 'supervised-direct',
      source_kind: thread.kind
    }))
    return { data: supervisedThreads.value, error: null }
  }

  const loadRecipients = async (teamId = null) => {
    const { data, error } = await supabase.rpc('get_direct_message_recipients', {
      team_uuid: teamId
    })
    if (error) {
      notificationStore.error('Could Not Load People', error.message)
      recipients.value = []
      return { data: [], error }
    }
    recipients.value = data || []
    return { data: recipients.value, error: null }
  }

  const loadMessages = async (conversationId) => {
    const { data, error } = await supabase.rpc('get_direct_messages', { conversation_uuid: conversationId })
    if (error) {
      notificationStore.error('Messages Failed', error.message)
      return { data: [], error }
    }
    messages.value = messages.value.filter(message => message.conversation_id !== conversationId)
    messages.value.push(...(data || []))
    return { data, error: null }
  }

  const startConversation = async (otherUserId) => {
    const { data, error } = await supabase.rpc('start_direct_conversation', {
      other_user_uuid: otherUserId
    })
    if (error) {
      notificationStore.error('Could Not Start Message', error.message)
      return { data: null, error }
    }
    await loadConversations()
    const conversation = conversations.value.find(item => item.id === data)
    return { data: conversation || { id: data, kind: 'direct', other_user_id: otherUserId }, error: null }
  }

  const sendMessage = async (conversationId, text) => {
    sendingMessage.value = true
    try {
      const { data, error } = await supabase.rpc('send_direct_message', {
        conversation_uuid: conversationId,
        message_text: text
      })
      if (error) throw error
      const row = Array.isArray(data) ? data[0] : data
      if (row && !messages.value.some(message => message.id === row.id)) {
        messages.value.push({
          ...row,
          sender_display_name: 'You'
        })
      }
      await loadConversations()
      return { data: row, error: null }
    } catch (error) {
      notificationStore.error('Send Failed', error.message)
      return { data: null, error }
    } finally {
      sendingMessage.value = false
    }
  }

  const markRead = async (conversationId) => {
    await supabase.rpc('mark_direct_conversation_read', { conversation_uuid: conversationId })
    conversations.value = conversations.value.map(conversation => (
      conversation.id === conversationId ? { ...conversation, unread_count: 0 } : conversation
    ))
  }

  const setupRealtimeSubscription = () => {
    cleanupSubscription()
    subscription.value = supabase
      .channel('direct-messages')
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'direct_messages' }, async (payload) => {
        const incoming = payload.new
        if (!incoming) return
        const known = conversations.value.some(conversation => conversation.id === incoming.conversation_id)
        if (!known) {
          await loadConversations()
          await loadSupervisedThreads()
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
    recipients.value = []
    supervisedThreads.value = []
    cleanupSubscription()
  }

  return {
    conversations,
    messages,
    recipients,
    supervisedThreads,
    loading,
    sendingMessage,
    unreadCount,
    messagesFor,
    loadConversations,
    loadSupervisedThreads,
    loadRecipients,
    loadMessages,
    startConversation,
    sendMessage,
    markRead,
    setupRealtimeSubscription,
    cleanupSubscription,
    clear
  }
})
