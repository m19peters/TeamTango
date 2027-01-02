<script setup>
import { onMounted, onUnmounted, ref, computed, nextTick, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useMessagesStore } from '../stores/messages.js'
import { useTeamStore } from '../stores/teams.js'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useTournamentMessagesStore } from '../stores/tournamentMessages.js'
import { useProfileStore } from '../stores/profile.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useGroupMessagesStore } from '../stores/groupMessages.js'
import { useDirectMessagesStore } from '../stores/directMessages.js'
import { useRosterStore } from '../stores/roster.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import UserAvatar from '../components/UserAvatar.vue'
import AvailabilityPicker from '../components/AvailabilityPicker.vue'
import MessageDisplay from '../components/MessageDisplay.vue'
import { formatMessageWithDates, createMessagePreview, getTeamIdsFromConversation } from '../utils/messageUtils.js'
import { useNotificationStore } from '../stores/notifications.js'

const props = defineProps({
  isModal: {
    type: Boolean,
    default: false
  }
})

const route = useRoute()
const router = useRouter()
const messagesStore = useMessagesStore()
const teamStore = useTeamStore()
const authStore = useAuthStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const tournamentStore = useTournamentStore()
const tournamentMessagesStore = useTournamentMessagesStore()
const profileStore = useProfileStore()
const teamMembership = useTeamMembershipStore()
const isPlayerSide = computed(() => teamMembership.isPlayerSide)
const groupMessagesStore = useGroupMessagesStore()
const directMessagesStore = useDirectMessagesStore()
const rosterStore = useRosterStore()
const notificationStore = useNotificationStore()

const newMessage = ref('')
const showReportModal = ref(false)
const reportReason = ref('spam')
const reportDetails = ref('')
const reporting = ref(false)
const selectedDates = ref([])
const messagesContainer = ref(null)
const showMobileChat = ref(false)
const showGroupModal = ref(false)
const showDirectModal = ref(false)
const groupTitle = ref('')
const selectedMemberIds = ref([])
const inboxFilter = ref('all')

const isGroupConversation = (conversation) => conversation?.kind === 'group' || conversation?.kind === 'supervised-group'
const isDirectConversation = (conversation) => conversation?.kind === 'direct' || conversation?.kind === 'supervised-direct'
const isSupervisedConversation = (conversation) => conversation?.kind === 'supervised-group' || conversation?.kind === 'supervised-direct'
const isTournamentConversation = (conversation) => conversation?.kind === 'tournament'
const canSendInConversation = (conversation) => {
  if (!conversation) return false
  if (isSupervisedConversation(conversation)) return Boolean(conversation.can_send)
  return getOtherTeam(conversation).active !== false
}

const groupConversations = computed(() => {
  const teamId = viewingAsTeamStore.selectedTeamId
  return groupMessagesStore.conversations.filter(conv => !teamId || conv.team_id === teamId)
})

const ownConversations = computed(() => {
  const directs = directMessagesStore.conversations

  if (isPlayerSide.value) {
    return [...groupConversations.value, ...directs].sort((a, b) => new Date(b.last_activity_at) - new Date(a.last_activity_at))
  }

  if (viewingAsTeamStore.discoveringAsTournament) {
    const tournamentConversations = tournamentMessagesStore.conversations.filter(conv =>
      conv.tournament_id === viewingAsTeamStore.selectedTournamentId
    )
    return [...tournamentConversations, ...directs].sort((a, b) => new Date(b.last_activity_at) - new Date(a.last_activity_at))
  }

  if (!viewingAsTeamStore.selectedTeamId) return [...directs]

  const teamConversations = messagesStore.sortedConversations.filter(conv =>
    conv.requesting_team_id === viewingAsTeamStore.selectedTeamId ||
    conv.target_team_id === viewingAsTeamStore.selectedTeamId
  )
  const tournamentConversations = tournamentMessagesStore.conversations.filter(conv =>
    conv.team_id === viewingAsTeamStore.selectedTeamId
  )

  return [...teamConversations, ...tournamentConversations, ...groupConversations.value, ...directs].sort((a, b) => {
    return new Date(b.last_activity_at) - new Date(a.last_activity_at)
  })
})

