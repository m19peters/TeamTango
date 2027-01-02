<script setup>
import { computed, nextTick, onMounted, onUnmounted, provide, ref, watch } from 'vue'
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
import { useTeamMembershipStore } from './stores/teamMembership.js'
import { useTournamentMembershipStore } from './stores/tournamentMembership.js'
import { useTrainingMembershipStore } from './stores/trainingMembership.js'
import { useTrainingStore } from './stores/trainings.js'
import { loadMemberships } from './stores/memberships.js'
import { useFollowStore } from './stores/follows.js'
import { useInboxNotificationStore } from './stores/inboxNotifications.js'
import { useFeedStore } from './stores/feeds.js'
import NotificationRail from './components/NotificationRail.vue'
import Toast from './components/Toast.vue'
import UserAvatar from './components/UserAvatar.vue'
import BrandLogo from './components/BrandLogo.vue'
import SiteNav from './components/SiteNav.vue'
import ConfirmDialog from './components/ConfirmDialog.vue'
import { usePageBreadcrumbs } from './composables/usePageBreadcrumbs.js'
import { clearSessionStores } from './stores/sessionCleanup.js'
import { startSessionCheck, waitForStaleActions } from './utils/session.js'
import homeIconDark from './assets/bottom-nav-icons/home.png'
import discoverIconDark from './assets/bottom-nav-icons/discover.png'
import rosterIconDark from './assets/bottom-nav-icons/roster.png'
import calendarIconDark from './assets/bottom-nav-icons/calendar.png'
import paymentsIconDark from './assets/bottom-nav-icons/payments.png'
import homeIconLight from './assets/bottom-nav-icons/home-light.png'
import discoverIconLight from './assets/bottom-nav-icons/discover-light.png'
import rosterIconLight from './assets/bottom-nav-icons/roster-light.png'
import calendarIconLight from './assets/bottom-nav-icons/calendar-light.png'
import paymentsIconLight from './assets/bottom-nav-icons/payments-light.png'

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
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const trainingMembership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const followStore = useFollowStore()
const inboxStore = useInboxNotificationStore()
const feedStore = useFeedStore()
const router = useRouter()
const route = useRoute()
const { currentPageLabel, openProfile } = usePageBreadcrumbs()

const menuOpen = ref(false)
const railOpen = ref(false)
const showLogoutConfirmation = ref(false)
const endingSession = ref(false)
const shellBusy = computed(() => authStore.loading || authStore.signingOut || endingSession.value)


const assignmentTitle = computed(() => {
  if (viewingAsTeamStore.selectedTraining) return viewingAsTeamStore.selectedTraining.name
  if (viewingAsTeamStore.selectedTournament) return viewingAsTeamStore.selectedTournament.name
  if (viewingAsTeamStore.selectedTeam) {
    const team = viewingAsTeamStore.selectedTeam
    return team.season ? `${team.name}, ${team.season}` : team.name
  }
  return 'TeamTango'
})

const assignmentLogo = computed(() => viewingAsTeamStore.selectedTraining?.logo_url || viewingAsTeamStore.selectedTeam?.logo_url || null)
const mainEl = ref(null)

const assignmentNav = computed(() => {
  if (!viewingAsTeamStore.isOpen) return []
  if (viewingAsTeamStore.currentKind === 'training') {
    if (trainingMembership.isStaff) {
      const items = [
        { to: '/home', label: 'Home', icon: 'home' },
        { to: '/calendar', label: 'Calendar', icon: 'calendar' },
        { to: '/roster', label: 'Roster', icon: 'roster' }
      ]
      if (trainingMembership.isStaff) {
        items.push({ to: '/training/payments', label: 'Payments', icon: 'payments' })
      }
      return items
    }
    const items = [
      { to: '/home', label: 'Registrations', icon: 'home' },
      { to: '/calendar', label: 'Calendar', icon: 'calendar' },
      { to: '/discovery', label: 'Discover', icon: 'discover' }
    ]
    if (trainingMembership.isPlayerSide) {
      items.push({ to: '/training/payments', label: 'Payments', icon: 'payments' })
    }
    return items
  }
  if (viewingAsTeamStore.currentKind === 'tournament') {
    const items = [
      { to: '/home', label: 'Home', icon: 'home' },
      { to: '/standings', label: 'Standings', icon: 'roster' },
      { to: '/calendar', label: 'Calendar', icon: 'calendar' }
    ]
    if (tournamentMembership.isTournamentStaff) {
      items.push({ to: '/discovery', label: 'Discover', icon: 'discover' })
    }
    if (!tournamentMembership.isPlayerSide && (tournamentMembership.isTournamentStaff || tournamentMembership.isStaff)) {
      items.push({ to: '/payments', label: 'Payments', icon: 'payments' })
    }
    return items
  }
  const items = [{ to: '/home', label: 'Home', icon: 'home' }]
  if (teamMembership.isStaff && viewingAsTeamStore.selectedTeam?.listing_status !== 'unofficial') {
    items.push({ to: '/discovery', label: 'Discover', icon: 'discover' })
  }
  items.push({ to: '/roster', label: 'Roster', icon: 'roster' }, { to: '/calendar', label: 'Calendar', icon: 'calendar' })
  if (teamMembership.isStaff || teamMembership.isPlayerSide) {
    items.push({ to: '/payments', label: 'Payments', icon: 'payments' })
  }
  return items
})

