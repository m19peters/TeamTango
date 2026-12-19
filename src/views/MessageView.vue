<script setup>
import { onMounted, onUnmounted, ref, computed, nextTick, watch } from 'vue'
import { useMessagesStore } from '../stores/messages.js'
import { useTeamStore } from '../stores/teams.js'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useTournamentMessagesStore } from '../stores/tournamentMessages.js'
import { useProfileStore } from '../stores/profile.js'
import { useGroupMessagesStore } from '../stores/groupMessages.js'
import { useRosterStore } from '../stores/roster.js'
import ViewingAsTeamSelector from '../components/ViewingAsTeamSelector.vue'
import AvailabilityPicker from '../components/AvailabilityPicker.vue'
import MessageDisplay from '../components/MessageDisplay.vue'
import { formatMessageWithDates, createMessagePreview, getTeamIdsFromConversation } from '../utils/messageUtils.js'
import { useNotificationStore } from '../stores/notifications.js'

// Props
const props = defineProps({
  isModal: {
    type: Boolean,
    default: false
  }
})

const messagesStore = useMessagesStore()
const teamStore = useTeamStore()
const authStore = useAuthStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const tournamentStore = useTournamentStore()
const tournamentMessagesStore = useTournamentMessagesStore()
const profileStore = useProfileStore()
const groupMessagesStore = useGroupMessagesStore()
const rosterStore = useRosterStore()
const notificationStore = useNotificationStore()

// Local state
const newMessage = ref('')
const showReportModal = ref(false)
const reportReason = ref('spam')
const reportDetails = ref('')
const reporting = ref(false)
const selectedDates = ref([])
const messagesContainer = ref(null)
const showMobileChat = ref(false)
const showGroupModal = ref(false)
const groupTitle = ref('')
const selectedMemberIds = ref([])

// Computed properties
const isGroupConversation = (conversation) => conversation?.kind === 'group'

const groupConversations = computed(() => {
  const teamId = viewingAsTeamStore.selectedTeamId
  return groupMessagesStore.conversations.filter(conv => !teamId || conv.team_id === teamId)
})

const conversations = computed(() => {
  if (profileStore.isPlayerSide) {
    return [...groupConversations.value].sort((a, b) => new Date(b.last_activity_at) - new Date(a.last_activity_at))
  }

  if (viewingAsTeamStore.discoveringAsTournament) {
    return tournamentMessagesStore.conversations.filter(conv =>
      conv.tournament_id === viewingAsTeamStore.selectedTournamentId
    )
  }

  if (!viewingAsTeamStore.selectedTeamId) return []

  const teamConversations = messagesStore.sortedConversations.filter(conv =>
    conv.requesting_team_id === viewingAsTeamStore.selectedTeamId ||
    conv.target_team_id === viewingAsTeamStore.selectedTeamId
  )
  const tournamentConversations = tournamentMessagesStore.conversations.filter(conv =>
    conv.team_id === viewingAsTeamStore.selectedTeamId
  )

  return [...teamConversations, ...tournamentConversations, ...groupConversations.value].sort((a, b) => {
    return new Date(b.last_activity_at) - new Date(a.last_activity_at)
  })
})

const currentConversation = computed(() => messagesStore.currentConversation)
const currentMessages = computed(() => {
  const conversation = messagesStore.currentConversation
  if (!conversation) return []
  if (conversation.kind === 'group') {
    return groupMessagesStore.messagesFor(conversation.id)
  }
  if (conversation.kind === 'tournament') {
    return tournamentMessagesStore.messagesFor(conversation.id)
  }
  return messagesStore.currentMessages
})
const unreadCount = computed(() => {
  return conversations.value.reduce((total, conv) => {
    if (conv.kind === 'group') {
      return total + (conv.unread_count || 0)
    }
    if (conv.kind === 'tournament') {
      if (viewingAsTeamStore.discoveringAsTournament) {
        return total + (conv.tournament_unread_count || 0)
      }
      return total + (conv.team_unread_count || 0)
    }
    if (conv.requesting_team_id === viewingAsTeamStore.selectedTeamId) {
      return total + (conv.requesting_team_unread_count || 0)
    } else if (conv.target_team_id === viewingAsTeamStore.selectedTeamId) {
      return total + (conv.target_team_unread_count || 0)
    }
    return total
  }, 0)
})