const conversations = computed(() => {
  const source = inboxFilter.value === 'player'
    ? directMessagesStore.supervisedThreads
    : ownConversations.value

  if (inboxFilter.value === 'all' || inboxFilter.value === 'player') return source
  if (inboxFilter.value === 'direct') return source.filter(conv => conv.kind === 'direct')
  if (inboxFilter.value === 'group') return source.filter(conv => conv.kind === 'group')
  if (inboxFilter.value === 'team') return source.filter(conv => !conv.kind)
  if (inboxFilter.value === 'tournament') return source.filter(conv => conv.kind === 'tournament')
  return source
})

const currentConversation = computed(() => messagesStore.currentConversation)
const currentMessages = computed(() => {
  const conversation = messagesStore.currentConversation
  if (!conversation) return []
  if (isGroupConversation(conversation)) {
    return groupMessagesStore.messagesFor(conversation.id)
  }
  if (isDirectConversation(conversation)) {
    return directMessagesStore.messagesFor(conversation.id)
  }
  if (isTournamentConversation(conversation)) {
    return tournamentMessagesStore.messagesFor(conversation.id)
  }
  return messagesStore.currentMessages
})
const unreadCount = computed(() => {
  return ownConversations.value.reduce((total, conv) => total + getUnreadCount(conv), 0)
})

const inboxFilters = computed(() => {
  const filters = [{ id: 'all', label: 'All' }, { id: 'direct', label: 'Direct' }, { id: 'group', label: 'Groups' }]
  if (!isPlayerSide.value) {
    filters.push({ id: 'team', label: 'Teams' }, { id: 'tournament', label: 'Tournaments' })
  }
  if (directMessagesStore.supervisedThreads.length) {
    filters.push({ id: 'player', label: 'Player messages' })
  }
  return filters
})

const viewerSide = (conversation) => {
  if (!isTournamentConversation(conversation)) return null
  return viewingAsTeamStore.discoveringAsTournament ? 'tournament' : 'team'
}

const conversationStartedByViewer = (conversation) => {
  if (isGroupConversation(conversation) || isDirectConversation(conversation)) return false
  if (isTournamentConversation(conversation)) {
    return conversation.started_by === viewerSide(conversation)
  }
  return conversation.requesting_team_id === getUserTeamId(conversation)
}

const messageSentByViewer = (message, conversation) => {
  if (isGroupConversation(conversation) || isDirectConversation(conversation)) {
    return message.sender_user_id === authStore.user?.id
  }
  if (isTournamentConversation(conversation)) {
    return message.sender_side === viewerSide(conversation)
  }
  return message.sender_team_id === getUserTeamId(conversation)
}

const conversationKey = (conversation) => {
  if (isGroupConversation(conversation) || isTournamentConversation(conversation) || isDirectConversation(conversation)) {
    return `${conversation.kind}-${conversation.id}`
  }
  return conversation.match_request_id
}

const isCurrentConversation = (conversation) => {
  if (!currentConversation.value) return false
  return conversationKey(conversation) === conversationKey(currentConversation.value)
}