const bottomNavIcons = computed(() => themeStore.isDark
  ? { home: homeIconDark, discover: discoverIconDark, roster: rosterIconDark, calendar: calendarIconDark, payments: paymentsIconDark }
  : { home: homeIconLight, discover: discoverIconLight, roster: rosterIconLight, calendar: calendarIconLight, payments: paymentsIconLight }
)

const homeUnread = computed(() => {
  if (viewingAsTeamStore.currentKind === 'training') {
    return feedStore.assignmentUnread('training', viewingAsTeamStore.selectedTrainingId)
  }
  if (viewingAsTeamStore.currentKind === 'tournament') {
    return feedStore.assignmentUnread('tournament', viewingAsTeamStore.selectedTournamentId)
  }
  return feedStore.assignmentUnread('team', viewingAsTeamStore.selectedTeamId)
})

const pageLabelForHelp = () => {
  if (route.path === '/home') return assignmentTitle.value
  if (route.path.startsWith('/help')) return 'Help'
  return currentPageLabel.value
}

const clearAssignmentAndGo = (path) => {
  menuOpen.value = false
  if (path === '/help' || path.startsWith('/help/')) {
    const alreadyOnHelp = route.path === '/help' || route.path.startsWith('/help/')
    const storedOrigin = (() => {
      try { return JSON.parse(sessionStorage.getItem('helpOrigin') || 'null') } catch { return null }
    })()
    const helpOrigin = alreadyOnHelp && storedOrigin?.fullPath
      ? storedOrigin
      : {
          path: route.path,
          fullPath: route.fullPath,
          label: pageLabelForHelp(),
          teamId: viewingAsTeamStore.selectedTournamentId || viewingAsTeamStore.selectedTrainingId ? null : viewingAsTeamStore.selectedTeamId,
          tournamentId: viewingAsTeamStore.selectedTournamentId,
          trainingId: viewingAsTeamStore.selectedTrainingId,
          assignmentLabel: viewingAsTeamStore.isOpen ? assignmentTitle.value : null
        }
    try { sessionStorage.setItem('helpOrigin', JSON.stringify(helpOrigin)) } catch { /* ignore quota */ }
    router.push({
      path,
      state: { helpOrigin }
    })
    return
  }
  viewingAsTeamStore.clearViewingAsTeam()
  router.push(path)
}

let announceSignOut = false

const signOutOfApp = async () => {
  showLogoutConfirmation.value = false
  railOpen.value = false
  if (authStore.signingOut) return
  announceSignOut = true
  const result = await authStore.signOut()
  if (result.error) {
    announceSignOut = false
    notificationStore.error('Could not sign out', result.error.message || 'Please try again.')
  }
}

const requestSignOut = () => {
  showLogoutConfirmation.value = true
}

provide('signOutOfApp', signOutOfApp)
provide('requestSignOut', requestSignOut)

const goToProfile = () => {
  railOpen.value = false
  openProfile()
}

watch(() => authStore.isAuthenticated, async (isAuthenticated) => {
  const isCurrent = startSessionCheck()
  if (isAuthenticated) {
    endingSession.value = false
    const steps = [
      () => waitForStaleActions(),
      () => profileStore.loadProfile(),
      () => rosterStore.claimPendingInvites(),
      () => loadMemberships(),
      () => followStore.loadFollows(),
      () => inboxStore.loadNotifications(),
      () => inboxStore.subscribe(),
      () => feedStore.loadUnread(),
      () => themeStore.initializeTheme()
    ]
    for (const step of steps) {
      await step()
      if (!isCurrent()) return
    }
    viewingAsTeamStore.initializeViewingAsTeam()
    interactionsStore.initialize()
    dashboardStore.initialize()
  } else {
    endingSession.value = true
    railOpen.value = false
    menuOpen.value = false
    showLogoutConfirmation.value = false
    inboxStore.unsubscribe()
    // Let the signed-in page unmount before its data is cleared.
    await nextTick()
    if (!isCurrent()) return
    clearSessionStores()
    notificationStore.clearAll()
    await themeStore.setTheme('system')
    if (route.meta.requiresAuth) await router.replace('/')
    if (!isCurrent()) return
    endingSession.value = false
    if (announceSignOut) {
      announceSignOut = false
      notificationStore.info('Signed Out', 'You have been successfully signed out.', { afterSignOut: true })
    }
  }
}, { immediate: false })

