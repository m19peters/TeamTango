import { createApp } from 'vue'
import { createPinia } from 'pinia'
import { createRouter, createWebHistory } from 'vue-router'
import App from './App.vue'
import './assets/main.css'

import HomeView from './views/HomeView.vue'
import LoginView from './views/LoginView.vue'
import AssignmentsView from './views/AssignmentsView.vue'
import AssignmentHomeView from './views/AssignmentHomeView.vue'
import ProfileView from './views/ProfileView.vue'
import CalendarGate from './views/CalendarGate.vue'
import StandingsView from './views/StandingsView.vue'
import DiscoveryView from './views/DiscoveryView.vue'
import RosterView from './views/RosterView.vue'
import FeedView from './views/FeedView.vue'
import RankingsView from './views/RankingsView.vue'
import InviteView from './views/InviteView.vue'
import OpponentInviteView from './views/OpponentInviteView.vue'

import { useAuthStore } from './stores/auth.js'
import { useAssignmentStore } from './stores/assignments.js'
import { useViewingAsTeamStore } from './stores/viewingAsTeam.js'
import { useTournamentStore } from './stores/tournaments.js'
import { sessionActionsPlugin, startSessionCheck } from './utils/session.js'
import { watchStaleSessionActions } from './stores/sessionCleanup.js'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'Home', component: HomeView },
    { path: '/login', name: 'Login', component: LoginView },
    { path: '/assignments', name: 'Assignments', component: AssignmentsView, meta: { requiresAuth: true } },
    { path: '/feed', name: 'Feed', component: FeedView, meta: { requiresAuth: true } },
    { path: '/home', name: 'AssignmentHome', component: AssignmentHomeView, meta: { requiresAuth: true, needsAssignment: true } },
    { path: '/profile', name: 'Profile', component: ProfileView, meta: { requiresAuth: true } },
    { path: '/teams', redirect: '/assignments' },
    { path: '/calendar', name: 'Calendar', component: CalendarGate, meta: { requiresAuth: true, needsAssignment: true } },
    { path: '/tournament-feed', redirect: '/home' },
    { path: '/standings', name: 'Standings', component: StandingsView, meta: { requiresAuth: true, needsAssignment: true } },
    { path: '/export', redirect: '/calendar', meta: { requiresAuth: true } },
    { path: '/discovery', name: 'Discovery', component: DiscoveryView, meta: { requiresAuth: true, needsAssignment: true } },
    { path: '/roster', name: 'Roster', component: RosterView, meta: { requiresAuth: true, needsAssignment: true } },
    { path: '/rankings', name: 'Rankings', component: RankingsView, meta: { requiresAuth: true } },
    { path: '/invite/:token', name: 'Invite', component: InviteView },
    { path: '/opponent-invite/:token', name: 'OpponentInvite', component: OpponentInviteView },
    { path: '/messages', redirect: '/feed', meta: { requiresAuth: true } },
    { path: '/tournaments', redirect: '/assignments', meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId', name: 'TournamentLink', component: AssignmentHomeView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/home', name: 'TournamentHomeLink', component: AssignmentHomeView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/standings', name: 'TournamentStandingsLink', component: StandingsView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/calendar', name: 'TournamentCalendarLink', component: CalendarGate, meta: { requiresAuth: true } },
    { path: '/dashboard', redirect: '/assignments', meta: { requiresAuth: true } },
    { path: '/requests', redirect: '/feed', meta: { requiresAuth: true } },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ]
})

const app = createApp(App)
const pinia = createPinia()
pinia.use(sessionActionsPlugin)
watchStaleSessionActions()
app.use(pinia)

const authStore = useAuthStore()
authStore.initialize()

router.beforeEach(async (to, from, next) => {
  await authStore.waitUntilReady()
  const isCurrent = startSessionCheck()

  if (authStore.passwordRecovery && to.path !== '/login') {
    next('/login?mode=reset')
    return
  }

  if (to.meta.requiresAuth && !authStore.isAuthenticated) {
    next(`/login?redirect=${encodeURIComponent(to.fullPath)}`)
    return
  }

  if (authStore.isAuthenticated && (to.path === '/' || to.path === '/login') && to.path !== '/login') {
    next('/assignments')
    return
  }

  if (authStore.isAuthenticated && to.path === '/') {
    next('/assignments')
    return
  }

  // Signed-in users can open Rankings to follow teams.
  if (to.path === '/rankings') {
    next()
    return
  }

  const tournamentLink = to.path.match(/^\/tournaments\/([0-9a-fA-F-]{36})(?:\/(home|standings|calendar))?$/)
  if (tournamentLink) {
    if (!authStore.isAuthenticated) {
      next(`/login?redirect=${encodeURIComponent(to.fullPath)}`)
      return
    }
    const viewingAsTeamStore = useViewingAsTeamStore()
    const assignmentStore = useAssignmentStore()
    const tournamentStore = useTournamentStore()
    if (!assignmentStore.roles.length) await assignmentStore.loadAll()
    const loaded = isCurrent() ? await tournamentStore.loadTournament(tournamentLink[1]) : null
    if (!isCurrent()) {
      next(authStore.isAuthenticated ? '/assignments' : '/')
      return
    }
    if (!loaded.data) {
      next('/assignments')
      return
    }
    viewingAsTeamStore.setViewingAsTeam(null)
    viewingAsTeamStore.setViewingAsTournament(loaded.data.id)
    const page = tournamentLink[2] || 'home'
    next(page === 'standings' ? '/standings' : page === 'calendar' ? '/calendar' : '/home')
    return
  }

  if (to.meta.needsAssignment) {
    const viewingAsTeamStore = useViewingAsTeamStore()
    const assignmentStore = useAssignmentStore()
    const tournamentStore = useTournamentStore()
    if (to.name === 'Discovery') {
      viewingAsTeamStore.restoreSavedSelection()
    }
    if (!assignmentStore.roles.length) await assignmentStore.loadAll()
    if (isCurrent() && !viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.selectedTournamentId) {
      viewingAsTeamStore.initializeViewingAsTeam()
    }
    if (isCurrent() && viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTournament) {
      await tournamentStore.loadTournament(viewingAsTeamStore.selectedTournamentId)
    }
    if (!isCurrent()) {
      next(authStore.isAuthenticated ? '/assignments' : '/')
      return
    }
    if (!viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.selectedTournamentId) {
      next('/assignments')
      return
    }
    if (to.name === 'Discovery' && assignmentStore.isPlayerSide) {
      next('/home')
      return
    }
    if (to.name === 'Discovery' && assignmentStore.currentKind === 'tournament' && viewingAsTeamStore.selectedTournament?.event_kind !== 'training' && !assignmentStore.isTournamentStaff) {
      next('/home')
      return
    }
    if (to.name === 'Roster' && assignmentStore.currentKind === 'tournament') {
      next('/home')
      return
    }
    if (to.name === 'Standings' && assignmentStore.currentKind !== 'tournament') {
      next('/home')
      return
    }
    if (to.name === 'Calendar' && assignmentStore.currentKind === 'tournament' && viewingAsTeamStore.selectedTournament?.event_kind === 'training') {
      next('/home')
      return
    }
  }

  next()
})

app.use(router)
app.mount('#app')