const isTournamentConversation = (conversation) => conversation?.kind === 'tournament'

const viewerSide = (conversation) => {
  if (!isTournamentConversation(conversation)) return null
  return viewingAsTeamStore.discoveringAsTournament ? 'tournament' : 'team'
}

const conversationStartedByViewer = (conversation) => {
  if (isGroupConversation(conversation)) return false
  if (isTournamentConversation(conversation)) {
    return conversation.started_by === viewerSide(conversation)
  }
  return conversation.requesting_team_id === getUserTeamId(conversation)
}

const messageSentByViewer = (message, conversation) => {
  if (isGroupConversation(conversation)) {
    return message.sender_user_id === authStore.user?.id
  }
  if (isTournamentConversation(conversation)) {
    return message.sender_side === viewerSide(conversation)
  }
  return message.sender_team_id === getUserTeamId(conversation)
}

const conversationKey = (conversation) => {
  if (isGroupConversation(conversation) || isTournamentConversation(conversation)) {
    return `${conversation.kind}-${conversation.id}`
  }
  return conversation.match_request_id
}

const isCurrentConversation = (conversation) => {
  if (!currentConversation.value) return false
  return conversationKey(conversation) === conversationKey(currentConversation.value)
}

// Helper functions
const formatTime = (timestamp) => {
  const date = new Date(timestamp)
  const now = new Date()
  const diffInHours = (now - date) / (1000 * 60 * 60)
  
  if (diffInHours < 24) {
    return date.toLocaleTimeString('en-US', { 
      hour: 'numeric', 
      minute: '2-digit',
      hour12: true 
    })
  } else if (diffInHours < 168) { // Less than a week
    return date.toLocaleDateString('en-US', { weekday: 'short' })
  } else {
    return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
  }
}

const formatMessageTime = (timestamp) => {
  return new Date(timestamp).toLocaleTimeString('en-US', { 
    hour: 'numeric', 
    minute: '2-digit',
    hour12: true 
  })
}

const getOtherTeam = (conversation) => {
  if (isGroupConversation(conversation)) {
    return {
      id: conversation.id,
      name: conversation.title,
      sport: conversation.team_name || 'Group',
      active: true
    }
  }
  if (isTournamentConversation(conversation)) {
    if (viewingAsTeamStore.discoveringAsTournament) {
      return {
        id: conversation.team_id,
        name: conversation.team_name,
        sport: conversation.team_sport,
        active: conversation.team_active
      }
    }
    return {
      id: conversation.tournament_id,
      name: conversation.tournament_name,
      sport: 'Tournament',
      active: true
    }
  }
  return messagesStore.getOtherTeamFromConversation(conversation)
}

const getUserTeamId = (conversation) => {
  // Always use the selected viewing team as the user's team perspective
  return viewingAsTeamStore.selectedTeamId
}

const getUnreadCount = (conversation) => {
  if (isGroupConversation(conversation)) {
    return conversation.unread_count || 0
  }
  if (isTournamentConversation(conversation)) {
    return viewingAsTeamStore.discoveringAsTournament
      ? conversation.tournament_unread_count || 0
      : conversation.team_unread_count || 0
  }
  const userTeamId = getUserTeamId(conversation)
  return userTeamId === conversation.requesting_team_id 
    ? conversation.requesting_team_unread_count || 0
    : conversation.target_team_unread_count || 0
}

const selectConversation = async (conversation) => {
  if (isGroupConversation(conversation)) {
    messagesStore.currentConversation = conversation
    await groupMessagesStore.loadMessages(conversation.id)
    await groupMessagesStore.markRead(conversation.id)
  } else if (isTournamentConversation(conversation)) {
    messagesStore.currentConversation = conversation
    await tournamentMessagesStore.loadMessages(conversation.id)
    await tournamentMessagesStore.markRead(conversation, viewerSide(conversation))
  } else {
    await messagesStore.setCurrentConversation(conversation)
  }
  showMobileChat.value = true
  await nextTick()
  scrollToBottom()
}

