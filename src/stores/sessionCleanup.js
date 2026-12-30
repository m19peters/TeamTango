import { supabase } from '../config/supabase.js'
import { sessionGeneration, setStaleActionHandler } from '../utils/session.js'
import { useAuthStore } from './auth.js'
import { useTeamMembershipStore } from './teamMembership.js'
import { useTournamentMembershipStore } from './tournamentMembership.js'
import { useDashboardStore } from './dashboard.js'
import { useFeedStore } from './feeds.js'
import { useFollowStore } from './follows.js'
import { useInboxNotificationStore } from './inboxNotifications.js'
import { useInteractionsStore } from './interactions.js'
import { useProfileStore } from './profile.js'
import { useRankingsStore } from './rankings.js'
import { useRosterStore } from './roster.js'
import { useScheduleStore } from './schedule.js'
import { useTeamStore } from './teams.js'
import { useTournamentManageStore } from './tournamentManage.js'
import { useTournamentStore } from './tournaments.js'
import { useTrainingStore } from './trainings.js'
import { useTrainingMembershipStore } from './trainingMembership.js'
import { useTrainingManageStore } from './trainingManage.js'
import { useViewingAsTeamStore } from './viewingAsTeam.js'

// Clears the data each store holds for the signed-in user.
const SESSION_RESETS = {
  dashboard: store => store.clearDashboard(),
  directMessages: store => store.clear(),
  feeds: store => store.clear(),
  follows: store => store.clear(),
  groupMessages: store => store.clear(),
  inboxNotifications: store => store.clear(),
  interactions: store => store.clearInteractions(),
  messages: store => store.clearMessages(),
  profile: store => store.clearProfile(),
  rankings: store => { store.ownRanking = null },
  roster: store => store.clearRoster(),
  schedule: store => store.clear(),
  teamMembership: store => store.clear(),
  teams: store => store.clearTeams(),
  tournamentMembership: store => store.clear(),
  tournamentManage: store => store.clear(),
  tournamentMessages: store => store.clear(),
  tournaments: store => store.clear(),
  trainings: store => store.clear(),
  trainingMembership: store => store.clear(),
  trainingManage: store => store.clear(),
  viewingAsTeam: store => store.clearViewingAsTeam()
}

const SESSION_STORES = [
  useInboxNotificationStore,
  useViewingAsTeamStore,
  useRosterStore,
  useProfileStore,
  useTeamMembershipStore,
  useTournamentMembershipStore,
  useTeamStore,
  useTournamentStore,
  useFollowStore,
  useFeedStore,
  useInteractionsStore,
  useDashboardStore,
  useScheduleStore,
  useTournamentManageStore,
  useTrainingStore,
  useTrainingMembershipStore,
  useTrainingManageStore,
  useRankingsStore
]

let clearedGeneration = -1

export const clearSessionStores = () => {
  clearedGeneration = sessionGeneration()
  for (const useStore of SESSION_STORES) {
    const store = useStore()
    SESSION_RESETS[store.$id](store)
  }
  useRankingsStore().unsubscribeFromRankingUpdates()
  for (const channel of supabase.getChannels()) {
    supabase.removeChannel(channel)
  }
}

// Public pages keep using the feed store after sign out, so late results only drop private data.
const LATE_RESETS = {
  ...SESSION_RESETS,
  feeds: store => store.clearPrivate()
}

export const watchStaleSessionActions = () => {
  setStaleActionHandler((store) => {
    if (useAuthStore().isAuthenticated || clearedGeneration !== sessionGeneration()) return
    LATE_RESETS[store.$id]?.(store)
  })
}
