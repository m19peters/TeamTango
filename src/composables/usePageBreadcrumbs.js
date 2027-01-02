import { computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { eventKindLabel } from '../utils/eventKind.js'

const PAGE_LABELS = {
  '/teams': 'Teams',
  '/tournaments': 'Tournaments',
  '/training': 'Training',
  '/training/discover': 'Discover',
  '/training/payments': 'Payments',
  '/payments': 'Payments',
  '/feed': 'Feed',
  '/rankings': 'Rankings',
  '/help': 'Help',
  '/profile': 'Profile',
  '/profile/stripe-return': 'Stripe',
  '/training/stripe-return': 'Stripe',
  '/messages': 'Messages',
  '/discovery': 'Discover',
  '/roster': 'Roster',
  '/calendar': 'Calendar',
  '/standings': 'Standings'
}

const ASSIGNMENT_PATHS = new Set(['/home', '/discovery', '/roster', '/calendar', '/standings', '/payments', '/training/payments'])

export function usePageBreadcrumbs() {
  const router = useRouter()
  const route = useRoute()
  const authStore = useAuthStore()
  const viewingAsTeamStore = useViewingAsTeamStore()

  const assignmentLabel = computed(() => {
    if (viewingAsTeamStore.selectedTrainingId) {
      return viewingAsTeamStore.selectedTraining?.name || 'Training'
    }
    if (viewingAsTeamStore.selectedTournamentId) {
      const tournament = viewingAsTeamStore.selectedTournament
      return tournament?.name || eventKindLabel(tournament)
    }
    return viewingAsTeamStore.selectedTeam?.name || 'Team'
  })

  const listCrumb = (label, to) => ({
    label,
    to,
    onClick: async () => {
      const failure = await router.push(to)
      if (!failure) viewingAsTeamStore.clearViewingAsTeam()
    }
  })

  const teamsCrumb = listCrumb('Teams', '/teams')
  const tournamentsCrumb = listCrumb('Tournaments', '/tournaments')
  const trainingCrumb = listCrumb('Training', '/training')

  const assignmentCrumbs = computed(() => [
    viewingAsTeamStore.selectedTrainingId
      ? trainingCrumb
      : viewingAsTeamStore.selectedTournamentId ? tournamentsCrumb : teamsCrumb,
    { label: assignmentLabel.value, to: '/home' }
  ])

  const homeCrumbs = computed(() => [
    authStore.isAuthenticated ? teamsCrumb : { label: 'Home', to: '/' }
  ])

  const currentPageLabel = computed(() => {
    if (route.path === '/home') return assignmentLabel.value
    return PAGE_LABELS[route.path] || 'Back'
  })

  const openProfile = () => {
    if (route.path === '/profile') return Promise.resolve()
    const teamId = viewingAsTeamStore.selectedTeamId
    const tournamentId = viewingAsTeamStore.selectedTournamentId
    const trainingId = viewingAsTeamStore.selectedTrainingId
    const origin = {
      path: route.path,
      fullPath: route.fullPath,
      teamId: tournamentId || trainingId ? null : teamId,
      tournamentId,
      trainingId,
      assignmentLabel: teamId || tournamentId || trainingId ? assignmentLabel.value : null
    }
    viewingAsTeamStore.clearViewingAsTeam()
    try { sessionStorage.setItem('profileOrigin', JSON.stringify(origin)) } catch { /* ignore quota */ }
    return router.push({ path: '/profile', state: { profileOrigin: origin } })
  }

  const profileCrumbs = () => {
    const stored = (() => {
      try { return JSON.parse(sessionStorage.getItem('profileOrigin') || 'null') } catch { return null }
    })()
    const historyOrigin = router.options.history.state?.profileOrigin || window.history.state?.profileOrigin
    const origin = historyOrigin || stored
    if (origin?.fullPath) {
      try { sessionStorage.setItem('profileOrigin', JSON.stringify(origin)) } catch { /* ignore quota */ }
    }
    const label = PAGE_LABELS[origin?.path] || (String(origin?.path || '').startsWith('/help') ? 'Help' : '')
    if (!origin || origin.path === '/profile') return [teamsCrumb]

    const returnTo = (to) => async () => {
      if (origin.trainingId) {
        viewingAsTeamStore.setViewingAsTraining(origin.trainingId)
      } else if (origin.tournamentId) {
        viewingAsTeamStore.setViewingAsTeam(null)
        viewingAsTeamStore.setViewingAsTournament(origin.tournamentId)
      } else if (origin.teamId) {
        viewingAsTeamStore.setViewingAsTeam(origin.teamId)
      }
      await router.push(to)
    }

    if (!ASSIGNMENT_PATHS.has(origin.path)) {
      return [{ label: label || 'Back', to: origin.fullPath, onClick: returnTo(origin.fullPath) }]
    }
    if (!origin.teamId && !origin.tournamentId && !origin.trainingId) return [teamsCrumb]
    const home = origin.path === '/home' ? origin.fullPath : '/home'
    const crumbs = [origin.trainingId ? trainingCrumb : origin.tournamentId ? tournamentsCrumb : teamsCrumb, { label: origin.assignmentLabel || 'Team', to: home, onClick: returnTo(home) }]
    if (origin.path !== '/home') crumbs.push({ label, to: origin.fullPath, onClick: returnTo(origin.fullPath) })
    return crumbs
  }

  const helpCrumbs = () => {
    const stored = (() => {
      try { return JSON.parse(sessionStorage.getItem('helpOrigin') || 'null') } catch { return null }
    })()
    const historyOrigin = router.options.history.state?.helpOrigin || window.history.state?.helpOrigin
    const origin = historyOrigin || stored
    if (origin?.fullPath) {
      try { sessionStorage.setItem('helpOrigin', JSON.stringify(origin)) } catch { /* ignore quota */ }
    }
    const label = PAGE_LABELS[origin?.path]
    const trainingHelp = String(route.params.slug || '').startsWith('training-')
    if (!origin || origin.path === '/help' || String(origin.path || '').startsWith('/help/') || (!label && origin.path !== '/home')) {
      return [trainingHelp ? trainingCrumb : teamsCrumb]
    }

    const returnTo = (to) => async () => {
      if (origin.trainingId) viewingAsTeamStore.setViewingAsTraining(origin.trainingId)
      else if (origin.tournamentId) {
        viewingAsTeamStore.setViewingAsTeam(null)
        viewingAsTeamStore.setViewingAsTournament(origin.tournamentId)
      } else if (origin.teamId) viewingAsTeamStore.setViewingAsTeam(origin.teamId)
      await router.push(to)
    }

    if (!ASSIGNMENT_PATHS.has(origin.path)) {
      return [{ label: label || origin.label || 'Back', to: origin.fullPath, onClick: returnTo(origin.fullPath) }]
    }
    if (!origin.teamId && !origin.tournamentId && !origin.trainingId) return [teamsCrumb]
    const home = origin.path === '/home' ? origin.fullPath : '/home'
    const crumbs = [
      origin.trainingId ? trainingCrumb : origin.tournamentId ? tournamentsCrumb : teamsCrumb,
      { label: origin.assignmentLabel || 'Team', to: home, onClick: returnTo(home) }
    ]
    if (origin.path !== '/home') crumbs.push({ label: label || origin.label, to: origin.fullPath, onClick: returnTo(origin.fullPath) })
    return crumbs
  }

  return { assignmentLabel, teamsCrumb, tournamentsCrumb, trainingCrumb, assignmentCrumbs, homeCrumbs, currentPageLabel, openProfile, profileCrumbs, helpCrumbs }
}