const backToConversationList = () => {
  showMobileChat.value = false
  messagesStore.setCurrentConversation(null)
}

const openReportModal = () => {
  reportReason.value = 'spam'
  reportDetails.value = ''
  showReportModal.value = true
}

const submitReport = async () => {
  if (!currentConversation.value || !viewingAsTeamStore.selectedTeamId) {
    notificationStore.error('Report Failed', 'Select a team and conversation first.')
    return
  }

  reporting.value = true
  const result = isTournamentConversation(currentConversation.value)
    ? await tournamentMessagesStore.reportConversation(
      currentConversation.value,
      viewerSide(currentConversation.value),
      reportReason.value,
      reportDetails.value
    )
    : await messagesStore.reportConversation(
      currentConversation.value,
      viewingAsTeamStore.selectedTeamId,
      reportReason.value,
      reportDetails.value
    )
  reporting.value = false
  if (!result.error) {
    showReportModal.value = false
    showMobileChat.value = false
    messagesStore.setCurrentConversation(null)
  }
}

const sendMessage = async () => {
  if (!newMessage.value.trim() || !currentConversation.value || messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage) {
    return
  }

  const conversation = currentConversation.value

  if (isGroupConversation(conversation)) {
    await groupMessagesStore.sendMessage(conversation.id, newMessage.value.trim())
  } else if (isTournamentConversation(conversation)) {
    await tournamentMessagesStore.sendMessage(
      conversation.id,
      viewerSide(conversation),
      newMessage.value.trim()
    )
  } else {
    const userTeamId = getUserTeamId(conversation)
    const otherTeam = getOtherTeam(conversation)
    const formattedMessage = formatMessageWithDates(newMessage.value.trim(), selectedDates.value)
    await messagesStore.sendMessage(
      conversation.match_request_id,
      userTeamId,
      otherTeam.id,
      formattedMessage
    )
  }

  // Clear form
  newMessage.value = ''
  selectedDates.value = []
  await nextTick()
  scrollToBottom()
}

const scrollToBottom = () => {
  if (messagesContainer.value) {
    messagesContainer.value.scrollTop = messagesContainer.value.scrollHeight
  }
}

const handleKeyPress = (event) => {
  if (event.key === 'Enter' && !event.shiftKey) {
    event.preventDefault()
    sendMessage()
  }
}

// Lifecycle
const refreshGroupInbox = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (teamId) {
    await groupMessagesStore.loadPeople(teamId)
    await groupMessagesStore.loadConversations(teamId)
  } else {
    await groupMessagesStore.loadConversations()
  }
}

const openGroupModal = async () => {
  groupTitle.value = ''
  selectedMemberIds.value = []
  if (viewingAsTeamStore.selectedTeamId) {
    await groupMessagesStore.loadPeople(viewingAsTeamStore.selectedTeamId)
  }
  showGroupModal.value = true
}

const createGroup = async () => {
  if (!viewingAsTeamStore.selectedTeamId) return
  const result = await groupMessagesStore.createGroup({
    teamId: viewingAsTeamStore.selectedTeamId,
    title: groupTitle.value,
    memberIds: selectedMemberIds.value
  })
  if (!result.error) {
    showGroupModal.value = false
    await refreshGroupInbox()
  }
}

onMounted(async () => {
  await profileStore.loadProfile()
  await teamStore.loadUserTeams()
  await rosterStore.loadRosterContext()
  await tournamentStore.loadMyTournaments()
  viewingAsTeamStore.validateSelection()
  messagesStore.initialize()
  await tournamentMessagesStore.loadConversations()
  groupMessagesStore.setupRealtimeSubscription()
  await refreshGroupInbox()
})

onUnmounted(() => {
  messagesStore.cleanupSubscription()
})

// Get conversation team IDs for availability picker
const getConversationTeamIds = (conversation) => {
  return getTeamIdsFromConversation(conversation)
}

// Message preview with embedded dates
const messagePreview = computed(() => {
  if (!newMessage.value.trim()) return ''
  return createMessagePreview(newMessage.value.trim(), selectedDates.value)
})

