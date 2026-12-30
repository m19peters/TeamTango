import { useTeamMembershipStore } from './teamMembership.js'
import { useTournamentMembershipStore } from './tournamentMembership.js'
import { useTrainingMembershipStore } from './trainingMembership.js'

// For screens that need the user's teams, tournaments, and trainings.
export const loadMemberships = () => Promise.all([
  useTeamMembershipStore().load(),
  useTournamentMembershipStore().load(),
  useTrainingMembershipStore().load()
])

export const ensureMemberships = () => Promise.all([
  useTeamMembershipStore(),
  useTournamentMembershipStore(),
  useTrainingMembershipStore()
].map(store => (store.loaded ? null : store.load())))
