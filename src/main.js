import { createApp } from 'vue'
import { createPinia } from 'pinia'
import { createRouter, createWebHistory } from 'vue-router'
import App from './App.vue'
import './assets/main.css'

import HomeView from './views/HomeView.vue'
import LoginView from './views/LoginView.vue'
import TeamsView from './views/TeamsView.vue'
import TournamentsView from './views/TournamentsView.vue'
import TrainingView from './views/TrainingView.vue'
import TrainingPayView from './views/TrainingPayView.vue'
import TrainingStripeReturnView from './views/TrainingStripeReturnView.vue'
import TrainingPaymentsView from './views/TrainingPaymentsView.vue'
import AssignmentPaymentsView from './views/AssignmentPaymentsView.vue'
import TeamPayView from './views/TeamPayView.vue'
import TournamentPayView from './views/TournamentPayView.vue'
import HomeGate from './views/HomeGate.vue'
import TournamentHomeView from './views/TournamentHomeView.vue'
import TrainingHomeView from './views/TrainingHomeView.vue'
import ProfileView from './views/ProfileView.vue'
import CalendarGate from './views/CalendarGate.vue'
import StandingsView from './views/StandingsView.vue'
import DiscoveryGate from './views/DiscoveryGate.vue'
import RosterGate from './views/RosterGate.vue'
import FeedView from './views/FeedView.vue'
import RankingsView from './views/RankingsView.vue'
import HelpView from './views/HelpView.vue'
import InviteView from './views/InviteView.vue'
import OpponentInviteView from './views/OpponentInviteView.vue'
import MessageView from './views/MessageView.vue'