// Watch for viewing team changes and close current conversation
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], () => {
  // Close current conversation when team changes
  messagesStore.setCurrentConversation(null)
  showMobileChat.value = false
  // Clear message form
  newMessage.value = ''
  selectedDates.value = []
  refreshGroupInbox()
}, { immediate: false })
</script>

<template>
  <div :class="props.isModal ? 'h-full bg-gray-50 dark:bg-slate-900' : 'min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0'">
    <!-- Header -->
    <div v-if="!props.isModal" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <div class="flex flex-col lg:flex-row lg:items-center justify-between space-y-4 lg:space-y-0">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Team Messages</h1>
            <p class="text-gray-600 dark:text-gray-300">
              {{ profileStore.isPlayerSide ? 'Group messages with your team' : (viewingAsTeamStore.discoveringAsTournament ? 'Messages for this tournament' : 'Communicate with other teams and your roster') }}
            </p>
          </div>
          
          <!-- Viewing As Team Selector -->
          <div class="w-full sm:w-auto">
            <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
              Messaging as
            </label>
            <ViewingAsTeamSelector include-tournaments />
          </div>
        </div>
      </div>
    </div>

    <div :class="props.isModal ? 'h-full' : 'max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6'">

      <!-- Main Chat Interface -->
      <div class="bg-white dark:bg-slate-800 shadow-sm border border-gray-200 dark:border-slate-700 overflow-hidden flex flex-col" 
           :class="props.isModal ? 'h-full rounded-none' : 'rounded-lg'"
           :style="props.isModal ? 'height: 100%;' : 'height: calc(100vh - 200px);'">
        
        <div class="flex h-full">
          <!-- Conversations List -->
          <div class="w-full md:w-1/3 lg:w-1/4 border-r border-gray-200 dark:border-slate-700 flex flex-col"
               :class="{ 'hidden md:flex': showMobileChat && !props.isModal }">
            
            <!-- Conversations Header -->
            <div class="p-4 border-b border-gray-200 dark:border-slate-700">
              <div class="flex items-center justify-between gap-2">
                <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
                  Conversations
                  <span v-if="unreadCount > 0" 
                        class="ml-2 inline-flex items-center justify-center px-2 py-1 text-xs font-bold leading-none text-white bg-red-500 rounded-full">
                    {{ unreadCount }}
                  </span>
                </h2>
                <button
                  v-if="viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.discoveringAsTournament"
                  type="button"
                  class="text-sm text-primary-600 dark:text-primary-400"
                  @click="openGroupModal"
                >
                  New group
                </button>
              </div>
            </div>

            <!-- Conversations List -->
            <div class="flex-1 overflow-y-auto">
              <div v-if="messagesStore.loading" class="p-4">
                <div class="animate-pulse space-y-4">
                  <div v-for="i in 3" :key="i" class="flex items-center space-x-3">
                    <div class="w-12 h-12 bg-gray-300 dark:bg-slate-600 rounded-full"></div>
                    <div class="flex-1 space-y-2">
                      <div class="h-4 bg-gray-300 dark:bg-slate-600 rounded w-3/4"></div>
                      <div class="h-3 bg-gray-300 dark:bg-slate-600 rounded w-1/2"></div>
                    </div>
                  </div>
                </div>
              </div>

              <div v-else-if="conversations.length === 0" class="p-4 text-center">
                <div class="text-gray-500 dark:text-gray-400">
                  <svg class="w-12 h-12 mx-auto mb-4" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                    <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 12h.01M12 12h.01M16 12h.01M21 12c0 4.418-3.582 8-8 8a8.962 8.962 0 01-4.5-1.207L3 21l2.207-5.5A8.962 8.962 0 013 12c0-4.418 3.582-8 8-8s8 3.582 8 8z" />
                  </svg>
                  <p class="text-sm font-medium mb-2">No conversations yet</p>
                  <p class="text-xs mb-4">{{ profileStore.isPlayerSide ? 'Open the team group or start a new group with people on this roster.' : 'Find teams to play against and start conversations' }}</p>
                  <router-link
                    v-if="!profileStore.isPlayerSide"
                    to="/discovery" 
                    class="inline-flex items-center px-4 py-2 bg-primary-600 hover:bg-primary-700 text-white text-sm font-medium rounded-lg transition-colors">
                    <svg class="w-4 h-4 mr-2" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                      <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z" />
                    </svg>
                    Discover Teams
                  </router-link>
                </div>
              </div>

              <div v-else class="space-y-1">
                <div v-for="conversation in conversations" 
                     :key="conversationKey(conversation)"
                     class="conversation-item p-4 hover:bg-gray-50 dark:hover:bg-slate-700 cursor-pointer transition-colors border-b border-gray-100 dark:border-slate-600"
                     :class="{ 
                       'bg-blue-50 dark:bg-slate-700': isCurrentConversation(conversation),
                       'opacity-75': !getOtherTeam(conversation).active
                     }"
                     @click="selectConversation(conversation)">
                  
                  <div class="flex items-start space-x-3">
                    <!-- Team Icon -->
                    <div class="w-12 h-12 bg-primary-600 dark:bg-primary-500 rounded-full flex items-center justify-center flex-shrink-0">
                      <span class="text-white font-semibold text-lg">
                        {{ getOtherTeam(conversation).name.charAt(0) }}
                      </span>
                    </div>

                    <!-- Conversation Info -->
                    <div class="flex-1 min-w-0">
                      <div class="flex items-center justify-between">
                        <h3 class="text-sm font-semibold text-gray-900 dark:text-gray-100 truncate">
                          {{ getOtherTeam(conversation).name }}
                        </h3>
                                                 <div class="flex items-center space-x-2">
                           <span class="text-xs text-gray-500 dark:text-gray-400">
                             {{ formatTime(conversation.last_activity_at) }}
                           </span>
                          <span v-if="getUnreadCount(conversation) > 0"
                                class="inline-flex items-center justify-center px-2 py-1 text-xs font-bold leading-none text-white bg-red-500 rounded-full">
                            {{ getUnreadCount(conversation) }}
                          </span>
                        </div>
                      </div>
                      
                      <p class="text-xs text-gray-600 dark:text-gray-400 mb-1">
                        {{ getOtherTeam(conversation).sport }}<template v-if="conversation.status"> • {{ conversation.status }}</template>
                        <span v-if="!getOtherTeam(conversation).active" class="ml-2 inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200">
                          Team Inactive
                        </span>
                      </p>
                      
                      <p class="text-sm text-gray-600 dark:text-gray-400 truncate">
                        {{ conversation.last_message || conversation.initial_message || 'No messages yet' }}
                      </p>
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </div>

          <!-- Chat Interface -->
          <div class="flex-1 flex flex-col" :class="{ 'hidden md:flex': !showMobileChat && !currentConversation && !props.isModal }">
            
            <!-- No Conversation Selected -->
            <div v-if="!currentConversation" class="flex-1 flex items-center justify-center">
              <div class="text-center text-gray-500 dark:text-gray-400">
                <svg class="w-16 h-16 mx-auto mb-4" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                  <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 12h.01M12 12h.01M16 12h.01M21 12c0 4.418-3.582 8-8 8a8.962 8.962 0 01-4.5-1.207L3 21l2.207-5.5A8.962 8.962 0 013 12c0-4.418 3.582-8 8-8s8 3.582 8 8z" />
                </svg>
                <h3 class="text-lg font-medium mb-2">Select a conversation</h3>
                <p class="text-sm">Choose a team from the list to start messaging</p>
              </div>
            </div>

            <!-- Chat with Selected Team -->
            <div v-else class="flex-1 flex flex-col h-0">
              <!-- Chat Header -->
              <div class="p-4 border-b border-gray-200 dark:border-slate-700 bg-white dark:bg-slate-800">
                <div class="flex items-center space-x-3">
                  <!-- Mobile Back Button -->
                  <button v-if="!props.isModal" 
                          @click="backToConversationList" 
                          class="md:hidden p-2 text-gray-500 hover:text-gray-700 dark:text-gray-400 dark:hover:text-gray-200">
                    <svg class="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                      <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 19l-7-7 7-7" />
                    </svg>
                  </button>

                  <!-- Team Info -->
                  <div class="w-10 h-10 bg-primary-600 dark:bg-primary-500 rounded-full flex items-center justify-center">
                    <span class="text-white font-semibold">
                      {{ getOtherTeam(currentConversation).name.charAt(0) }}
                    </span>
                  </div>
                  <div class="flex-1 min-w-0">
                    <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
                      {{ getOtherTeam(currentConversation).name }}
                    </h3>
                    <p class="text-sm text-gray-600 dark:text-gray-400">
                      {{ getOtherTeam(currentConversation).sport }}<template v-if="currentConversation.status"> • {{ currentConversation.status }}</template>
                      <span v-if="!getOtherTeam(currentConversation).active" class="ml-2 inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200">
                        Team Inactive
                      </span>
                    </p>
                  </div>
                  <button
                    v-if="!isGroupConversation(currentConversation)"
                    type="button"
                    class="ml-auto text-sm text-red-600 dark:text-red-400 hover:underline"
                    @click="openReportModal"
                  >
                    Report
                  </button>
                </div>
              </div>

              <!-- Messages Container -->
              <div ref="messagesContainer" 
                   class="flex-1 overflow-y-auto p-4 space-y-4 bg-gray-50 dark:bg-slate-900 min-h-0">
                
                <!-- Initial Message -->
                <div v-if="currentConversation.initial_message && !isGroupConversation(currentConversation)" class="flex"
                     :class="conversationStartedByViewer(currentConversation) ? 'justify-end' : 'justify-start'">
                  <div class="max-w-xs lg:max-w-md">
                                         <!-- Sender Label -->
                     <div class="text-xs text-gray-500 dark:text-gray-400 mb-1 px-1 flex items-center"
                          :class="conversationStartedByViewer(currentConversation) ? 'justify-end' : 'justify-start'">
                       <svg class="w-3 h-3 mr-1 text-gray-400" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                         <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 12h.01M12 12h.01M16 12h.01M21 12c0 4.418-3.582 8-8 8a8.962 8.962 0 01-4.5-1.207L3 21l2.207-5.5A8.962 8.962 0 013 12c0-4.418 3.582-8 8-8s8 3.582 8 8z" />
                       </svg>
                       {{ conversationStartedByViewer(currentConversation) ? 'You' : getOtherTeam(currentConversation).name }}
                       <span class="opacity-75 ml-1">started this conversation</span>
                     </div>
                    
                    <!-- Message Bubble -->
                    <div class="px-4 py-2 rounded-lg border-2"
                         :class="conversationStartedByViewer(currentConversation) 
                           ? 'bg-blue-500 text-white rounded-br-sm border-blue-500' 
                           : 'bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 border-gray-300 dark:border-slate-600 rounded-bl-sm'">
                      
                      <MessageDisplay 
                        :message="currentConversation.initial_message" 
                        :variant="conversationStartedByViewer(currentConversation) ? 'sent' : 'received'"
                      />
                      
                      <!-- Timestamp -->
                      <div class="flex items-center justify-end mt-1">
                        <span class="text-xs opacity-75">
                          {{ formatTime(currentConversation.created_at) }}
                        </span>
                      </div>
                    </div>
                  </div>
                </div>

                <!-- Separator after initial message -->
                <div v-if="currentConversation.initial_message && currentMessages.length > 0 && !isGroupConversation(currentConversation)" class="flex items-center my-4">
                  <div class="flex-1 border-t border-gray-200 dark:border-slate-600"></div>
                  <div class="px-3 text-xs text-gray-500 dark:text-gray-400 bg-gray-50 dark:bg-slate-900">
                    Conversation
                  </div>
                  <div class="flex-1 border-t border-gray-200 dark:border-slate-600"></div>
                </div>

                <!-- Messages -->
                <div v-for="message in currentMessages" :key="message.id" class="flex"
                     :class="messageSentByViewer(message, currentConversation) ? 'justify-end' : 'justify-start'">
                  
                  <div class="max-w-xs lg:max-w-md">
                    <!-- Sender Label -->
                    <div class="text-xs text-gray-500 dark:text-gray-400 mb-1 px-1"
                         :class="messageSentByViewer(message, currentConversation) ? 'text-right' : 'text-left'">
                      {{ messageSentByViewer(message, currentConversation) ? 'You' : (isGroupConversation(currentConversation) ? 'Team member' : getOtherTeam(currentConversation).name) }}
                    </div>
                    
                    <!-- Message Bubble -->
                    <div class="px-4 py-2 rounded-lg"
                         :class="messageSentByViewer(message, currentConversation) 
                           ? 'bg-blue-500 text-white rounded-br-sm' 
                           : 'bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 border border-gray-200 dark:border-slate-600 rounded-bl-sm'">
                      
                      <MessageDisplay 
                        :message="message.message" 
                        :variant="messageSentByViewer(message, currentConversation) ? 'sent' : 'received'"
                      />
                      
                      <div class="flex items-center justify-end mt-1 space-x-1">
                        <span class="text-xs opacity-75">
                          {{ formatMessageTime(message.sent_at) }}
                        </span>
                        <svg v-if="messageSentByViewer(message, currentConversation) && message.is_read && !isGroupConversation(currentConversation)" 
                             class="w-3 h-3 opacity-75" 
                             fill="currentColor" viewBox="0 0 20 20">
                          <path fill-rule="evenodd" d="M16.707 5.293a1 1 0 010 1.414l-8 8a1 1 0 01-1.414 0l-4-4a1 1 0 011.414-1.414L8 12.586l7.293-7.293a1 1 0 011.414 0z" clip-rule="evenodd" />
                        </svg>
                      </div>
                    </div>
                  </div>
                </div>

                <!-- Loading indicator for new messages -->
                <div v-if="messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage || groupMessagesStore.sendingMessage" class="flex justify-end">
                  <div class="max-w-xs lg:max-w-md">
                    <!-- Sender Label -->
                    <div class="text-xs text-gray-500 dark:text-gray-400 mb-1 px-1 text-right">
                      You
                    </div>
                    
                    <!-- Message Bubble -->
                    <div class="px-4 py-2 bg-blue-400 text-white rounded-lg rounded-br-sm opacity-75">
                      <div class="flex items-center space-x-2">
                        <div class="animate-pulse">Sending...</div>
                        <div class="flex space-x-1">
                          <div class="w-1 h-1 bg-white rounded-full animate-bounce"></div>
                          <div class="w-1 h-1 bg-white rounded-full animate-bounce" style="animation-delay: 0.1s"></div>
                          <div class="w-1 h-1 bg-white rounded-full animate-bounce" style="animation-delay: 0.2s"></div>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </div>

              <!-- Message Input -->
              <div class="border-t border-gray-200 dark:border-slate-700 bg-white dark:bg-slate-800">
                <!-- Inactive Team Notice -->
                <div v-if="currentConversation && !getOtherTeam(currentConversation).active" class="p-4 bg-red-50 dark:bg-red-900/20 border-b border-red-200 dark:border-red-800">
                  <div class="flex items-center space-x-2 text-red-800 dark:text-red-200">
                    <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 20 20">
                      <path fill-rule="evenodd" d="M8.257 3.099c.765-1.36 2.722-1.36 3.486 0l5.58 9.92c.75 1.334-.213 2.98-1.742 2.98H4.42c-1.53 0-2.493-1.646-1.743-2.98l5.58-9.92zM11 13a1 1 0 11-2 0 1 1 0 012 0zm-1-8a1 1 0 00-1 1v3a1 1 0 002 0V6a1 1 0 00-1-1z" clip-rule="evenodd" />
                    </svg>
                    <span class="text-sm font-medium">This team is no longer active. You cannot send new messages.</span>
                  </div>
                </div>

                <!-- Availability Picker -->
                <div v-if="currentConversation && getOtherTeam(currentConversation).active && !isTournamentConversation(currentConversation) && !isGroupConversation(currentConversation)" class="p-3 border-b border-gray-100 dark:border-slate-700">
                  <AvailabilityPicker 
                    :team-ids="getConversationTeamIds(currentConversation)"
                    v-model="selectedDates"
                  />
                </div>

                <!-- Message Input Form -->
                <div v-if="currentConversation && getOtherTeam(currentConversation).active" class="p-4">
                  <div class="flex items-end space-x-3">
                    <div class="flex-1">
                      <textarea v-model="newMessage"
                                @keydown="handleKeyPress"
                                placeholder="Type a message..."
                                rows="1"
                                class="w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg focus:ring-2 focus:ring-primary-500 focus:border-transparent resize-none bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 placeholder-gray-500 dark:placeholder-gray-400"
                                style="min-height: 40px; max-height: 120px;"></textarea>
                    </div>
                    <button @click="sendMessage"
                            :disabled="!newMessage.trim() || messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage || groupMessagesStore.sendingMessage"
                            class="px-4 py-2 bg-primary-600 hover:bg-primary-700 disabled:bg-gray-300 dark:disabled:bg-slate-600 text-white rounded-lg transition-colors duration-200 flex items-center justify-center min-w-[80px]">
                      <span v-if="!messagesStore.sendingMessage">Send</span>
                      <div v-else class="animate-spin rounded-full h-4 w-4 border-b-2 border-white"></div>
                    </button>
                  </div>
                  
                  <!-- Message Preview -->
                  <div v-if="messagePreview && newMessage.trim()" class="mt-2">
                    <p class="text-xs text-gray-500 dark:text-gray-400">
                      Preview: {{ messagePreview }}
                    </p>
                  </div>
                  
                  <p class="text-xs text-gray-500 dark:text-gray-400 mt-1">
                    Press Enter to send, Shift+Enter for new line
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <div v-if="showGroupModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6 shadow-2xl">
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">New group</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Choose people from this team. The manager and linked roster accounts can be included.</p>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Group name</label>
        <input v-model="groupTitle" type="text" maxlength="120" class="input-field mb-4" placeholder="Parents and coaches" />
        <div class="max-h-48 overflow-y-auto mb-4 space-y-2">
          <label v-for="person in groupMessagesStore.people.filter(person => person.user_id !== authStore.user?.id)" :key="person.user_id" class="flex items-center gap-2 text-sm text-gray-800 dark:text-gray-100">
            <input type="checkbox" :value="person.user_id" v-model="selectedMemberIds" />
            {{ person.email }} · {{ person.role_label }}
          </label>
          <p v-if="groupMessagesStore.people.length <= 1" class="text-sm text-gray-500">Invite roster accounts first so they can join a group.</p>
        </div>
        <div class="flex space-x-3">
          <button type="button" class="btn btn-secondary flex-1" @click="showGroupModal = false">Cancel</button>
          <button type="button" class="btn btn-primary flex-1" :disabled="!groupTitle.trim() || selectedMemberIds.length === 0" @click="createGroup">Create</button>
        </div>
      </div>
    </div>

    <div v-if="showReportModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6 shadow-2xl">
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">Report this conversation</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          Reporting saves the complaint and blocks further messages in this conversation.
        </p>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Reason</label>
        <select v-model="reportReason" class="input-field mb-4">
          <option value="spam">Spam</option>
          <option value="harassment">Harassment</option>
          <option value="other">Other</option>
        </select>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Details (optional)</label>
        <textarea v-model="reportDetails" rows="3" class="input-field mb-4" placeholder="What happened?"></textarea>
        <div class="flex space-x-3">
          <button type="button" class="btn btn-secondary flex-1" @click="showReportModal = false">Cancel</button>
          <button type="button" class="btn btn-primary flex-1" :disabled="reporting" @click="submitReport">
            {{ reporting ? 'Reporting...' : 'Submit Report' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.conversation-item:last-child {
  border-bottom: none;
}

/* Custom scrollbar for messages */
div[ref="messagesContainer"]::-webkit-scrollbar {
  width: 6px;
}

div[ref="messagesContainer"]::-webkit-scrollbar-track {
  background: transparent;
}

div[ref="messagesContainer"]::-webkit-scrollbar-thumb {
  background: #cbd5e0;
  border-radius: 3px;
}

.dark div[ref="messagesContainer"]::-webkit-scrollbar-thumb {
  background: #475569;
}

div[ref="messagesContainer"]::-webkit-scrollbar-thumb:hover {
  background: #a0aec0;
}

.dark div[ref="messagesContainer"]::-webkit-scrollbar-thumb:hover {
  background: #64748b;
}

/* Auto-resize textarea */
textarea {
  resize: none;
  overflow-y: hidden;
}
</style> 