watch(() => route.fullPath, async () => {
  if (!shellBusy.value && !authStore.isAuthenticated && route.meta.requiresAuth) router.replace('/')
  await nextTick()
  if (mainEl.value) mainEl.value.scrollTop = 0
})

watch(() => teamStore.userTeams, () => viewingAsTeamStore.validateSelection(), { deep: true })
watch(() => rosterStore.rosterTeams, () => viewingAsTeamStore.validateSelection(), { deep: true })
watch(() => tournamentStore.tournaments, () => viewingAsTeamStore.validateSelection(), { deep: true })
watch(() => trainingStore.trainings, () => viewingAsTeamStore.validateSelection(), { deep: true })

const syncSignedInShell = () => {
  const locked = authStore.isAuthenticated && !shellBusy.value
  document.documentElement.classList.toggle('signed-in-shell', locked)
  document.body.classList.toggle('signed-in-shell', locked)
  if (locked) window.scrollTo(0, 0)
}

watch([() => authStore.isAuthenticated, shellBusy], syncSignedInShell, { immediate: true })

onMounted(async () => {
  authStore.initialize()
  await themeStore.initializeTheme()
  syncSignedInShell()
})

onUnmounted(() => {
  inboxStore.unsubscribe()
  document.documentElement.classList.remove('signed-in-shell')
  document.body.classList.remove('signed-in-shell')
})
</script>