import { useAuthStore } from './stores/auth.js'
import { useTeamMembershipStore } from './stores/teamMembership.js'
import { useTournamentMembershipStore } from './stores/tournamentMembership.js'
import { ensureMemberships, loadMemberships } from './stores/memberships.js'
import { useViewingAsTeamStore } from './stores/viewingAsTeam.js'
import { useTournamentStore } from './stores/tournaments.js'
import { useTrainingStore } from './stores/trainings.js'
import { useTrainingMembershipStore } from './stores/trainingMembership.js'
import { sessionActionsPlugin, startSessionCheck } from './utils/session.js'
import { watchStaleSessionActions } from './stores/sessionCleanup.js'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'Home', component: HomeView },
    { path: '/login', name: 'Login', component: LoginView },
    { path: '/teams', name: 'Teams', component: TeamsView, meta: { requiresAuth: true } },
    { path: '/tournaments', name: 'Tournaments', component: TournamentsView, meta: { requiresAuth: true } },
    { path: '/training', name: 'Training', component: TrainingView, meta: { requiresAuth: true } },
    { path: '/training/discover', name: 'TrainingDiscover', component: DiscoveryGate, meta: { requiresAuth: true } },
    { path: '/training/pay/:token', name: 'TrainingPay', component: TrainingPayView, meta: { requiresAuth: true } },
    { path: '/training/stripe-return', name: 'TrainingStripeReturn', component: TrainingStripeReturnView, meta: { requiresAuth: true } },
    { path: '/profile/stripe-return', name: 'ProfileStripeReturn', component: TrainingStripeReturnView, meta: { requiresAuth: true } },
    { path: '/training/payments', name: 'TrainingPayments', component: TrainingPaymentsView, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/payments', name: 'AssignmentPayments', component: AssignmentPaymentsView, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/team/pay/:token', name: 'TeamPay', component: TeamPayView, meta: { requiresAuth: true } },
    { path: '/tournament/pay/:token', name: 'TournamentPay', component: TournamentPayView, meta: { requiresAuth: true } },
    { path: '/assignments', redirect: '/teams' },
    { path: '/feed', name: 'Feed', component: FeedView, meta: { requiresAuth: true } },
    { path: '/home', name: 'OpenHome', component: HomeGate, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/profile', name: 'Profile', component: ProfileView, meta: { requiresAuth: true } },
    { path: '/calendar', name: 'Calendar', component: CalendarGate, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/tournament-feed', redirect: '/home' },
    { path: '/standings', name: 'Standings', component: StandingsView, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/export', redirect: '/calendar', meta: { requiresAuth: true } },
    { path: '/discovery', name: 'Discovery', component: DiscoveryGate, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/roster', name: 'Roster', component: RosterGate, meta: { requiresAuth: true, needsSelection: true } },
    { path: '/rankings', name: 'Rankings', component: RankingsView, meta: { requiresAuth: true } },
    { path: '/help', name: 'Help', component: HelpView, meta: { requiresAuth: true } },
    { path: '/help/:slug', name: 'HelpArticle', component: HelpView, meta: { requiresAuth: true } },
    { path: '/invite/:token', name: 'Invite', component: InviteView },
    { path: '/opponent-invite/:token', name: 'OpponentInvite', component: OpponentInviteView },
    { path: '/messages', name: 'Messages', component: MessageView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId', name: 'TournamentLink', component: TournamentHomeView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/home', name: 'TournamentHomeLink', component: TournamentHomeView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/standings', name: 'TournamentStandingsLink', component: StandingsView, meta: { requiresAuth: true } },
    { path: '/tournaments/:tournamentId/calendar', name: 'TournamentCalendarLink', component: CalendarGate, meta: { requiresAuth: true } },
    { path: '/trainings/:trainingId', name: 'TrainingLink', component: TrainingHomeView, meta: { requiresAuth: true } },
    { path: '/dashboard', redirect: '/teams', meta: { requiresAuth: true } },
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
    next('/teams')
    return
  }

  if (authStore.isAuthenticated && to.path === '/') {
    next('/teams')
    return
  }

  // Signed-in users can open Rankings to follow teams.
  if (to.path === '/rankings') {
    next()
    return
  }

  const trainingLink = to.path.match(/^\/trainings\/([0-9a-fA-F-]{36})$/)
  if (trainingLink) {
    if (!authStore.isAuthenticated) {
      next(`/login?redirect=${encodeURIComponent(to.fullPath)}`)
      return
    }
    const viewingAsTeamStore = useViewingAsTeamStore()
    const trainingStore = useTrainingStore()
    await ensureMemberships()
    const loaded = isCurrent() ? await trainingStore.loadTraining(trainingLink[1]) : null
    if (!isCurrent()) {
      next(authStore.isAuthenticated ? '/training' : '/')
      return
    }
    if (!loaded.data) {
      next('/training')
      return
    }
    viewingAsTeamStore.setViewingAsTeam(null)
    viewingAsTeamStore.setViewingAsTraining(loaded.data.id)
    next('/home')
    return
  }

  const tournamentLink = to.path.match(/^\/tournaments\/([0-9a-fA-F-]{36})(?:\/(home|standings|calendar))?$/)
  if (tournamentLink) {
    if (!authStore.isAuthenticated) {
      next(`/login?redirect=${encodeURIComponent(to.fullPath)}`)
      return
    }
    const viewingAsTeamStore = useViewingAsTeamStore()
    const tournamentStore = useTournamentStore()
    await ensureMemberships()
    const loaded = isCurrent() ? await tournamentStore.loadTournament(tournamentLink[1]) : null
    if (!isCurrent()) {
      next(authStore.isAuthenticated ? '/tournaments' : '/')
      return
    }
    if (!loaded.data) {
      next('/tournaments')
      return
    }
    viewingAsTeamStore.setViewingAsTeam(null)
    viewingAsTeamStore.setViewingAsTournament(loaded.data.id)
    const page = tournamentLink[2] || 'home'
    next(page === 'standings' ? '/standings' : page === 'calendar' ? '/calendar' : '/home')
    return
  }

  if (to.meta.needsSelection) {
    const viewingAsTeamStore = useViewingAsTeamStore()
    const teamMembership = useTeamMembershipStore()
    const tournamentMembership = useTournamentMembershipStore()
    const trainingMembership = useTrainingMembershipStore()
    const tournamentStore = useTournamentStore()
    const trainingStore = useTrainingStore()
    if (to.name === 'Discovery') {
      viewingAsTeamStore.restoreSavedSelection()
    }
    await ensureMemberships()
    if (isCurrent() && !viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTrainingId) {
      viewingAsTeamStore.initializeViewingAsTeam()
    }
    if (isCurrent() && viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTournament) {
      await tournamentStore.loadTournament(viewingAsTeamStore.selectedTournamentId)
    }
    if (isCurrent() && viewingAsTeamStore.selectedTrainingId && !viewingAsTeamStore.selectedTraining) {
      await trainingStore.loadTraining(viewingAsTeamStore.selectedTrainingId)
    }
    if (!isCurrent()) {
      next(authStore.isAuthenticated ? '/teams' : '/')
      return
    }
    if (!viewingAsTeamStore.selectedTeamId && !viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTrainingId) {
      next(to.name === 'Standings' ? '/tournaments' : '/teams')
      return
    }
    if (to.name === 'Discovery' && viewingAsTeamStore.currentKind === 'team' && (
      teamMembership.isPlayerSide
      || viewingAsTeamStore.selectedTeam?.listing_status === 'unofficial'
    )) {
      next('/home')
      return
    }
    if (to.name === 'Discovery' && viewingAsTeamStore.currentKind === 'tournament' && (tournamentMembership.isPlayerSide || !tournamentMembership.isTournamentStaff)) {
      next('/home')
      return
    }
    if (to.name === 'Discovery' && viewingAsTeamStore.currentKind === 'training' && trainingMembership.isStaff) {
      next('/home')
      return
    }
    if (to.name === 'Roster' && viewingAsTeamStore.currentKind === 'tournament') {
      next('/home')
      return
    }
    if (to.name === 'Roster' && viewingAsTeamStore.currentKind === 'training' && !trainingMembership.isStaff) {
      next('/home')
      return
    }
    if (to.name === 'Standings' && viewingAsTeamStore.currentKind !== 'tournament') {
      next('/home')
      return
    }
    if (to.name === 'TrainingPayments' || to.name === 'AssignmentPayments') {
      await loadMemberships()
    }
    if (to.name === 'TrainingPayments' && (viewingAsTeamStore.currentKind !== 'training' || (!trainingMembership.isStaff && !trainingMembership.isPlayerSide))) {
      next(viewingAsTeamStore.currentKind === 'training' ? '/home' : '/training')
      return
    }
    if (to.name === 'AssignmentPayments') {
      if (viewingAsTeamStore.currentKind === 'team' && (teamMembership.isStaff || teamMembership.isPlayerSide)) {
        next()
        return
      }
      if (viewingAsTeamStore.currentKind === 'tournament') {
        if (tournamentMembership.isPlayerSide || (!tournamentMembership.isTournamentStaff && !tournamentMembership.isStaff)) {
          next('/home')
          return
        }
        next()
        return
      }
      next(viewingAsTeamStore.currentKind === 'training' ? '/training/payments' : '/home')
      return
    }
  }

  next()
})

app.use(router)
app.mount('#app')
