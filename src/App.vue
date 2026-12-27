<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from './stores/auth.js'
import { useThemeStore } from './stores/theme.js'
import { useNotificationStore } from './stores/notifications.js'
import { useTeamStore } from './stores/teams.js'
import { useInteractionsStore } from './stores/interactions.js'
import { useDashboardStore } from './stores/dashboard.js'
import { useViewingAsTeamStore } from './stores/viewingAsTeam.js'
import { useTournamentStore } from './stores/tournaments.js'
import { useProfileStore } from './stores/profile.js'
import { useRosterStore } from './stores/roster.js'
import { useAssignmentStore } from './stores/assignments.js'
import { useFollowStore } from './stores/follows.js'
import { useInboxNotificationStore } from './stores/inboxNotifications.js'
import { useFeedStore } from './stores/feeds.js'
import NotificationRail from './components/NotificationRail.vue'
import Toast from './components/Toast.vue'
import UserAvatar from './components/UserAvatar.vue'
import BrandLogo from './components/BrandLogo.vue'

const authStore = useAuthStore()
const themeStore = useThemeStore()
const notificationStore = useNotificationStore()
const teamStore = useTeamStore()
const interactionsStore = useInteractionsStore()
const dashboardStore = useDashboardStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const tournamentStore = useTournamentStore()
const profileStore = useProfileStore()
const rosterStore = useRosterStore()
const assignmentStore = useAssignmentStore()
const followStore = useFollowStore()
const inboxStore = useInboxNotificationStore()
const feedStore = useFeedStore()
const router = useRouter()
const route = useRoute()

const menuOpen = ref(false)
const railOpen = ref(false)
const showLogoutConfirmation = ref(false)


const assignmentTitle = computed(() => {
  if (viewingAsTeamStore.selectedTournament) return viewingAsTeamStore.selectedTournament.name
  if (viewingAsTeamStore.selectedTeam) {
    const team = viewingAsTeamStore.selectedTeam
    return team.season ? `${team.name}, ${team.season}` : team.name
  }
  return 'TeamTango'
})

const assignmentLogo = computed(() => viewingAsTeamStore.selectedTeam?.logo_url || null)

const assignmentNav = computed(() => {
  if (!assignmentStore.assignmentOpen) return []
  if (assignmentStore.currentKind === 'tournament') {
    return [
      { to: '/home', label: 'Home' },
      { to: '/discovery', label: 'Discover' }
    ]
  }
  const items = [{ to: '/home', label: 'Home' }]
  if (assignmentStore.isStaff && viewingAsTeamStore.selectedTeam?.listing_status !== 'unofficial') {
    items.push({ to: '/discovery', label: 'Discover' })
  }
  items.push({ to: '/roster', label: 'Roster' }, { to: '/calendar', label: 'Calendar' })
  return items
})

const siteNav = [
  { to: '/assignments', label: 'Assignments' },
  { to: '/feed', label: 'Feed' },
  { to: '/rankings', label: 'Rankings' },
  { to: '/profile', label: 'Profile' }
]

const homeUnread = computed(() => {
  if (assignmentStore.currentKind === 'tournament') {
    return feedStore.assignmentUnread('tournament', viewingAsTeamStore.selectedTournamentId)
  }
  return feedStore.assignmentUnread('team', viewingAsTeamStore.selectedTeamId)
})

const clearAssignmentAndGo = (path) => {
  viewingAsTeamStore.setViewingAsTeam(null)
  viewingAsTeamStore.setViewingAsTournament(null)
  menuOpen.value = false
  router.push(path)
}

const confirmLogout = async () => {
  showLogoutConfirmation.value = false
  const result = await authStore.signOut()
  if (!result.error) {
    notificationStore.info('Signed Out', 'You have been successfully signed out.')
    router.push('/')
  }
}

watch(() => authStore.isAuthenticated, async (isAuthenticated) => {
  if (isAuthenticated) {
    await profileStore.loadProfile()
    await rosterStore.claimPendingInvites()
    await assignmentStore.loadAll()
    await followStore.loadFollows()
    await inboxStore.loadNotifications()
    inboxStore.subscribe()
    await feedStore.loadUnread()
    await themeStore.initializeTheme()
    viewingAsTeamStore.initializeViewingAsTeam()
    interactionsStore.initialize()
    dashboardStore.initialize()
  } else {
    rosterStore.clearRoster()
    profileStore.clearProfile()
    assignmentStore.clear()
    followStore.clear()
    inboxStore.clear()
    feedStore.clear()
    interactionsStore.clearInteractions()
    dashboardStore.clearDashboard()
    viewingAsTeamStore.clearViewingAsTeam()
    await themeStore.setTheme('system')
  }
}, { immediate: false })

watch(() => teamStore.userTeams, () => viewingAsTeamStore.validateSelection(), { deep: true })
watch(() => rosterStore.rosterTeams, () => viewingAsTeamStore.validateSelection(), { deep: true })
watch(() => tournamentStore.tournaments, () => viewingAsTeamStore.validateSelection(), { deep: true })

onMounted(async () => {
  authStore.initialize()
  await themeStore.initializeTheme()
})

onUnmounted(() => {
  inboxStore.unsubscribe()
})
</script>

