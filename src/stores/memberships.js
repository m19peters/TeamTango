import { useTeamMembershipStore } from './teamMembership.js'
import { useTournamentMembershipStore } from './tournamentMembership.js'

// For screens that need both the user's teams and tournaments.
export const loadMemberships = () => Promise.all([
  useTeamMembershipStore().load(),
  useTournamentMembershipStore().load()
])

export const ensureMemberships = () => Promise.all([
  useTeamMembershipStore(),
  useTournamentMembershipStore()
].map(store => (store.loaded ? null : store.load())))
