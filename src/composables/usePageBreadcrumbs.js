import { computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { eventKindLabel } from '../utils/eventKind.js'

const PAGE_LABELS = {
  '/teams': 'Teams',
  '/tournaments': 'Tournaments',
  '/training': 'Training',
  '/feed': 'Feed',
  '/rankings': 'Rankings',
  '/profile': 'Profile',
  '/discovery': 'Discover',
  '/roster': 'Roster',
  '/calendar': 'Calendar',
  '/standings': 'Standings'
}

const ASSIGNMENT_PATHS = new Set(['/home', '/discovery', '/roster', '/calendar', '/standings'])

export function usePageBreadcrumbs() {
  const router = useRouter()
  const route = useRoute()
  const authStore = useAuthStore()
  const viewingAsTeamStore = useViewingAsTeamStore()

  const assignmentLabel = computed(() => {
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

  const assignmentCrumbs = computed(() => [
    viewingAsTeamStore.selectedTournamentId ? tournamentsCrumb : teamsCrumb,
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
    const origin = {
      path: route.path,
      fullPath: route.fullPath,
      teamId: tournamentId ? null : teamId,
      tournamentId,
      assignmentLabel: teamId || tournamentId ? assignmentLabel.value : null
    }
    viewingAsTeamStore.clearViewingAsTeam()
    return router.push({ path: '/profile', state: { profileOrigin: origin } })
  }

  const profileCrumbs = () => {
    const origin = router.options.history.state?.profileOrigin
    const label = PAGE_LABELS[origin?.path]
    if (!origin || origin.path === '/profile' || (!label && origin.path !== '/home')) return [teamsCrumb]

    const returnTo = (to) => async () => {
      if (origin.tournamentId) {
        viewingAsTeamStore.setViewingAsTeam(null)
        viewingAsTeamStore.setViewingAsTournament(origin.tournamentId)
      } else if (origin.teamId) {
        viewingAsTeamStore.setViewingAsTeam(origin.teamId)
      }
      await router.push(to)
    }

    if (!ASSIGNMENT_PATHS.has(origin.path)) {
      return [{ label, to: origin.fullPath, onClick: returnTo(origin.fullPath) }]
    }
    if (!origin.teamId && !origin.tournamentId) return [teamsCrumb]
    const home = origin.path === '/home' ? origin.fullPath : '/home'
    const crumbs = [origin.tournamentId ? tournamentsCrumb : teamsCrumb, { label: origin.assignmentLabel || 'Team', to: home, onClick: returnTo(home) }]
    if (origin.path !== '/home') crumbs.push({ label, to: origin.fullPath, onClick: returnTo(origin.fullPath) })
    return crumbs
  }

  return { assignmentLabel, teamsCrumb, tournamentsCrumb, assignmentCrumbs, homeCrumbs, currentPageLabel, openProfile, profileCrumbs }
}