const conversationKindLabel = (conversation) => {
  if (conversation?.kind === 'supervised-group') return 'Player group'
  if (conversation?.kind === 'supervised-direct') return 'Player direct'
  if (conversation?.kind === 'group') return 'Group'
  if (conversation?.kind === 'direct') return 'Direct'
  if (conversation?.kind === 'tournament') return 'Tournament'
  return 'Team'
}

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
  } else if (diffInHours < 168) {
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
  if (!conversation) {
    return { id: null, name: '', sport: '', active: true }
  }
  if (isDirectConversation(conversation)) {
    return {
      id: conversation.other_user_id || conversation.id,
      name: conversation.other_display_name || conversation.title || 'Direct message',
      sport: conversation.player_name ? `${conversation.player_name}'s messages` : 'Direct message',
      avatar: conversation.other_avatar_url || conversation.avatar_url || '',
      active: true
    }
  }
  if (isGroupConversation(conversation)) {
    return {
      id: conversation.id,
      name: conversation.title,
      sport: conversation.player_name ? `${conversation.player_name}'s group` : (conversation.team_name || 'Group'),
      avatar: conversation.avatar_url || '',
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

const getUserTeamId = () => viewingAsTeamStore.selectedTeamId

const getUnreadCount = (conversation) => {
  if (isSupervisedConversation(conversation)) return 0
  if (conversation.kind === 'direct') return conversation.unread_count || 0
  if (conversation.kind === 'group') return conversation.unread_count || 0
  if (isTournamentConversation(conversation)) {
    return viewingAsTeamStore.discoveringAsTournament
      ? conversation.tournament_unread_count || 0
      : conversation.team_unread_count || 0
  }
  const userTeamId = getUserTeamId()
  return userTeamId === conversation.requesting_team_id
    ? conversation.requesting_team_unread_count || 0
    : conversation.target_team_unread_count || 0
}

const senderLabel = (message, conversation) => {
  if (messageSentByViewer(message, conversation)) return 'You'
  if (isGroupConversation(conversation) || isDirectConversation(conversation)) {
    return message.sender_display_name || 'Team member'
  }
  return getOtherTeam(conversation).name
}

const selectConversation = async (conversation) => {
  if (isGroupConversation(conversation)) {
    messagesStore.currentConversation = conversation
    await groupMessagesStore.loadMessages(conversation.id)
    if (!isSupervisedConversation(conversation) || conversation.can_send) {
      await groupMessagesStore.markRead(conversation.id)
    }
  } else if (isDirectConversation(conversation)) {
    messagesStore.currentConversation = conversation
    await directMessagesStore.loadMessages(conversation.id)
    if (!isSupervisedConversation(conversation) || conversation.can_send) {
      await directMessagesStore.markRead(conversation.id)
    }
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
  if (!newMessage.value.trim() || !currentConversation.value || !canSendInConversation(currentConversation.value)) {
    return
  }
  if (messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage || groupMessagesStore.sendingMessage || directMessagesStore.sendingMessage) {
    return
  }

  const conversation = currentConversation.value

  if (isGroupConversation(conversation)) {
    await groupMessagesStore.sendMessage(conversation.id, newMessage.value.trim())
  } else if (isDirectConversation(conversation)) {
    await directMessagesStore.sendMessage(conversation.id, newMessage.value.trim())
  } else if (isTournamentConversation(conversation)) {
    await tournamentMessagesStore.sendMessage(
      conversation.id,
      viewerSide(conversation),
      newMessage.value.trim()
    )
  } else {
    const userTeamId = getUserTeamId()
    const otherTeam = getOtherTeam(conversation)
    const formattedMessage = formatMessageWithDates(newMessage.value.trim(), selectedDates.value)
    await messagesStore.sendMessage(
      conversation.match_request_id,
      userTeamId,
      otherTeam.id,
      formattedMessage
    )
  }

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

const refreshGroupInbox = async () => {
  const teamId = viewingAsTeamStore.selectedTeamId
  if (teamId) {
    await groupMessagesStore.loadPeople(teamId)
    await groupMessagesStore.loadConversations(teamId)
  } else {
    await groupMessagesStore.loadConversations()
  }
}

const refreshDirectInbox = async () => {
  await directMessagesStore.loadConversations()
  await directMessagesStore.loadSupervisedThreads()
}

const openGroupModal = async () => {
  groupTitle.value = ''
  selectedMemberIds.value = []
  if (viewingAsTeamStore.selectedTeamId) {
    await groupMessagesStore.loadPeople(viewingAsTeamStore.selectedTeamId)
  }
  showGroupModal.value = true
}

const openDirectModal = async () => {
  const teamId = isPlayerSide.value || !viewingAsTeamStore.discoveringAsTournament
    ? viewingAsTeamStore.selectedTeamId
    : null
  await directMessagesStore.loadRecipients(isPlayerSide.value ? teamId : null)
  showDirectModal.value = true
}

const startDirectWith = async (userId) => {
  const result = await directMessagesStore.startConversation(userId)
  if (result.error) return
  showDirectModal.value = false
  inboxFilter.value = 'all'
  if (route.query.user) {
    const query = typeof route.query.from === 'string' && route.query.from
      ? { from: route.query.from }
      : {}
    router.replace({ path: '/messages', query })
  }
  if (result.data) {
    await selectConversation(result.data)
  }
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

const openRequestedUser = async () => {
  const userId = typeof route.query.user === 'string' ? route.query.user : ''
  if (!userId) return
  await startDirectWith(userId)
}

onMounted(async () => {
  await profileStore.loadProfile()
  await teamMembership.load()
  await teamStore.loadUserTeams()
  await rosterStore.loadRosterContext()
  await tournamentStore.loadMyTournaments()
  viewingAsTeamStore.validateSelection()
  messagesStore.initialize()
  await tournamentMessagesStore.loadConversations()
  groupMessagesStore.setupRealtimeSubscription()
  directMessagesStore.setupRealtimeSubscription()
  await refreshGroupInbox()
  await refreshDirectInbox()
  await openRequestedUser()
})

onUnmounted(() => {
  messagesStore.cleanupSubscription()
})

const getConversationTeamIds = (conversation) => {
  return getTeamIdsFromConversation(conversation)
}

const messagePreview = computed(() => {
  if (!newMessage.value.trim()) return ''
  return createMessagePreview(newMessage.value.trim(), selectedDates.value)
})

const messageCrumbs = computed(() => {
  if (route.query.from === 'roster') {
    return [{ label: 'Roster', to: '/roster' }]
  }
  return [{ label: 'Feed', to: '/feed' }]
})

watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], () => {
  messagesStore.setCurrentConversation(null)
  showMobileChat.value = false
  newMessage.value = ''
  selectedDates.value = []
  refreshGroupInbox()
}, { immediate: false })

watch(() => route.query.user, async (userId) => {
  if (typeof userId === 'string' && userId) {
    await startDirectWith(userId)
  }
})
</script>

<template>
  <div :class="props.isModal ? 'h-full bg-gray-50 dark:bg-slate-900' : 'min-h-screen bg-gray-50 dark:bg-slate-900'">
    <div v-if="!props.isModal" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <Breadcrumbs class="mb-2" :parents="messageCrumbs" current="Messages" />
        <div class="flex flex-col lg:flex-row lg:items-center justify-between space-y-4 lg:space-y-0">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Messages</h1>
            <p class="text-gray-600 dark:text-gray-300">
              {{ isPlayerSide
                ? 'Message people on your team. Parents and guardians can also review a player’s messages.'
                : (viewingAsTeamStore.discoveringAsTournament
                  ? 'Tournament threads and direct messages with team managers.'
                  : 'Team, tournament, group, and direct messages.') }}
            </p>
          </div>

        </div>
      </div>
    </div>

    <div :class="props.isModal ? 'h-full' : 'max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6'">
      <div class="bg-white dark:bg-slate-800 shadow-sm border border-gray-200 dark:border-slate-700 overflow-hidden flex flex-col"
           :class="props.isModal ? 'h-full rounded-none' : 'rounded-lg'"
           :style="props.isModal ? 'height: 100%;' : 'height: calc(100vh - 200px);'">

        <div class="flex h-full">
          <div class="w-full md:w-1/3 lg:w-1/4 border-r border-gray-200 dark:border-slate-700 flex flex-col"
               :class="{ 'hidden md:flex': showMobileChat && !props.isModal }">

            <div class="p-4 border-b border-gray-200 dark:border-slate-700 space-y-3">
              <div class="flex items-center justify-between gap-2">
                <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
                  Inbox
                  <span v-if="unreadCount > 0"
                        class="ml-2 inline-flex items-center justify-center px-2 py-1 text-xs font-bold leading-none text-white bg-red-500 rounded-full">
                    {{ unreadCount }}
                  </span>
                </h2>
              </div>
              <div class="flex flex-wrap gap-2">
                <button
                  type="button"
                  class="btn btn-primary text-sm px-3 py-1"
                  @click="openDirectModal"
                >
                  New message
                </button>
                <button
                  v-if="viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.discoveringAsTournament"
                  type="button"
                  class="btn btn-secondary text-sm px-3 py-1"
                  @click="openGroupModal"
                >
                  New group
                </button>
              </div>
              <div class="flex flex-wrap gap-1">
                <button
                  v-for="filter in inboxFilters"
                  :key="filter.id"
                  type="button"
                  class="px-2 py-1 rounded-full text-xs font-medium"
                  :class="inboxFilter === filter.id
                    ? 'bg-primary-600 text-white'
                    : 'bg-gray-100 dark:bg-slate-700 text-gray-700 dark:text-gray-200'"
                  @click="inboxFilter = filter.id"
                >
                  {{ filter.label }}
                </button>
              </div>
            </div>

            <div class="flex-1 overflow-y-auto">
              <div v-if="messagesStore.loading || directMessagesStore.loading" class="p-4">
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
                  <p class="text-sm font-medium mb-2">No conversations yet</p>
                  <p class="text-xs mb-4">
                    {{ inboxFilter === 'player'
                      ? 'Player messages appear here when a linked player or household account has a group or direct thread.'
                      : (isPlayerSide
                        ? 'Start a direct message with someone on this team, or open the team group.'
                        : 'Start a direct message, or find teams and tournaments to contact.') }}
                  </p>
                  <router-link
                    v-if="!isPlayerSide && inboxFilter !== 'player'"
                    to="/discovery"
                    class="inline-flex items-center px-4 py-2 bg-primary-600 hover:bg-primary-700 text-white text-sm font-medium rounded-lg transition-colors">
                    Discover Teams
                  </router-link>
                </div>
              </div>

              <div v-else>
                <button
                  v-for="conversation in conversations"
                  :key="conversationKey(conversation)"
                  type="button"
                  class="conversation-item w-full text-left p-4 hover:bg-gray-50 dark:hover:bg-slate-700 cursor-pointer transition-colors border-b border-gray-100 dark:border-slate-600"
                  :class="{
                    'bg-blue-50 dark:bg-slate-700': isCurrentConversation(conversation),
                    'opacity-75': !getOtherTeam(conversation).active
                  }"
                  @click="selectConversation(conversation)"
                >
                  <div class="flex items-start space-x-3">
                    <UserAvatar
                      :src="getOtherTeam(conversation).avatar || ''"
                      :name="getOtherTeam(conversation).name"
                      size="lg"
                    />

                    <div class="flex-1 min-w-0">
                      <div class="flex items-center justify-between gap-2">
                        <h3 class="text-sm font-semibold text-gray-900 dark:text-gray-100 truncate">
                          {{ getOtherTeam(conversation).name }}
                        </h3>
                        <div class="flex items-center space-x-2 shrink-0">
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
                        <span class="inline-flex items-center px-2 py-0.5 rounded-full bg-gray-100 dark:bg-slate-700 mr-1">
                          {{ conversationKindLabel(conversation) }}
                        </span>
                        {{ [getOtherTeam(conversation).sport, conversation.status].filter(Boolean).join(', ') }}
                        <span v-if="!getOtherTeam(conversation).active" class="ml-2 inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200">
                          Team Inactive
                        </span>
                      </p>

                      <p class="text-sm text-gray-600 dark:text-gray-400 truncate">
                        {{ conversation.last_message || conversation.initial_message || 'No messages yet' }}
                      </p>
                    </div>
                  </div>
                </button>
              </div>
            </div>
          </div>

          <div class="flex-1 flex flex-col" :class="{ 'hidden md:flex': !showMobileChat && !currentConversation && !props.isModal }">
            <div v-if="!currentConversation" class="flex-1 flex items-center justify-center">
              <div class="text-center text-gray-500 dark:text-gray-400 px-6">
                <h3 class="text-lg font-medium mb-2">Select a conversation</h3>
                <p class="text-sm">Choose a thread from the inbox, or start a new message.</p>
              </div>
            </div>

            <div v-else class="flex-1 flex flex-col h-0">
              <div class="p-4 border-b border-gray-200 dark:border-slate-700 bg-white dark:bg-slate-800">
                <div class="flex items-center space-x-3">
                  <button v-if="!props.isModal"
                          @click="backToConversationList"
                          class="md:hidden p-2 text-gray-500 hover:text-gray-700 dark:text-gray-400 dark:hover:text-gray-200">
                    <svg class="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                      <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 19l-7-7 7-7" />
                    </svg>
                  </button>

                  <UserAvatar
                    :src="getOtherTeam(currentConversation).avatar || ''"
                    :name="getOtherTeam(currentConversation).name"
                  />
                  <div class="flex-1 min-w-0">
                    <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
                      {{ getOtherTeam(currentConversation).name }}
                    </h3>
                    <p class="text-sm text-gray-600 dark:text-gray-400">
                      {{ [conversationKindLabel(currentConversation), getOtherTeam(currentConversation).sport, currentConversation.status].filter(Boolean).join(', ') }}
                    </p>
                    <p v-if="isSupervisedConversation(currentConversation) && !currentConversation.can_send" class="text-xs text-amber-700 dark:text-amber-300 mt-1">
                      You can read {{ currentConversation.player_name }}'s messages here. Reply from your own account if you are in the thread.
                    </p>
                  </div>
                  <button
                    v-if="!isGroupConversation(currentConversation) && !isDirectConversation(currentConversation)"
                    type="button"
                    class="ml-auto text-sm text-red-600 dark:text-red-400 hover:underline"
                    @click="openReportModal"
                  >
                    Report
                  </button>
                </div>
              </div>

              <div ref="messagesContainer"
                   class="flex-1 overflow-y-auto p-4 space-y-4 bg-gray-50 dark:bg-slate-900 min-h-0">

                <div v-if="currentConversation.initial_message && !isGroupConversation(currentConversation) && !isDirectConversation(currentConversation)" class="flex"
                     :class="conversationStartedByViewer(currentConversation) ? 'justify-end' : 'justify-start'">
                  <div class="max-w-xs lg:max-w-md">
                    <div class="text-xs text-gray-500 dark:text-gray-400 mb-1 px-1 flex items-center"
                         :class="conversationStartedByViewer(currentConversation) ? 'justify-end' : 'justify-start'">
                      {{ conversationStartedByViewer(currentConversation) ? 'You' : getOtherTeam(currentConversation).name }}
                      <span class="opacity-75 ml-1">started this conversation</span>
                    </div>

                    <div class="px-4 py-2 rounded-lg border-2"
                         :class="conversationStartedByViewer(currentConversation)
                           ? 'bg-blue-500 text-white rounded-br-sm border-blue-500'
                           : 'bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 border-gray-300 dark:border-slate-600 rounded-bl-sm'">
                      <MessageDisplay
                        :message="currentConversation.initial_message"
                        :variant="conversationStartedByViewer(currentConversation) ? 'sent' : 'received'"
                      />
                      <div class="flex items-center justify-end mt-1">
                        <span class="text-xs opacity-75">
                          {{ formatTime(currentConversation.created_at) }}
                        </span>
                      </div>
                    </div>
                  </div>
                </div>

                <div v-if="currentConversation.initial_message && currentMessages.length > 0 && !isGroupConversation(currentConversation) && !isDirectConversation(currentConversation)" class="flex items-center my-4">
                  <div class="flex-1 border-t border-gray-200 dark:border-slate-600"></div>
                  <div class="px-3 text-xs text-gray-500 dark:text-gray-400 bg-gray-50 dark:bg-slate-900">
                    Conversation
                  </div>
                  <div class="flex-1 border-t border-gray-200 dark:border-slate-600"></div>
                </div>

                <div v-for="message in currentMessages" :key="message.id" class="flex"
                     :class="messageSentByViewer(message, currentConversation) ? 'justify-end' : 'justify-start'">
                  <div class="flex items-end gap-2 max-w-xs lg:max-w-md">
                    <UserAvatar
                      v-if="!messageSentByViewer(message, currentConversation) && (isGroupConversation(currentConversation) || isDirectConversation(currentConversation))"
                      :src="message.sender_avatar_url || getOtherTeam(currentConversation).avatar || ''"
                      :name="senderLabel(message, currentConversation)"
                      size="sm"
                    />
                    <div class="max-w-xs lg:max-w-md">
                    <div class="text-xs text-gray-500 dark:text-gray-400 mb-1 px-1"
                         :class="messageSentByViewer(message, currentConversation) ? 'text-right' : 'text-left'">
                      {{ senderLabel(message, currentConversation) }}
                    </div>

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
                      </div>
                    </div>
                    </div>
                  </div>
                </div>

                <div v-if="messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage || groupMessagesStore.sendingMessage || directMessagesStore.sendingMessage" class="flex justify-end">
                  <div class="px-4 py-2 bg-blue-400 text-white rounded-lg rounded-br-sm opacity-75">Sending...</div>
                </div>
              </div>

              <div class="border-t border-gray-200 dark:border-slate-700 bg-white dark:bg-slate-800">
                <div v-if="currentConversation && !getOtherTeam(currentConversation).active" class="p-4 bg-red-50 dark:bg-red-900/20 border-b border-red-200 dark:border-red-800">
                  <span class="text-sm font-medium text-red-800 dark:text-red-200">This team is no longer active. You cannot send new messages.</span>
                </div>

                <div v-if="isSupervisedConversation(currentConversation) && !currentConversation.can_send" class="p-4 bg-amber-50 dark:bg-amber-900/20">
                  <span class="text-sm text-amber-800 dark:text-amber-200">This is a read-only view of the player's messages.</span>
                </div>

                <div v-if="currentConversation && canSendInConversation(currentConversation) && !isTournamentConversation(currentConversation) && !isGroupConversation(currentConversation) && !isDirectConversation(currentConversation)" class="p-3 border-b border-gray-100 dark:border-slate-700">
                  <AvailabilityPicker
                    :team-ids="getConversationTeamIds(currentConversation)"
                    v-model="selectedDates"
                  />
                </div>

                <div v-if="currentConversation && canSendInConversation(currentConversation)" class="p-4">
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
                            :disabled="!newMessage.trim() || messagesStore.sendingMessage || tournamentMessagesStore.sendingMessage || groupMessagesStore.sendingMessage || directMessagesStore.sendingMessage"
                            class="px-4 py-2 bg-primary-600 hover:bg-primary-700 disabled:bg-gray-300 dark:disabled:bg-slate-600 text-white rounded-lg transition-colors duration-200 flex items-center justify-center min-w-[80px]">
                      Send
                    </button>
                  </div>

                  <div v-if="messagePreview && newMessage.trim() && !isDirectConversation(currentConversation) && !isGroupConversation(currentConversation) && !isTournamentConversation(currentConversation)" class="mt-2">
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

    <div v-if="showDirectModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="showDirectModal = false">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6 shadow-2xl">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Messages', onClick: () => { showDirectModal = false } }]"
          current="New message"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">New message</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
          {{ isPlayerSide
            ? 'Players and guardians can message the manager and linked users on this team.'
            : 'Team managers can message roster users and tournament directors. Directors can message team managers.' }}
        </p>
        <div class="max-h-64 overflow-y-auto mb-4 space-y-2">
          <button
            v-for="person in directMessagesStore.recipients"
            :key="person.user_id"
            type="button"
            class="w-full text-left border border-gray-200 dark:border-slate-600 rounded-lg px-3 py-2 hover:bg-gray-50 dark:hover:bg-slate-700"
            @click="startDirectWith(person.user_id)"
          >
            <div class="flex items-center gap-3">
              <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
              <div>
                <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ person.display_name }}</p>
                <p class="text-xs text-gray-500">{{ [person.role_label, person.team_name].filter(Boolean).join(', ') }}</p>
              </div>
            </div>
          </button>
          <p v-if="!directMessagesStore.recipients.length" class="text-sm text-gray-500">No one is available to message yet.</p>
        </div>
        <button type="button" class="btn btn-secondary w-full" @click="showDirectModal = false">Cancel</button>
      </div>
    </div>

    <div v-if="showGroupModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="showGroupModal = false">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6 shadow-2xl">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Messages', onClick: () => { showGroupModal = false } }]"
          current="New group"
          testid="modal-breadcrumbs"
        />
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">New group</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">Choose people from this team. The manager and linked roster accounts can be included.</p>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Group name</label>
        <input v-model="groupTitle" type="text" maxlength="120" class="input-field mb-4" placeholder="Parents and coaches" />
        <div class="max-h-48 overflow-y-auto mb-4 space-y-2">
          <label v-for="person in groupMessagesStore.people.filter(person => person.user_id !== authStore.user?.id)" :key="person.user_id" class="flex items-center gap-2 text-sm text-gray-800 dark:text-gray-100">
            <input type="checkbox" :value="person.user_id" v-model="selectedMemberIds" />
            <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
            {{ person.display_name }}, {{ person.role_label }}
          </label>
          <p v-if="groupMessagesStore.people.length <= 1" class="text-sm text-gray-500">Invite roster accounts first so they can join a group.</p>
        </div>
        <div class="flex space-x-3">
          <button type="button" class="btn btn-secondary flex-1" @click="showGroupModal = false">Cancel</button>
          <button type="button" class="btn btn-primary flex-1" :disabled="!groupTitle.trim() || selectedMemberIds.length === 0" @click="createGroup">Create</button>
        </div>
      </div>
    </div>

    <div v-if="showReportModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="showReportModal = false">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6 shadow-2xl">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Messages', onClick: () => { showReportModal = false } }]"
          current="Report"
          testid="modal-breadcrumbs"
        />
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
            {{ reporting ? 'Reporting...' : 'Submit report' }}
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

textarea {
  resize: none;
  overflow-y: hidden;
}
</style>
