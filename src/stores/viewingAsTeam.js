import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { useTeamStore } from './teams.js'
import { useTournamentStore } from './tournaments.js'
import { useTrainingStore } from './trainings.js'
import { useProfileStore } from './profile.js'
import { useRosterStore } from './roster.js'

export const useViewingAsTeamStore = defineStore('viewingAsTeam', () => {
  const selectedTeamId = ref(null)
  const selectedTournamentId = ref(null)
  const selectedTrainingId = ref(null)

  const teamStore = useTeamStore()
  const tournamentStore = useTournamentStore()
  const trainingStore = useTrainingStore()
  const profileStore = useProfileStore()
  const rosterStore = useRosterStore()

  const contextTeams = computed(() => {
    const byId = {}
    for (const team of [...rosterStore.rosterTeams, ...teamStore.userTeams]) {
      byId[team.id] = team
    }
    return Object.values(byId)
  })

  const selectedTeam = computed(() => {
    if (!selectedTeamId.value) return null
    return teamStore.userTeams.find(team => team.id === selectedTeamId.value)
      || contextTeams.value.find(team => team.id === selectedTeamId.value)
      || rosterStore.rosterTeams.find(team => team.id === selectedTeamId.value)
      || null
  })

  const selectedTournament = computed(() => {
    if (!selectedTournamentId.value) return null
    return tournamentStore.tournaments.find(tournament => tournament.id === selectedTournamentId.value)
      || (tournamentStore.viewedTournament?.id === selectedTournamentId.value ? tournamentStore.viewedTournament : null)
  })

  const selectedTraining = computed(() => {
    if (!selectedTrainingId.value) return null
    return trainingStore.trainings.find(training => training.id === selectedTrainingId.value)
      || (trainingStore.viewedTraining?.id === selectedTrainingId.value ? trainingStore.viewedTraining : null)
  })

  const currentKind = computed(() => {
    if (selectedTrainingId.value) return 'training'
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
    selectedTrainingId.value = null
    localStorage.removeItem('viewingAsTournament')
    localStorage.removeItem('viewingAsTraining')
    if (teamId) {
      localStorage.setItem('viewingAsTeam', teamId)
    } else {
      localStorage.removeItem('viewingAsTeam')
    }
  }

  const setViewingAsTournament = (tournamentId) => {
    selectedTournamentId.value = tournamentId
    if (tournamentId) {
      selectedTeamId.value = null
      selectedTrainingId.value = null
      localStorage.removeItem('viewingAsTeam')
      localStorage.removeItem('viewingAsTraining')
      localStorage.setItem('viewingAsTournament', tournamentId)
    } else {
      localStorage.removeItem('viewingAsTournament')
    }
  }

  const setViewingAsTraining = (trainingId) => {
    selectedTrainingId.value = trainingId
    if (trainingId) {
      selectedTeamId.value = null
      selectedTournamentId.value = null
      localStorage.removeItem('viewingAsTeam')
      localStorage.removeItem('viewingAsTournament')
      localStorage.setItem('viewingAsTraining', trainingId)
    } else {
      localStorage.removeItem('viewingAsTraining')
    }
  }

  const restoreSavedSelection = () => {
    const savedTeam = localStorage.getItem('viewingAsTeam')
    const savedTraining = localStorage.getItem('viewingAsTraining')
    if (savedTraining) {
      selectedTrainingId.value = savedTraining
      selectedTeamId.value = null
      selectedTournamentId.value = null
      return
    }
    const savedTournament = localStorage.getItem('viewingAsTournament')
    if (savedTournament) {
      selectedTournamentId.value = savedTournament
      selectedTeamId.value = null
      selectedTrainingId.value = null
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
    if (savedTeam && (!teams.length || teams.some(team => team.id === savedTeam))) {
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

    const savedTraining = localStorage.getItem('viewingAsTraining')
    if (savedTraining) {
      selectedTrainingId.value = savedTraining
      selectedTeamId.value = null
      selectedTournamentId.value = null
    } else {
      selectedTrainingId.value = null
      localStorage.removeItem('viewingAsTraining')
    }
  }

  const clearViewingAsTeam = () => {
    selectedTeamId.value = null
    selectedTournamentId.value = null
    selectedTrainingId.value = null
    localStorage.removeItem('viewingAsTeam')
    localStorage.removeItem('viewingAsTournament')
    localStorage.removeItem('viewingAsTraining')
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

    if (
      selectedTrainingId.value
      && trainingStore.trainings.length
      && !trainingStore.trainings.some(training => training.id === selectedTrainingId.value)
      && trainingStore.viewedTraining
      && trainingStore.viewedTraining.id !== selectedTrainingId.value
    ) {
      setViewingAsTraining(null)
    }
  }

  return {
    selectedTeamId,
    selectedTournamentId,
    selectedTrainingId,
    selectedTeam,
    selectedTournament,
    selectedTraining,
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
    setViewingAsTraining,
    initializeViewingAsTeam,
    restoreSavedSelection,
    clearViewingAsTeam,
    validateSelection
  }
})
