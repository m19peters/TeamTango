import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { useTeamStore } from './teams.js'
import { useTournamentStore } from './tournaments.js'

export const useViewingAsTeamStore = defineStore('viewingAsTeam', () => {
  const selectedTeamId = ref(null)
  const selectedTournamentId = ref(null)

  const teamStore = useTeamStore()
  const tournamentStore = useTournamentStore()

  const selectedTeam = computed(() => {
    if (!selectedTeamId.value) return null
    return teamStore.userTeams.find(team => team.id === selectedTeamId.value)
  })

  const selectedTournament = computed(() => {
    if (!selectedTournamentId.value) return null
    return tournamentStore.tournaments.find(tournament => tournament.id === selectedTournamentId.value) || null
  })

  const discoveringAsTournament = computed(() => Boolean(selectedTournament.value))

  const hasMultipleTeams = computed(() => {
    return teamStore.userTeams.length > 1
  })

  const availableTeams = computed(() => {
    return teamStore.userTeams.filter(team => team.status === 'Active')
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

  const initializeViewingAsTeam = () => {
    const savedTeam = localStorage.getItem('viewingAsTeam')
    if (savedTeam && teamStore.userTeams.some(team => team.id === savedTeam)) {
      selectedTeamId.value = savedTeam
    } else {
      const firstActiveTeam = teamStore.userTeams.find(team => team.status === 'Active')
      selectedTeamId.value = firstActiveTeam?.id || null
    }

    const savedTournament = localStorage.getItem('viewingAsTournament')
    if (savedTournament && tournamentStore.tournaments.some(tournament => tournament.id === savedTournament)) {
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
    if (selectedTeamId.value && !teamStore.userTeams.some(team => team.id === selectedTeamId.value)) {
      initializeViewingAsTeam()
    } else if (!selectedTeamId.value && teamStore.userTeams.length > 0) {
      initializeViewingAsTeam()
    }

    if (selectedTournamentId.value && !tournamentStore.tournaments.some(tournament => tournament.id === selectedTournamentId.value)) {
      setViewingAsTournament(null)
    }
  }

  return {
    selectedTeamId,
    selectedTournamentId,
    selectedTeam,
    selectedTournament,
    discoveringAsTournament,
    hasMultipleTeams,
    hasDiscoverChoices,
    availableTeams,
    availableTournaments,
    setViewingAsTeam,
    setViewingAsTournament,
    initializeViewingAsTeam,
    clearViewingAsTeam,
    validateSelection
  }
})
