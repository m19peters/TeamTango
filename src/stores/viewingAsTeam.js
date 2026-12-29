import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { useTeamStore } from './teams.js'
import { useTournamentStore } from './tournaments.js'
import { useProfileStore } from './profile.js'
import { useRosterStore } from './roster.js'

export const useViewingAsTeamStore = defineStore('viewingAsTeam', () => {
  const selectedTeamId = ref(null)
  const selectedTournamentId = ref(null)

  const teamStore = useTeamStore()
  const tournamentStore = useTournamentStore()
  const profileStore = useProfileStore()
  const rosterStore = useRosterStore()

  const contextTeams = computed(() => {
    const byId = {}
    for (const team of [...teamStore.userTeams, ...rosterStore.rosterTeams]) {
      byId[team.id] = team
    }
    return Object.values(byId)
  })

  const selectedTeam = computed(() => {
    if (!selectedTeamId.value) return null
    return contextTeams.value.find(team => team.id === selectedTeamId.value)
      || teamStore.userTeams.find(team => team.id === selectedTeamId.value)
      || rosterStore.rosterTeams.find(team => team.id === selectedTeamId.value)
      || null
  })

  const selectedTournament = computed(() => {
    if (!selectedTournamentId.value) return null
    return tournamentStore.tournaments.find(tournament => tournament.id === selectedTournamentId.value)
      || (tournamentStore.viewedTournament?.id === selectedTournamentId.value ? tournamentStore.viewedTournament : null)
  })

  const currentKind = computed(() => {
    if (selectedTournamentId.value) return 'tournament'
    if (selectedTeamId.value) return 'team'
    return null
  })

  const isOpen = computed(() => Boolean(currentKind.value))

  const discoveringAsTournament = computed(() => Boolean(selectedTournamentId.value))

  const hasMultipleTeams = computed(() => {
    return contextTeams.value.length > 1
  })

  const availableTeams = computed(() => {
    return contextTeams.value.filter(team => team.status === 'Active' || team.active !== false)
  })

  const availableTournaments = computed(() => tournamentStore.tournaments)

  const hasDiscoverChoices = computed(() => {
    return availableTeams.value.length + availableTournaments.value.length > 1
  })

  const setViewingAsTeam = (teamId) => {
    selectedTeamId.value = teamId
    selectedTournamentId.value = null
    localStorage.removeItem('viewingAsTournament')
    if (teamId) {
      localStorage.setItem('viewingAsTeam', teamId)
    } else {
      localStorage.removeItem('viewingAsTeam')
    }
  }

  const setViewingAsTournament = (tournamentId) => {
    selectedTournamentId.value = tournamentId
    if (tournamentId) {
      localStorage.setItem('viewingAsTournament', tournamentId)
    } else {
      localStorage.removeItem('viewingAsTournament')
    }
  }

  const restoreSavedSelection = () => {
    const savedTeam = localStorage.getItem('viewingAsTeam')
    const savedTournament = localStorage.getItem('viewingAsTournament')
    if (savedTournament) {
      selectedTournamentId.value = savedTournament
      selectedTeamId.value = null
      return
    }
    if (savedTeam) {
      selectedTeamId.value = savedTeam
      selectedTournamentId.value = null
    }
  }

  const initializeViewingAsTeam = () => {
    const teams = contextTeams.value
    const savedTeam = localStorage.getItem('viewingAsTeam')
    if (savedTeam && teams.some(team => team.id === savedTeam)) {
      selectedTeamId.value = savedTeam
    } else {
      selectedTeamId.value = null
      localStorage.removeItem('viewingAsTeam')
    }

    const savedTournament = localStorage.getItem('viewingAsTournament')
    if (savedTournament) {
      selectedTournamentId.value = savedTournament
    } else {
      selectedTournamentId.value = null
      localStorage.removeItem('viewingAsTournament')
    }
  }

  const clearViewingAsTeam = () => {
    selectedTeamId.value = null
    selectedTournamentId.value = null
    localStorage.removeItem('viewingAsTeam')
    localStorage.removeItem('viewingAsTournament')
  }

  const validateSelection = () => {
    const teams = contextTeams.value
    if (
      selectedTeamId.value
      && teams.length
      && !teams.some(team => team.id === selectedTeamId.value)
      && !teamStore.userTeams.some(team => team.id === selectedTeamId.value)
    ) {
      initializeViewingAsTeam()
    }

    if (
      selectedTournamentId.value
      && tournamentStore.tournaments.length
      && !tournamentStore.tournaments.some(tournament => tournament.id === selectedTournamentId.value)
      && tournamentStore.viewedTournament
      && tournamentStore.viewedTournament.id !== selectedTournamentId.value
    ) {
      setViewingAsTournament(null)
    }
  }

  return {
    selectedTeamId,
    selectedTournamentId,
    selectedTeam,
    selectedTournament,
    currentKind,
    isOpen,
    discoveringAsTournament,
    hasMultipleTeams,
    hasDiscoverChoices,
    availableTeams,
    availableTournaments,
    contextTeams,
    setViewingAsTeam,
    setViewingAsTournament,
    initializeViewingAsTeam,
    restoreSavedSelection,
    clearViewingAsTeam,
    validateSelection
  }
})