<template>
  <div id="app" class="min-h-screen bg-gray-50 dark:bg-slate-900 transition-colors duration-300">
    <div v-if="authStore.loading" class="flex items-center justify-center min-h-screen">
      <div class="text-center space-y-4">
        <div class="animate-spin rounded-full h-12 w-12 border-b-2 border-primary-600 mx-auto"></div>
        <p class="text-gray-600 dark:text-gray-400">Loading TeamTango...</p>
      </div>
    </div>

    <div v-else>
      <header v-if="authStore.isAuthenticated" class="fixed top-0 left-0 right-0 bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 z-50 md:left-64">
        <div class="flex items-center justify-between h-16 px-4">
          <button type="button" class="p-2 md:hidden" aria-label="Open menu" @click="menuOpen = true">
            <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100 mb-1"></span>
            <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100 mb-1"></span>
            <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100"></span>
          </button>
          <div class="flex items-center gap-3 min-w-0">
            <img v-if="assignmentLogo" :src="assignmentLogo" alt="" class="w-9 h-9 rounded-full object-cover" />
            <BrandLogo v-else class="h-9 w-14" />
            <p class="font-semibold text-gray-900 dark:text-gray-100 truncate">{{ assignmentStore.assignmentOpen ? assignmentTitle : 'TeamTango' }}</p>
          </div>
          <button type="button" class="relative" aria-label="Open notifications" @click="railOpen = true">
            <UserAvatar :src="profileStore.profile?.avatar_url" :name="profileStore.displayName" size="sm" />
            <span v-if="inboxStore.unreadCount" class="absolute -top-1 -right-1 min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4">
              {{ inboxStore.unreadCount > 99 ? '99+' : inboxStore.unreadCount }}
            </span>
          </button>
        </div>
      </header>

      <aside v-if="authStore.isAuthenticated" class="hidden md:flex fixed inset-y-0 left-0 w-64 bg-white dark:bg-slate-800 border-r border-gray-200 dark:border-slate-700 z-40 flex-col">
        <div class="h-16 flex items-center gap-3 px-4 border-b border-gray-200 dark:border-slate-700">
          <BrandLogo class="h-10 w-16" />
          <span class="font-semibold">TeamTango</span>
        </div>
        <nav class="p-3 space-y-1">
          <button v-for="item in siteNav" :key="item.to" type="button" class="w-full text-left px-3 py-2 rounded-lg text-sm flex items-center justify-between" :class="route.path === item.to ? 'bg-primary-50 text-primary-700' : 'text-gray-700 dark:text-gray-200'" @click="clearAssignmentAndGo(item.to)">
            <span>{{ item.label }}</span>
            <span v-if="item.to === '/feed' && feedStore.forYouUnread" class="min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4 text-center">{{ feedStore.forYouUnread > 99 ? '99+' : feedStore.forYouUnread }}</span>
          </button>
        </nav>
        <div v-if="assignmentStore.assignmentOpen" class="px-3 pt-2 border-t border-gray-200 dark:border-slate-700">
          <p class="px-3 py-2 text-xs text-gray-500">{{ assignmentTitle }}</p>
          <router-link v-for="item in assignmentNav" :key="item.to" :to="item.to" class="flex items-center justify-between px-3 py-2 rounded-lg text-sm" :class="route.path === item.to ? 'bg-primary-50 text-primary-700' : 'text-gray-700 dark:text-gray-200'">
            <span>{{ item.label }}</span>
            <span v-if="item.to === '/home' && homeUnread" class="min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4 text-center">{{ homeUnread > 99 ? '99+' : homeUnread }}</span>
          </router-link>
        </div>
      </aside>

      <div v-if="menuOpen" class="fixed inset-0 z-[60] md:hidden">
        <div class="absolute inset-0 bg-black/40" @click="menuOpen = false"></div>
        <div class="absolute inset-y-0 left-0 w-80 bg-white dark:bg-slate-800 p-4 space-y-2">
          <button v-for="item in siteNav" :key="item.to" type="button" class="w-full text-left px-3 py-3 rounded-lg text-sm font-medium flex items-center justify-between" @click="clearAssignmentAndGo(item.to)">
            <span>{{ item.label }}</span>
            <span v-if="item.to === '/feed' && feedStore.forYouUnread" class="min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4 text-center">{{ feedStore.forYouUnread > 99 ? '99+' : feedStore.forYouUnread }}</span>
          </button>
          <button type="button" class="w-full text-left px-3 py-3 rounded-lg text-sm" @click="showLogoutConfirmation = true; menuOpen = false">Sign out</button>
          <p class="px-3 pt-6 text-xs text-gray-500">{{ authStore.userEmail }}</p>
        </div>
      </div>

      <main :class="authStore.isAuthenticated ? (assignmentStore.assignmentOpen ? 'pt-16 md:pl-64 pb-28 md:pb-0' : 'pt-16 md:pl-64') : ''">
        <router-view />
      </main>

      <nav v-if="authStore.isAuthenticated && assignmentStore.assignmentOpen" class="fixed bottom-0 left-0 right-0 bg-white dark:bg-slate-800 border-t border-gray-200 dark:border-slate-700 md:hidden z-50">
        <div class="grid h-16" :style="{ gridTemplateColumns: `repeat(${assignmentNav.length}, minmax(0, 1fr))` }">
          <router-link v-for="item in assignmentNav" :key="item.to" :to="item.to" class="nav-link" :class="route.path === item.to ? 'nav-link-active' : 'nav-link-inactive'">
            <span>{{ item.label }}</span>
            <span v-if="item.to === '/home' && homeUnread > 0" class="text-[10px] text-red-600">{{ homeUnread }}</span>
          </router-link>
        </div>
      </nav>
    </div>

    <div v-if="showLogoutConfirmation" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-sm w-full p-6">
        <h3 class="text-lg font-medium mb-4">Sign out?</h3>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="showLogoutConfirmation = false">Cancel</button>
          <button type="button" class="btn flex-1 bg-red-600 text-white" @click="confirmLogout">Log Out</button>
        </div>
      </div>
    </div>

    <NotificationRail :open="railOpen" @close="railOpen = false" />

    <Toast />
  </div>
</template>
