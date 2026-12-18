import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useTeamStore } from './teams.js'
import { useTournamentStore } from './tournaments.js'
import { useNotificationStore } from './notifications.js'

export const useTournamentMessagesStore = defineStore('tournamentMessages', () => {
  const conversations = ref([])
  const messages = ref([])
  const blocks = ref([])
  const loading = ref(false)
  const sendingMessage = ref(false)

  const authStore = useAuthStore()
  const teamStore = useTeamStore()
  const tournamentStore = useTournamentStore()
  const notificationStore = useNotificationStore()

  const userTeamIds = computed(() => teamStore.userTeams.map(team => team.id))
  const userTournamentIds = computed(() => tournamentStore.tournaments.map(tournament => tournament.id))

  const unreadCount = computed(() => {
    return conversations.value.reduce((total, conversation) => {
      if (userTournamentIds.value.includes(conversation.tournament_id)) {
        return total + (conversation.tournament_unread_count || 0)
      }
      if (userTeamIds.value.includes(conversation.team_id)) {
        return total + (conversation.team_unread_count || 0)
      }
      return total
    }, 0)
  })

  const isBlocked = (tournamentId, teamId) => {
    return blocks.value.some(block => block.tournament_id === tournamentId && block.team_id === teamId)
  }

  const loadBlocks = async () => {
    const tournamentIds = userTournamentIds.value
    const teamIds = userTeamIds.value
    if (!tournamentIds.length && !teamIds.length) {
      blocks.value = []
      return { data: [], error: null }
    }

    try {
      const filters = []
      if (tournamentIds.length) filters.push(`tournament_id.in.(${tournamentIds.join(',')})`)
      if (teamIds.length) filters.push(`team_id.in.(${teamIds.join(',')})`)

      const { data, error } = await supabase
        .from('tournament_blocks')
        .select('*')
        .or(filters.join(','))

      if (error) throw error
      blocks.value = data || []
      return { data: blocks.value, error: null }
    } catch (error) {
      console.error('Error loading tournament blocks:', error)
      return { data: [], error }
    }
  }

  const loadConversations = async () => {
    try {
      loading.value = true
      await loadBlocks()

      const filters = []
      if (userTournamentIds.value.length) {
        filters.push(`tournament_id.in.(${userTournamentIds.value.join(',')})`)
      }
      if (userTeamIds.value.length) {
        filters.push(`team_id.in.(${userTeamIds.value.join(',')})`)
      }

      if (!filters.length) {
        conversations.value = []
        return { data: [], error: null }
      }

      const { data, error } = await supabase
        .from('tournament_conversation_list')
        .select('*')
        .or(filters.join(','))

      if (error) throw error

      conversations.value = (data || [])
        .filter(conversation => !isBlocked(conversation.tournament_id, conversation.team_id))
        .map(conversation => ({
          ...conversation,
          kind: 'tournament',
          match_request_id: conversation.id
        }))
        .sort((a, b) => new Date(b.last_activity_at) - new Date(a.last_activity_at))

      return { data: conversations.value, error: null }
    } catch (error) {
      console.error('Error loading tournament conversations:', error)
      notificationStore.error('Failed to Load Conversations', error.message)
      return { data: null, error }
    } finally {
      loading.value = false
    }
  }

  const loadMessages = async (conversationId) => {
    try {
      const { data, error } = await supabase
        .from('tournament_messages')
        .select('*')
        .eq('conversation_id', conversationId)
        .order('sent_at', { ascending: true })

      if (error) throw error
      messages.value = messages.value.filter(message => message.conversation_id !== conversationId)
      messages.value.push(...(data || []))
      return { data, error: null }
    } catch (error) {
      console.error('Error loading tournament messages:', error)
      return { data: null, error }
    }
  }

  const messagesFor = (conversationId) => {
    return messages.value
      .filter(message => message.conversation_id === conversationId)
      .sort((a, b) => new Date(a.sent_at) - new Date(b.sent_at))
  }

  const startConversation = async (tournamentId, teamId, messageText) => {
    try {
      await loadBlocks()
      if (isBlocked(tournamentId, teamId)) {
        throw new Error('This conversation is blocked after a report.')
      }

      const { data: existing, error: existingError } = await supabase
        .from('tournament_conversations')
        .select('id')
        .eq('tournament_id', tournamentId)
        .eq('team_id', teamId)
        .maybeSingle()

      if (existingError) throw existingError

      if (existing) {
        const sent = await sendMessage(existing.id, 'tournament', messageText)
        if (sent.error) throw sent.error
        return { data: existing, error: null, isExisting: true }
      }

      const { data, error } = await supabase
        .from('tournament_conversations')
        .insert([{
          tournament_id: tournamentId,
          team_id: teamId,
          started_by: 'tournament',
          message: messageText.trim()
        }])
        .select('id')
        .single()

      if (error) throw error
      await loadConversations()
      return { data, error: null, isExisting: false }
    } catch (error) {
      console.error('Error starting tournament conversation:', error)
      notificationStore.error('Failed to Send Message', error.message)
      return { data: null, error }
    }
  }

  const startConversationFromTeam = async (tournamentId, teamId, messageText) => {
    try {
      await loadBlocks()
      if (isBlocked(tournamentId, teamId)) {
        throw new Error('This conversation is blocked after a report.')
      }

      const { data: existing, error: existingError } = await supabase
        .from('tournament_conversations')
        .select('id')
        .eq('tournament_id', tournamentId)
        .eq('team_id', teamId)
        .maybeSingle()

      if (existingError) throw existingError

      if (existing) {
        const sent = await sendMessage(existing.id, 'team', messageText)
        if (sent.error) throw sent.error
        return { data: existing, error: null, isExisting: true }
      }

      const { data, error } = await supabase
        .from('tournament_conversations')
        .insert([{
          tournament_id: tournamentId,
          team_id: teamId,
          started_by: 'team',
          message: messageText.trim()
        }])
        .select('id')
        .single()

      if (error) throw error
      await loadConversations()
      return { data, error: null, isExisting: false }
    } catch (error) {
      console.error('Error starting tournament conversation from team:', error)
      notificationStore.error('Failed to Send Message', error.message)
      return { data: null, error }
    }
  }

  const sendMessage = async (conversationId, senderSide, messageText) => {
    try {
      sendingMessage.value = true
      const conversation = conversations.value.find(item => item.id === conversationId)
      if (conversation && isBlocked(conversation.tournament_id, conversation.team_id)) {
        throw new Error('This conversation is blocked after a report.')
      }

      const { data, error } = await supabase
        .from('tournament_messages')
        .insert([{
          conversation_id: conversationId,
          sender_side: senderSide,
          message: messageText.trim()
        }])
        .select('*')
        .single()

      if (error) throw error
      messages.value.push(data)
      await supabase
        .from('tournament_conversations')
        .update({ updated_at: new Date().toISOString() })
        .eq('id', conversationId)
      await loadConversations()
      return { data, error: null }
    } catch (error) {
      console.error('Error sending tournament message:', error)
      notificationStore.error('Failed to Send Message', error.message)
      return { data: null, error }
    } finally {
      sendingMessage.value = false
    }
  }

  const markRead = async (conversation, viewerSide) => {
    const senderSide = viewerSide === 'tournament' ? 'team' : 'tournament'
    try {
      const { error } = await supabase
        .from('tournament_messages')
        .update({ is_read: true, read_at: new Date().toISOString() })
        .eq('conversation_id', conversation.id)
        .eq('sender_side', senderSide)
        .eq('is_read', false)

      if (error) throw error
      messages.value = messages.value.map(message => {
        if (message.conversation_id === conversation.id && message.sender_side === senderSide && !message.is_read) {
          return { ...message, is_read: true, read_at: new Date().toISOString() }
        }
        return message
      })
      await loadConversations()
      return { error: null }
    } catch (error) {
      console.error('Error marking tournament messages read:', error)
      return { error }
    }
  }

  const reportConversation = async (conversation, reporterSide, reason, details = '') => {
    try {
      const { error: reportError } = await supabase
        .from('tournament_reports')
        .insert([{
          conversation_id: conversation.id,
          reporter_side: reporterSide,
          reason,
          details: details.trim() || null
        }])

      if (reportError && reportError.code !== '23505') throw reportError

      const { error: blockError } = await supabase
        .from('tournament_blocks')
        .insert([{
          tournament_id: conversation.tournament_id,
          team_id: conversation.team_id,
          blocked_by_side: reporterSide
        }])

      if (blockError && blockError.code !== '23505') throw blockError

      await loadConversations()
      notificationStore.success('Report Sent', 'The report was saved and this conversation is blocked.')
      return { error: null }
    } catch (error) {
      console.error('Error reporting tournament conversation:', error)
      notificationStore.error('Report Failed', error.message)
      return { error }
    }
  }

  const clear = () => {
    conversations.value = []
    messages.value = []
    blocks.value = []
  }

  return {
    conversations,
    messages,
    blocks,
    loading,
    sendingMessage,
    unreadCount,
    isBlocked,
    loadBlocks,
    loadConversations,
    loadMessages,
    messagesFor,
    startConversation,
    startConversationFromTeam,
    sendMessage,
    markRead,
    reportConversation,
    clear
  }
})
