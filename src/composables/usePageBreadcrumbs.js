import { computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { eventKindLabel } from '../utils/eventKind.js'

const PAGE_LABELS = {
  '/assignments': 'Teams',
  '/feed': 'Feed',
  '/rankings': 'Rankings',
  '/profile': 'Profile',
  '/discovery': 'Discover',
  '/roster': 'Roster',
  '/calendar': 'Calendar',
  '/tournament-feed': 'Feed',
  '/standings': 'Standings'
}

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

  const goToTeams = async () => {
    const failure = await router.push('/assignments')
    if (!failure) viewingAsTeamStore.clearViewingAsTeam()
  }

  const teamsCrumb = { label: 'Teams', to: '/assignments', onClick: goToTeams }

  const assignmentCrumbs = computed(() => [
    teamsCrumb,
    { label: assignmentLabel.value, to: '/home' }
  ])

  const homeCrumbs = computed(() => [
    authStore.isAuthenticated ? teamsCrumb : { label: 'Home', to: '/' }
  ])

  const currentPageLabel = computed(() => {
    if (route.path === '/home') return assignmentLabel.value
    return PAGE_LABELS[route.path] || 'Back'
  })

  return { assignmentLabel, teamsCrumb, assignmentCrumbs, homeCrumbs, currentPageLabel }
}