<template>
  <div
    id="app"
    class="bg-gray-50 dark:bg-slate-900 transition-colors duration-300"
    :class="authStore.isAuthenticated && !shellBusy ? 'h-[100dvh] min-h-0 overflow-hidden flex flex-col pl-[env(safe-area-inset-left,0px)] pr-[env(safe-area-inset-right,0px)]' : 'min-h-screen'"
  >
    <div v-if="shellBusy" class="flex items-center justify-center min-h-screen">
      <div class="text-center space-y-4">
        <div class="animate-spin rounded-full h-12 w-12 border-b-2 border-primary-600 mx-auto"></div>
        <p class="text-gray-600 dark:text-gray-400">{{ authStore.loading ? 'Loading TeamTango...' : 'Signing out...' }}</p>
      </div>
    </div>

    <div v-else-if="authStore.isAuthenticated" class="flex flex-1 min-h-0">
      <aside class="hidden md:flex w-64 shrink-0 bg-white dark:bg-slate-800 border-r border-gray-200 dark:border-slate-700 flex-col">
        <div class="h-16 flex items-center gap-3 px-4 border-b border-gray-200 dark:border-slate-700">
          <BrandLogo class="h-10 w-16" />
          <span class="font-semibold">TeamTango</span>
        </div>
        <SiteNav class="p-3 overflow-y-auto" data-testid="desktop-nav" @navigate="clearAssignmentAndGo" />
        <div v-if="viewingAsTeamStore.isOpen" class="px-3 pt-2 border-t border-gray-200 dark:border-slate-700">
          <p class="px-3 py-2 text-xs text-gray-500 truncate">{{ assignmentTitle }}</p>
          <router-link v-for="item in assignmentNav" :key="item.to" :to="item.to" class="flex items-center justify-between px-3 py-2 rounded-lg text-sm" :class="route.path === item.to ? 'bg-primary-50 text-primary-700 dark:bg-primary-900/50 dark:text-primary-200' : 'text-gray-700 dark:text-gray-200'">
            <span>{{ item.label }}</span>
            <span v-if="item.to === '/home' && homeUnread" class="min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4 text-center">{{ homeUnread > 99 ? '99+' : homeUnread }}</span>
          </router-link>
        </div>
      </aside>

      <div class="grid flex-1 min-w-0 min-h-0 grid-rows-[auto_minmax(0,1fr)_auto] overflow-hidden">
        <header class="shrink-0 bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 overflow-hidden pt-[env(safe-area-inset-top,0px)]">
          <div class="flex items-center justify-between h-16 px-4 gap-3">
            <button type="button" class="p-2 md:hidden shrink-0" aria-label="Open menu" @click="menuOpen = true">
              <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100 mb-1"></span>
              <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100 mb-1"></span>
              <span class="block w-5 h-0.5 bg-gray-800 dark:bg-gray-100"></span>
            </button>
            <div class="flex items-center gap-3 min-w-0 flex-1">
              <img v-if="assignmentLogo" :src="assignmentLogo" alt="" class="w-9 h-9 rounded-full object-cover shrink-0" />
              <BrandLogo v-else class="h-9 w-14 shrink-0" />
              <p class="font-semibold text-gray-900 dark:text-gray-100 truncate min-w-0">{{ viewingAsTeamStore.isOpen ? assignmentTitle : 'TeamTango' }}</p>
            </div>
            <button type="button" class="relative shrink-0" aria-label="Open notifications" @click="railOpen = true">
              <UserAvatar :src="profileStore.profile?.avatar_url" :name="profileStore.displayName" size="sm" />
              <span v-if="inboxStore.unreadCount" class="absolute -top-1 -right-1 min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] leading-4">
                {{ inboxStore.unreadCount > 99 ? '99+' : inboxStore.unreadCount }}
              </span>
            </button>
          </div>
        </header>

        <main ref="mainEl" class="min-h-0 overflow-y-auto overflow-x-hidden overscroll-y-contain pb-3 md:pb-0">
          <router-view />
        </main>

        <nav v-if="viewingAsTeamStore.isOpen" class="relative z-10 shrink-0 bg-white dark:bg-slate-800 border-t border-gray-200 dark:border-slate-700 pb-[env(safe-area-inset-bottom,0px)] md:hidden">
          <div class="grid h-[4.75rem]" :style="{ gridTemplateColumns: `repeat(${assignmentNav.length}, minmax(0, 1fr))` }">
            <router-link v-for="item in assignmentNav" :key="item.to" :to="item.to" class="nav-link !py-1 !px-0.5 gap-0.5 justify-center min-w-0 overflow-hidden" :class="route.path === item.to ? 'nav-link-active' : 'nav-link-inactive'">
              <img :src="bottomNavIcons[item.icon]" alt="" class="w-auto object-contain shrink-0" :class="assignmentNav.length > 4 ? 'h-6 max-w-[1.75rem]' : 'h-9 max-w-[3.5rem]'" />
              <span class="flex items-center justify-center gap-1 max-w-full min-w-0">
                <span class="truncate max-w-full" :class="assignmentNav.length > 4 ? 'text-[10px] leading-none' : ''">{{ item.label }}</span>
                <span v-if="item.to === '/home' && homeUnread > 0" class="text-[10px] text-red-600">{{ homeUnread }}</span>
              </span>
            </router-link>
          </div>
        </nav>
      </div>

      <div v-if="menuOpen" class="fixed inset-0 z-[60] md:hidden">
        <div class="absolute inset-0 bg-black/40" @click="menuOpen = false"></div>
        <div class="absolute inset-y-0 left-0 w-80 max-w-[85vw] bg-white dark:bg-slate-800 p-4 pt-[max(1rem,env(safe-area-inset-top,0px))] overflow-y-auto">
          <SiteNav touch data-testid="phone-nav" @navigate="clearAssignmentAndGo" />
        </div>
      </div>
    </div>

    <div v-else>
      <main>
        <router-view v-if="!route.meta.requiresAuth" />
      </main>
    </div>

    <ConfirmDialog
      v-if="showLogoutConfirmation"
      title="Sign out?"
      confirm-label="Log Out"
      busy-label="Signing out..."
      danger
      :parents="route.path === '/profile'
        ? [{ label: 'Profile', onClick: () => { showLogoutConfirmation = false } }]
        : [
          { label: currentPageLabel, onClick: () => { showLogoutConfirmation = false; railOpen = false } },
          { label: 'Notifications', onClick: () => { showLogoutConfirmation = false; railOpen = true } }
        ]"
      current="Sign out"
      confirm-testid="confirm-sign-out"
      @cancel="showLogoutConfirmation = false"
      @confirm="signOutOfApp"
    />

    <NotificationRail
      :open="railOpen && authStore.isAuthenticated && !shellBusy"
      @close="railOpen = false"
      @profile="goToProfile"
      @sign-out="showLogoutConfirmation = true"
    />

    <Toast />
  </div>
</template>
