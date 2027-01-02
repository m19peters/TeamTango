<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900">
    <!-- Header -->
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3 md:py-4">
        <Breadcrumbs class="mb-1 md:mb-2" :parents="assignmentCrumbs" current="Discover" />
        <div class="flex items-center justify-between gap-4">
          <h1 class="min-w-0 truncate text-2xl font-bold text-gray-900 dark:text-gray-100">Discover</h1>
          <button
            type="button"
            @click="showAdvancedFilters = !showAdvancedFilters"
            :aria-expanded="showAdvancedFilters"
            class="btn btn-secondary shrink-0 inline-flex items-center justify-center"
          >
            <svg class="w-4 h-4 mr-2" fill="none" viewBox="0 0 24 24" stroke="currentColor" aria-hidden="true">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 6V4m0 2a2 2 0 100 4m0-4a2 2 0 110 4m-6 8a2 2 0 100-4m0 4a2 2 0 100 4m0-4v2m0-6V4m6 6v10m6-2a2 2 0 100-4m0 4a2 2 0 100 4m0-4v2m0-6V4" />
            </svg>
            Filters
          </button>
        </div>
      </div>
    </div>

    <!-- Advanced Filters Panel -->
    <div v-if="showAdvancedFilters" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
        <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Filters</h3>
        <div class="grid grid-cols-1 md:grid-cols-4 gap-4">
          <!-- Age Group -->
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Age group</label>
            <select v-model="advancedFilters.ageGroup" @change="loadTeams" class="input-field">
              <option value="">{{ tournamentAges.length ? 'Tournament ages' : 'All ages' }}</option>
              <option v-for="ageGroup in discoverAgeGroups" :key="ageGroup" :value="ageGroup">{{ ageGroup }}</option>
            </select>
          </div>

          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="discover-gender">Gender</label>
            <select id="discover-gender" v-model="advancedFilters.gender" @change="loadTeams" class="input-field" data-testid="discover-gender">
              <option value="">All genders</option>
              <option value="boys">boys</option>
              <option value="girls">girls</option>
            </select>
          </div>

          <!-- Skill Level -->
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Level</label>
            <select v-model="advancedFilters.skillLevel" @change="loadTeams" class="input-field">
              <option value="">{{ tournamentLevels.length ? 'Tournament levels' : 'All levels' }}</option>
              <option v-for="level in discoverLevels" :key="level" :value="level">{{ level }}</option>
            </select>
          </div>

          <!-- Proximity -->
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Distance</label>
            <select v-model="advancedFilters.distance" @change="loadTeams" class="input-field">
              <option value="">Any distance</option>
              <option value="10">Within 10 miles</option>
              <option value="25">Within 25 miles</option>
              <option value="50">Within 50 miles</option>
              <option value="100">Within 100 miles</option>
            </select>
          </div>

          <!-- Availability -->
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Can host or travel</label>
            <select v-model="advancedFilters.availability" @change="loadTeams" class="input-field">
              <option value="">Any</option>
              <option value="host">Can host</option>
              <option value="travel">Can travel</option>
              <option value="both">Can host and travel</option>
            </select>
          </div>

          <!-- Interaction Filter -->
          <div v-if="!viewingAsTeamStore.discoveringAsTournament">
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Interactions</label>
            <select v-model="advancedFilters.interactionFilter" @change="loadTeams" class="input-field">
              <option value="">All teams</option>
              <option value="followed">Teams I follow</option>
              <option value="no_interaction">Not following yet</option>
            </select>
          </div>

          <!-- Team Name Search -->
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Team name</label>
            <input v-model="advancedFilters.teamName" 
                   @input="debouncedLoadTeams"
                   placeholder="Search team names..."
                   class="input-field">
          </div>
        </div>
      </div>
    </div>

    <!-- Main Content -->
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
      <div v-if="loading" class="text-center py-16">
        <p class="text-gray-600 dark:text-gray-400">Loading teams...</p>
      </div>

      <div v-else-if="teams.length === 0" class="text-center py-16">
        <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-2">No teams found</h3>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ emptySearchMessage }}</p>
      </div>

      <div v-else class="bg-white dark:bg-slate-800 border border-gray-200 dark:border-slate-700 rounded-xl overflow-hidden">
        <div :class="rowGrid" class="hidden xl:grid gap-3 px-4 py-2 text-xs text-gray-500 dark:text-gray-400 border-b border-gray-200 dark:border-slate-700">
          <span class="min-w-0 truncate">Team</span>
          <span>Age</span>
          <span>Gender</span>
          <span>Level</span>
          <span class="min-w-0 truncate">Place</span>
          <span>Distance</span>
          <span>{{ viewingAsTeamStore.discoveringAsTournament ? 'Availability' : 'Open date' }}</span>
          <span></span>
        </div>
        <div
          v-for="team in teams"
          :key="`${team.kind || 'team'}-${team.id}`"
          class="border-b border-gray-100 dark:border-slate-700 last:border-b-0 px-4 py-3"
          data-testid="discover-row"
        >
          <div :class="rowGrid" class="hidden xl:grid gap-3 items-center">
            <div class="flex items-center gap-3 min-w-0 overflow-hidden">
              <div class="w-10 h-10 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
                <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover">
                <span v-else>{{ team.name.charAt(0).toUpperCase() }}</span>
              </div>
              <div class="min-w-0 overflow-hidden">
                <p class="font-medium text-gray-900 dark:text-gray-100 break-words" :title="team.name">{{ team.name }}</p>
                <p v-if="team.kind === 'tournament'" class="text-xs text-gray-500">Tournament</p>
              </div>
            </div>
            <p class="text-sm text-gray-700 dark:text-gray-200" :class="team.scheduleStatus ? 'break-words' : 'whitespace-nowrap'">{{ team.age_group || '—' }}</p>
            <p class="text-sm text-gray-700 dark:text-gray-200 whitespace-nowrap">{{ genderLabel(team.gender) || '—' }}</p>
            <p class="text-sm text-gray-700 dark:text-gray-200" :class="team.scheduleStatus ? 'break-words' : 'whitespace-nowrap'">{{ team.skill_level || '—' }}</p>
            <p class="min-w-0 text-sm text-gray-700 dark:text-gray-200 truncate" :title="placeLabel(team)">{{ placeLabel(team) }}</p>
            <p class="text-sm text-gray-700 dark:text-gray-200 whitespace-nowrap">{{ distanceLabel(team) }}</p>
            <div v-if="team.scheduleStatus" class="min-w-0" data-testid="discover-schedule">
              <p class="text-sm" :class="scheduleTone(team)">{{ scheduleLabel(team) }}</p>
              <p v-if="team.availableDates?.length" class="text-xs text-gray-500 dark:text-gray-400">{{ availabilityDateLabel(team) }}</p>
            </div>
            <p v-else class="text-sm text-gray-700 dark:text-gray-200 whitespace-nowrap">{{ openDateLabel(team) }}</p>
            <div class="flex items-center justify-end gap-2 shrink-0 whitespace-nowrap">
              <FollowButton :kind="team.kind === 'tournament' ? 'tournament' : 'team'" :target-id="team.id" />
              <button
                v-if="getMessageButtonStatus(team)"
                type="button"
                class="btn btn-secondary text-sm"
                @click="handleMessageButton(team)"
              >
                {{ team.kind === 'tournament' ? 'Inquire' : 'Post to staff' }}
              </button>
            </div>
          </div>

          <div class="xl:hidden space-y-2">
            <div class="flex items-start gap-3 min-w-0">
              <div class="w-10 h-10 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
                <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover">
                <span v-else>{{ team.name.charAt(0).toUpperCase() }}</span>
              </div>
              <div class="min-w-0 overflow-hidden">
                <p class="font-medium text-gray-900 dark:text-gray-100 break-words">{{ team.name }}</p>
                <p v-if="team.kind === 'tournament'" class="text-xs text-gray-500">Tournament</p>
                <p class="text-sm text-gray-600 dark:text-gray-300 break-words">{{ [team.age_group || team.sport?.name, genderLabel(team.gender)].filter(Boolean).join(' · ') }}</p>
                <p class="text-sm text-gray-600 dark:text-gray-300 break-words">{{ team.skill_level }}</p>
                <p class="text-sm text-gray-600 dark:text-gray-300 break-words">{{ placeLabel(team) }}</p>
                <p class="text-sm text-gray-600 dark:text-gray-300">{{ distanceLabel(team) }}</p>
                <p v-if="team.scheduleStatus" class="text-sm break-words" :class="scheduleTone(team)" data-testid="discover-schedule">
                  {{ scheduleLabel(team) }}<span v-if="team.availableDates?.length" class="text-gray-600 dark:text-gray-300"> · {{ availabilityDateLabel(team) }}</span>
                </p>
                <p v-else class="text-sm text-gray-600 dark:text-gray-300">{{ openDateLabel(team) }}</p>
              </div>
            </div>
            <div class="flex flex-wrap gap-2">
              <FollowButton :kind="team.kind === 'tournament' ? 'tournament' : 'team'" :target-id="team.id" />
              <button
                v-if="getMessageButtonStatus(team)"
                type="button"
                class="btn btn-secondary text-sm"
                @click="handleMessageButton(team)"
              >
                {{ team.kind === 'tournament' ? 'Inquire' : 'Post to staff' }}
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- Send Message Modal -->
    <div v-if="showMessageModal" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="closeMessageModal">
              <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-lg md:max-w-xl w-full h-fit max-h-[95vh] flex flex-col shadow-2xl">
        <!-- Modal Header (Fixed) -->
        <div class="flex-shrink-0 p-4 md:p-6 border-b border-gray-200 dark:border-slate-600">
          <Breadcrumbs class="mb-3" :parents="[{ label: 'Discover', onClick: closeMessageModal }]" :current="'Post to staff'" testid="modal-breadcrumbs" />
          <div class="text-center">
            <div class="w-16 h-16 bg-gradient-to-br from-green-500 to-blue-500 rounded-full flex items-center justify-center mx-auto mb-4">
              <svg class="w-8 h-8 text-white" fill="currentColor" viewBox="0 0 20 20">
                <path d="M2 10.5a1.5 1.5 0 113 0v6a1.5 1.5 0 01-3 0v-6zM6 10.333v5.43a2 2 0 001.106 1.79l.05.025A4 4 0 008.943 18h5.416a2 2 0 001.962-1.608l1.2-6A2 2 0 0015.56 8H12V4a2 2 0 00-2-2 1 1 0 00-1 1v.667a4 4 0 01-.8 2.4L6.8 7.933a4 4 0 00-.8 2.4z" />
              </svg>
            </div>
            <h3 class="text-2xl font-bold text-gray-900 dark:text-gray-100 mb-2">Post to staff</h3>
            <p class="text-gray-600 dark:text-gray-400">Send a staff-only inquiry to <strong>{{ selectedTeam?.name }}</strong></p>
          </div>
        </div>

        <!-- Modal Body (Scrollable) -->
        <div class="flex-1 overflow-y-auto p-4 md:p-6">
          <form @submit.prevent="sendMessage" class="space-y-4">
            <!-- Your Team Display -->
            <div v-if="viewingAsTeamStore.selectedTournament" class="bg-gray-50 dark:bg-slate-700 rounded-lg p-4">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Your tournament</label>
              <div class="font-medium text-gray-900 dark:text-gray-100">{{ viewingAsTeamStore.selectedTournament.name }}</div>
              <div class="text-xs text-gray-500 dark:text-gray-400">
                {{ formatTournamentDateRange(viewingAsTeamStore.selectedTournament.start_date, viewingAsTeamStore.selectedTournament.end_date) }}
              </div>
            </div>

            <div v-else-if="viewingAsTeamStore.selectedTeam" class="bg-gray-50 dark:bg-slate-700 rounded-lg p-4">
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Your team</label>
              <div class="flex items-center space-x-3">
                <div class="flex-shrink-0">
                  <div v-if="viewingAsTeamStore.selectedTeam.logo_url" 
                       class="w-8 h-8 rounded-full overflow-hidden border border-gray-200 dark:border-slate-600">
                    <img :src="viewingAsTeamStore.selectedTeam.logo_url" 
                         :alt="`${viewingAsTeamStore.selectedTeam.name} logo`" 
                         class="w-full h-full object-cover">
                  </div>
                  <div v-else 
                       class="w-8 h-8 rounded-full bg-gradient-to-br from-primary-500 to-primary-600 flex items-center justify-center text-white text-xs font-bold">
                    {{ viewingAsTeamStore.selectedTeam.name.charAt(0).toUpperCase() }}
                  </div>
                </div>
                <div>
                  <div class="font-medium text-gray-900 dark:text-gray-100">{{ viewingAsTeamStore.selectedTeam.name }}</div>
                  <div class="text-xs text-gray-500 dark:text-gray-400">
                    {{ [viewingAsTeamStore.selectedTeam.sport?.name, viewingAsTeamStore.selectedTeam.age_group, genderLabel(viewingAsTeamStore.selectedTeam.gender)].filter(Boolean).join(', ') }}
                  </div>
                </div>
              </div>
            </div>

            <!-- Availability Picker -->
            <div v-if="!viewingAsTeamStore.discoveringAsTournament && selectedTeam?.kind !== 'tournament' && viewingAsTeamStore.selectedTeam && selectedTeam">
              <AvailabilityPicker 
                :parents="[{ label: 'Discover', onClick: closeMessageModal }, { label: 'Post to staff' }]"
                :team-ids="[viewingAsTeamStore.selectedTeamId, selectedTeam.id]"
                v-model="selectedDates"
              />
            </div>

            <div>
              <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Inquiry</label>
              <textarea
                                  v-model="messageData.message"
                rows="3"
                class="input-field"
                placeholder="Tell them why you'd like to play..."
              ></textarea>
              
              <!-- Message Preview -->
              <div v-if="messagePreview" class="mt-2 text-xs text-gray-500 dark:text-gray-400">
                Preview: {{ messagePreview }}
              </div>
            </div>

          </form>
        </div>

        <!-- Modal Footer (Fixed) -->
        <div class="flex-shrink-0 p-4 md:p-6 border-t border-gray-200 dark:border-slate-600">
          <div class="flex space-x-3">
            <button 
              type="button"
              @click="closeMessageModal"
              class="btn btn-secondary flex-1"
            >
              Cancel
            </button>
            <button 
              @click="sendMessage"
              class="btn btn-primary flex-1"
              :disabled="sending"
            >
              <svg v-if="sending" class="animate-spin -ml-1 mr-2 h-4 w-4" fill="none" viewBox="0 0 24 24">
                <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle>
                <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
              </svg>
              {{ sending ? 'Posting...' : 'Post to staff' }}
            </button>
          </div>
        </div>
      </div>
    </div>

    <!-- Confirmation Modal -->
    <div v-if="showConfirmation" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="cancelConfirmation">
      <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-md w-full p-6">
        <Breadcrumbs class="mb-3" :parents="[{ label: 'Discover', onClick: cancelConfirmation }]" current="Change interaction" testid="modal-breadcrumbs" />
        <div class="text-center">
          <div class="w-12 h-12 bg-yellow-100 dark:bg-yellow-900/50 rounded-full flex items-center justify-center mx-auto mb-4">
            <svg class="w-6 h-6 text-yellow-600 dark:text-yellow-400" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-2.5L13.732 4c-.77-.833-1.964-.833-2.732 0L4.082 15.5c-.77.833.192 2.5 1.732 2.5z" />
            </svg>
          </div>
          <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">Change your mind?</h3>
          <p class="text-gray-600 dark:text-gray-400 mb-6">
            You previously {{ confirmationData.currentInteraction }} this team. 
            Are you sure you want to {{ confirmationData.newInteraction }} them instead?
          </p>
          <div class="flex space-x-3">
            <button @click="cancelConfirmation" class="btn btn-secondary flex-1">
              Cancel
            </button>
            <button @click="confirmInteraction" class="btn btn-primary flex-1">
              Yes, {{ confirmationData.newInteraction }}
            </button>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted, watch } from 'vue'
import { startSessionCheck } from '../utils/session.js'
import { useAuthStore } from '../stores/auth.js'
import { useTeamStore } from '../stores/teams.js'
import { useInteractionsStore } from '../stores/interactions.js'
import { useNotificationStore } from '../stores/notifications.js'
import { useFeedStore } from '../stores/feeds.js'
import { useDashboardStore } from '../stores/dashboard.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useRouter } from 'vue-router'
import { useProfileStore } from '../stores/profile.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { ensureMemberships } from '../stores/memberships.js'
import { useFollowStore } from '../stores/follows.js'
import FollowButton from '../components/FollowButton.vue'
import FollowCount from '../components/FollowCount.vue'
import { calculateDistance } from '../services/geocoding.js'
import { supabase } from '../config/supabase.js'
import AvailabilityPicker from '../components/AvailabilityPicker.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'

const { assignmentCrumbs } = usePageBreadcrumbs()
import { formatMessageWithDates, createMessagePreview } from '../utils/messageUtils.js'
import { getSportAgeGroups, getSportLevels, skillDistance, ageDistance, withCurrentValue } from '../data/sportOptions.js'
import { discoverGenderForTeam, discoverGenderForTournament, genderLabel } from '../data/teamGender.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { formatCalendarDate } from '../utils/calendarDate.js'
import { formatTournamentDateRange } from '../utils/tournamentDates.js'

const authStore = useAuthStore()
const teamStore = useTeamStore()
const interactionsStore = useInteractionsStore()
const notificationStore = useNotificationStore()
const feedStore = useFeedStore()
const dashboardStore = useDashboardStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const followStore = useFollowStore()
const tournamentStore = useTournamentStore()
const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const router = useRouter()

// State
const loading = ref(true)
const teams = ref([])
const yourTeams = ref([])
const matchRequests = ref([])
const showAdvancedFilters = ref(false)
const showMessageModal = ref(false)
const showConfirmation = ref(false)
const selectedTeam = ref(null)
const sending = ref(false)
const confirmationData = ref({})

// Computed
const availableSports = computed(() => teamStore.sports.map(sport => sport.name))

const viewingSportName = computed(() => {
  if (viewingAsTeamStore.selectedTournament) {
    return viewingAsTeamStore.selectedTournament.sports?.name || ''
  }
  return viewingAsTeamStore.selectedTeam?.sport?.name || resolvedViewingTeam.value?.sport?.name || ''
})

const searchUsesOpenDates = ref(false)
const resolvedViewingTeam = ref(null)

const resolveViewingTeam = async () => {
  if (viewingAsTeamStore.selectedTeam) {
    resolvedViewingTeam.value = viewingAsTeamStore.selectedTeam
    return resolvedViewingTeam.value
  }
  if (!viewingAsTeamStore.selectedTeamId) {
    resolvedViewingTeam.value = null
    return null
  }
  const { data, error } = await supabase
    .from('teams')
    .select('id, user_id, name, sport_id, age_group, gender, skill_level, city, state, zip, home_venue, description, logo_url, status, active, latitude, longitude, geocoded_at, geocoding_failed, created_at, updated_at, season, season_year, rating, sports(name)')
    .eq('id', viewingAsTeamStore.selectedTeamId)
    .maybeSingle()
  if (error) throw error
  resolvedViewingTeam.value = data ? { ...data, sport: data.sport || data.sports || null } : null
  return resolvedViewingTeam.value
}

const emptySearchMessage = computed(() => {
  if (viewingAsTeamStore.discoveringAsTournament) {
    if (advancedFilters.value.availability) {
      return 'No matching teams have that host or travel availability on this tournament’s dates. Try adjusting your filters.'
    }
    return 'No teams match this tournament’s sport, age groups, and levels. Try adjusting your filters or check back later for new teams.'
  }
  if (searchUsesOpenDates.value) {
    return 'No teams or tournaments share an open date with this team. Add host or travel dates on Calendar, or adjust the filters.'
  }
  return 'Try adjusting your filters or check back later for new teams.'
})

const placeLabel = (team) => [team.city, team.state].filter(Boolean).join(', ')
const distanceLabel = (team) => team.distance == null || team.distance === '' ? '—' : `${Math.round(team.distance)} mi`
const discoverDateLabel = (value) => {
  if (!value) return '—'
  return /^\d{4}-\d{2}-\d{2}/.test(String(value)) ? formatCalendarDate(value) : value
}
const openDateLabel = (team) => {
  if (team.sharedDate) return discoverDateLabel(team.sharedDate)
  if (team.availableDates?.[0]?.date) return discoverDateLabel(team.availableDates[0].date)
  if (team.start_date) return discoverDateLabel(team.start_date)
  return '—'
}

const rowGrid = computed(() => viewingAsTeamStore.discoveringAsTournament
  ? 'grid-cols-[minmax(9rem,1.4fr)_4rem_3.5rem_4.5rem_minmax(0,1fr)_4.5rem_7.5rem_12.5rem] 2xl:grid-cols-[minmax(9rem,1.4fr)_4.5rem_4.5rem_5rem_minmax(0,1fr)_5rem_10rem_13rem]'
  : 'grid-cols-[minmax(0,1.4fr)_4.5rem_4.5rem_5rem_minmax(0,1fr)_5.5rem_6.75rem_13rem]')

const scheduleLabel = (team) => {
  if (team.scheduleStatus === 'available') {
    const types = new Set((team.availableDates || []).map(slot => slot.type))
    if (types.has('available') && types.has('travel')) return 'Can host and travel'
    return types.has('travel') ? 'Can travel' : 'Can host'
  }
  if (team.scheduleStatus === 'open') return 'No events scheduled'
  if (team.scheduleStatus === 'unavailable') return 'Unavailable'
  return 'Events scheduled'
}

const scheduleTone = (team) => {
  if (team.scheduleStatus === 'available') return 'font-medium text-green-700 dark:text-green-400'
  if (team.scheduleStatus === 'open') return 'text-gray-700 dark:text-gray-200'
  return 'text-gray-500 dark:text-gray-400'
}

const availabilityDateLabel = (team) => {
  const dates = team.availableDates || []
  if (!dates.length) return ''
  const [year, month, day] = dates[0].date.split('-').map(Number)
  const first = new Date(year, month - 1, day).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
  return dates.length > 1 ? `${first} +${dates.length - 1} more` : first
}

const overlapDescription = (slot) => {
  const you = slot.viewerType === 'travel' ? 'travel' : 'host'
  const them = slot.otherType === 'travel' ? 'travel' : 'host'
  return `Open on ${discoverDateLabel(slot.date)}: you can ${you}, they can ${them}`
}

const tournamentAges = computed(() => viewingAsTeamStore.selectedTournament?.age_groups || [])
const tournamentLevels = computed(() => viewingAsTeamStore.selectedTournament?.skill_levels || [])

const discoverAgeGroups = computed(() => tournamentAges.value.length ? tournamentAges.value : withCurrentValue(
    getSportAgeGroups(viewingSportName.value),
    viewingAsTeamStore.selectedTeam?.age_group || resolvedViewingTeam.value?.age_group
  )
)

const discoverLevels = computed(() => tournamentLevels.value.length ? tournamentLevels.value : withCurrentValue(
    getSportLevels(viewingSportName.value),
    viewingAsTeamStore.selectedTeam?.skill_level || resolvedViewingTeam.value?.skill_level
  )
)

// Advanced Filters
const advancedFilters = ref({
  ageGroup: '',
  gender: '',
  skillLevel: '',
  distance: '',
  availability: '',
  interactionFilter: '',
  teamName: ''
})

// Message data (simplified since viewingAsTeam determines the requesting team)
const messageData = ref({
  message: ''
})
const selectedDates = ref([])

// Debounced team loading for text search
let debounceTimeout = null
const debouncedLoadTeams = () => {
  clearTimeout(debounceTimeout)
  debounceTimeout = setTimeout(loadTeams, 300)
}

// Get available sports from user teams
const getUserTeamSports = () => {
  return yourTeams.value.map(team => team.sport_id).filter(Boolean)
}

// Discover sorts against the team currently selected in "Discovering as"
const getMatchTeam = () => viewingAsTeamStore.discoveringAsTournament ? null : (viewingAsTeamStore.selectedTeam || resolvedViewingTeam.value)

// Calculate match reasons between two teams
const calculateMatchReasons = (theirTeam, userTeam) => {
  const reasons = []

  // Same sport
  if (userTeam.sport_id === theirTeam.sport_id) {
    reasons.push({
      type: 'sport',
      icon: '⚽',
      title: 'Same Sport',
      description: `Both teams play ${theirTeam.sport?.name || 'the same sport'}`
    })
  }

  // Age group compatibility
  if (userTeam.age_group === theirTeam.age_group) {
    reasons.push({
      type: 'age',
      icon: '👥',
      title: 'Same Age Group',
      description: `Both teams are ${userTeam.age_group}`
    })
  }

  // Skill level compatibility
  const skillDiff = skillDistance(userTeam.sport?.name, userTeam.skill_level, theirTeam.skill_level)

  if (userTeam.skill_level === theirTeam.skill_level) {
    reasons.push({
      type: 'skill',
      icon: '🎯',
      title: 'Perfect Skill Match',
      description: `Both teams are ${userTeam.skill_level} level`
    })
  } else if (skillDiff === 1) {
    reasons.push({
      type: 'skill',
      icon: '⚖️',
      title: 'Compatible Skill Level',
      description: `Close skill levels: ${userTeam.skill_level} vs ${theirTeam.skill_level}`
    })
  }

  // Geographic proximity
  if (userTeam.state === theirTeam.state) {
    if (userTeam.city === theirTeam.city) {
      reasons.push({
        type: 'location',
        icon: '📍',
        title: 'Same City',
        description: `Both teams are in ${userTeam.city}, ${userTeam.state}`
      })
    } else {
      reasons.push({
        type: 'location',
        icon: '🗺️',
        title: 'Same State',
        description: `Both teams are in ${userTeam.state}`
      })
    }
  }

  return reasons
}

// Sort teams according to STATUS_OF_WORK.md specifications
const sortTeams = (teams) => {
  const matchTeam = getMatchTeam()
  
  return teams.sort((a, b) => {
    // 1. Sport they have teams in (if other_team_sport = their_team_sport then 1 else 0) descending
    let aHasSameSport = 0
    let bHasSameSport = 0
    
    if (matchTeam) {
      aHasSameSport = a.sport_id === matchTeam.sport_id ? 1 : 0
      bHasSameSport = b.sport_id === matchTeam.sport_id ? 1 : 0
    } else {
      // Check against any of user's teams
      const userSportIds = getUserTeamSports()
      aHasSameSport = userSportIds.includes(a.sport_id) ? 1 : 0
      bHasSameSport = userSportIds.includes(b.sport_id) ? 1 : 0
    }
    
    if (bHasSameSport !== aHasSameSport) {
      return bHasSameSport - aHasSameSport
    }

    if ((b.overlapCount || 0) !== (a.overlapCount || 0)) {
      return (b.overlapCount || 0) - (a.overlapCount || 0)
    }

    if (matchTeam) {
      // 2. Absolute age difference against the viewing team
      const aDiff = ageDistance(matchTeam.sport?.name, matchTeam.age_group, a.age_group)
      const bDiff = ageDistance(matchTeam.sport?.name, matchTeam.age_group, b.age_group)
      
      if (aDiff !== bDiff) {
        return aDiff - bDiff
      }

      // 3. Proximity difference (if coordinates available)
      if (a.kind === 'tournament' || b.kind === 'tournament') {
        const aDistance = a.distance ?? 999999
        const bDistance = b.distance ?? 999999
        if (aDistance !== bDistance) return aDistance - bDistance
      } else if (matchTeam.latitude && matchTeam.longitude) {
        const aDistance = (a.distance !== undefined) ? a.distance : 
          (a.latitude && a.longitude) ? 
            calculateDistance(matchTeam.latitude, matchTeam.longitude, a.latitude, a.longitude) : 
            999999
        
        const bDistance = (b.distance !== undefined) ? b.distance :
          (b.latitude && b.longitude) ? 
            calculateDistance(matchTeam.latitude, matchTeam.longitude, b.latitude, b.longitude) : 
            999999
        
        if (aDistance !== bDistance) {
          return aDistance - bDistance
        }
      }

      // 4. Absolute difference in skill
      const aSkillDiff = skillDistance(matchTeam.sport?.name, matchTeam.skill_level, a.skill_level) ?? 99
      const bSkillDiff = skillDistance(matchTeam.sport?.name, matchTeam.skill_level, b.skill_level) ?? 99
      
      if (aSkillDiff !== bSkillDiff) {
        return aSkillDiff - bSkillDiff
      }
    }

    const aFollowed = followStore.isFollowing(a.kind === 'tournament' ? 'tournament' : 'team', a.id) ? 0 : 1
    const bFollowed = followStore.isFollowing(b.kind === 'tournament' ? 'tournament' : 'team', b.id) ? 0 : 1
    if (aFollowed !== bFollowed) {
      return aFollowed - bFollowed
    }

    // Default: most recent teams first
    return new Date(b.created_at) - new Date(a.created_at)
  })
}

// Get user's interaction type for a team
const getUserInteractionType = (team) => {
  if (!viewingAsTeamStore.selectedTeamId) return null
  
  // Check against the selected viewing team
  const interaction = interactionsStore.getTeamInteraction(viewingAsTeamStore.selectedTeamId, team.id)
  const interactionType = interaction?.interaction_type || null
  
  return interactionType
}

// Get request status for a team
const getRequestStatus = (team) => {
  const userTeamIds = yourTeams.value.map(t => t.id)
  
  const sentRequest = matchRequests.value.find(req => 
    userTeamIds.includes(req.requesting_team_id) && req.target_team_id === team.id
  )
  
  return sentRequest?.status || null
}

const getRequestStatusText = (status) => {
  const statusMap = {
    'pending': 'Messages',
    'accepted': 'Message Accepted!',
    'declined': 'Message Declined',
    'cancelled': 'Message Cancelled'
  }
  return statusMap[status] || ''
}

const getRequestStatusClass = (status) => {
  const classMap = {
    'pending': 'bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-200 hover:bg-blue-200 dark:hover:bg-blue-800 cursor-pointer',
    'accepted': 'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-200 hover:bg-green-200 dark:hover:bg-green-800 cursor-pointer',
    'declined': 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200 hover:bg-red-200 dark:hover:bg-red-800 cursor-pointer',
    'cancelled': 'bg-gray-100 text-gray-800 dark:bg-gray-900 dark:text-gray-200 hover:bg-gray-200 dark:hover:bg-gray-600 cursor-pointer'
  }
  return classMap[status] || ''
}

const getMessageButtonStatus = (team) => {
  if (team.kind === 'tournament') {
    if (!viewingAsTeamStore.selectedTeamId) return null
    if (!teamMembership.isStaff) return null
    return 'message'
  }

  if (viewingAsTeamStore.discoveringAsTournament) {
    const tournament = viewingAsTeamStore.selectedTournament
    if (!tournament?.published) return null
    if (team.id === viewingAsTeamStore.selectedTeamId) return null
    return 'message'
  }

  if (!viewingAsTeamStore.selectedTeamId) return null
  if (team.id === viewingAsTeamStore.selectedTeamId) return null
  if (team.listing_status === 'unofficial') return null
  return 'message'
}

const getMessageButtonText = (team) => {
  const status = getMessageButtonStatus(team)
  
  if (status === 'message') return 'Message'
  if (status === 'pending') return 'Messages'
  
  return ''
}

const getMessageButtonClass = (team) => {
  const status = getMessageButtonStatus(team)
  
  if (status === 'message') {
    return 'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-200 hover:bg-green-200 dark:hover:bg-green-800 cursor-pointer'
  }
  
  if (status === 'pending') {
    return 'bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-200 hover:bg-blue-200 dark:hover:bg-blue-800 cursor-pointer'
  }
  
  return ''
}

const handleMessageButton = async (team) => {
  if (getMessageButtonStatus(team) === 'message') {
    selectedTeam.value = team
    showMessageModal.value = true
    return
  }
  notificationStore.warning('Cannot post', 'Staff can post an inquiry to another team or tournament.')
}

// Handle like action
const handleLike = async (team) => {
  const currentInteraction = getUserInteractionType(team)
  
  if (currentInteraction === 'like') {
    // Already liked, button should be disabled - this shouldn't happen
    console.warn('Team already liked, button should be disabled!')
    notificationStore.info('Already Liked', `You've already liked ${team.name}`)
    return
  }

  if (currentInteraction === 'dislike') {
    // Ask for confirmation to switch from dislike to like
    confirmationData.value = {
      team,
      currentInteraction: 'disliked',
      newInteraction: 'like',
      action: 'like'
    }
    showConfirmation.value = true
    return
  }

  // No previous interaction, proceed with like
  await setInteraction(team, 'like')
  notificationStore.success('Liked! 👍', `You liked ${team.name}.`)
}

// Handle dislike action
const handleDislike = async (team) => {
  const currentInteraction = getUserInteractionType(team)
  
  if (currentInteraction === 'dislike') {
    // Already disliked, button should be disabled - this shouldn't happen
    console.warn('Team already disliked, button should be disabled!')
    notificationStore.info('Already Disliked', `You've already disliked ${team.name}`)
    return
  }

  if (currentInteraction === 'like') {
    // Ask for confirmation to switch from like to dislike
    confirmationData.value = {
      team,
      currentInteraction: 'liked',
      newInteraction: 'dislike',
      action: 'dislike'
    }
    showConfirmation.value = true
    return
  }

  // No previous interaction, proceed with dislike
  await setInteraction(team, 'dislike')
  
  // Show success notification
  notificationStore.success('Disliked 👎', `You disliked ${team.name}`)
}

// Set interaction
const setInteraction = async (team, interactionType) => {
  if (!viewingAsTeamStore.selectedTeamId) {
    notificationStore.error('No Team Selected', 'Please select a team to view as first.')
    return
  }

  try {
    loading.value = true
    await interactionsStore.setTeamInteraction(viewingAsTeamStore.selectedTeamId, team.id, interactionType)
    
    // Update team stats locally
    const stats = interactionsStore.getTeamStats(team.id)
    team.stats = stats

    // Force Vue reactivity update by updating the teams array
    const teamIndex = teams.value.findIndex(t => t.id === team.id)
    if (teamIndex !== -1) {
      teams.value[teamIndex] = { ...teams.value[teamIndex], stats }
    }
  } catch (error) {
    console.error('Error setting interaction:', error)
    notificationStore.error('Error', 'Failed to save interaction. Please try again.')
  } finally {
    loading.value = false
  }
}

// Remove interaction
const removeInteraction = async (team) => {
  if (!viewingAsTeamStore.selectedTeamId) {
    notificationStore.error('No Team Selected', 'Please select a team to view as first.')
    return
  }

  await interactionsStore.removeTeamInteraction(viewingAsTeamStore.selectedTeamId, team.id)
  
  // Update team stats locally
  const stats = interactionsStore.getTeamStats(team.id)
  team.stats = stats
}

// Confirmation handlers
const confirmInteraction = async () => {
  const { team, action } = confirmationData.value
  
  try {
    await setInteraction(team, action)
    
    if (action === 'like') {
      notificationStore.success('Switched to Like! 👍', `You now like ${team.name}`)
    } else if (action === 'dislike') {
      notificationStore.success('Switched to Dislike 👎', `You now dislike ${team.name}`)
    }
  } catch (error) {
    notificationStore.error('Error', 'Failed to update interaction')
  }
  
  showConfirmation.value = false
  confirmationData.value = {}
}

const cancelConfirmation = () => {
  showConfirmation.value = false
  confirmationData.value = {}
}

// Load teams with filtering and sorting
let discoverGenderContext = ''
const applyDiscoverGenderDefault = () => {
  const tournamentId = viewingAsTeamStore.selectedTournamentId
  const teamId = viewingAsTeamStore.selectedTeamId
  const context = tournamentId || teamId || ''
  const record = tournamentId
    ? viewingAsTeamStore.selectedTournament
    : (viewingAsTeamStore.selectedTeam || resolvedViewingTeam.value)
  if (!context || !record || context === discoverGenderContext) return false
  discoverGenderContext = context
  advancedFilters.value.gender = tournamentId
    ? discoverGenderForTournament(record)
    : discoverGenderForTeam(record)
  return true
}

let unmounted = false
const loadTeams = async () => {
  const isCurrent = startSessionCheck()
  if (unmounted) return
  applyDiscoverGenderDefault()
  if (viewingAsTeamStore.selectedTeam?.listing_status === 'unofficial') {
    teams.value = []
    loading.value = false
    return
  }
  try {
    loading.value = true
    
    if (viewingAsTeamStore.selectedTournamentId) {
      if (!viewingAsTeamStore.selectedTournament) await useTournamentStore().loadMyTournaments()
      applyDiscoverGenderDefault()
      if (tournamentAges.value.length && !tournamentAges.value.includes(advancedFilters.value.ageGroup)) {
        advancedFilters.value.ageGroup = ''
      }
      if (tournamentLevels.value.length && !tournamentLevels.value.includes(advancedFilters.value.skillLevel)) {
        advancedFilters.value.skillLevel = ''
      }
      const rolesPromise = tournamentMembership.roles.length ? Promise.resolve() : tournamentMembership.loadRoles()
      const followsPromise = followStore.loadFollows()
      const result = await teamStore.discoverForTournament(viewingAsTeamStore.selectedTournamentId, advancedFilters.value)
      await Promise.all([rolesPromise, followsPromise])
      if (result.error) throw result.error

      let processedTeams = (result.data?.teams || []).map(team => ({
        ...team,
        stats: { like_count: 0, dislike_count: 0 },
        sharedDate: team.availableDates?.[0]?.date || ''

      }))

      const searchTerm = advancedFilters.value.teamName.trim().toLowerCase()
      if (searchTerm) {
        processedTeams = processedTeams.filter(team => team.name.toLowerCase().includes(searchTerm))
      }

      teams.value = processedTeams.sort((a, b) => {
        if (a.scheduleTier !== b.scheduleTier) return a.scheduleTier - b.scheduleTier
        const aDistance = a.distance ?? Infinity
        const bDistance = b.distance ?? Infinity
        if (aDistance !== bDistance) return aDistance < bDistance ? -1 : 1
        return a.name.localeCompare(b.name)
      })
      return
    }

    // If no team is selected for viewing, show empty state
    if (!viewingAsTeamStore.selectedTeamId) {
      teams.value = []
      loading.value = false
      return
    }
    
    await resolveViewingTeam()
    applyDiscoverGenderDefault()
    const rolesPromise = teamMembership.roles.length ? Promise.resolve() : teamMembership.loadRoles()
    const followsPromise = followStore.loadFollows()
    const result = await teamStore.discoverForTeam(viewingAsTeamStore.selectedTeamId, advancedFilters.value)
    await Promise.all([rolesPromise, followsPromise])
    
    if (result.error) throw result.error

    searchUsesOpenDates.value = Boolean(result.data?.hasOpenDates)
    
    // Process teams
    let processedTeams = (result.data?.teams || []).map(team => {
      const stats = interactionsStore.getTeamStats(team.id)
      
      return {
        ...team,
        kind: 'team',
        stats,
        overlapCount: team.overlapCount || 0,
        sharedDate: team.sharedDate || ''

      }
    })

    // Apply interaction filter
    if (advancedFilters.value.interactionFilter) {
      processedTeams = processedTeams.filter(team => {
        const following = followStore.isFollowing(team.kind === 'tournament' ? 'tournament' : 'team', team.id)
        switch (advancedFilters.value.interactionFilter) {
          case 'followed':
            return following
          case 'no_interaction':
            return !following
          default:
            return true
        }
      })
    }

    // Apply team name filter
    if (advancedFilters.value.teamName) {
      const searchTerm = advancedFilters.value.teamName.toLowerCase()
      processedTeams = processedTeams.filter(team => 
        team.name.toLowerCase().includes(searchTerm)
      )
    }

    const hideTournaments = Boolean(
      advancedFilters.value.ageGroup
      || advancedFilters.value.skillLevel
      || advancedFilters.value.interactionFilter
    )

    let tournamentMatches = []
    if (!hideTournaments) {
      let tournamentRows = result.data?.tournaments || []
      if (advancedFilters.value.teamName) {
        const searchTerm = advancedFilters.value.teamName.toLowerCase()
        tournamentRows = tournamentRows.filter(tournament => tournament.name.toLowerCase().includes(searchTerm))
      }
      tournamentMatches = tournamentRows.map(tournament => ({
        ...tournament,
        kind: 'tournament',
        sport: tournament.sports || { name: 'Sport not set' },
        stats: { like_count: 0, dislike_count: 0 },
        overlapCount: tournament.overlappingDates?.length || 0,
        sharedDate: tournament.overlappingDates?.[0] || tournament.start_date || ''

      }))
    }

    // Sort teams according to specifications
    teams.value = sortTeams([...processedTeams, ...tournamentMatches])
    
    // Cache team data for dashboard
    dashboardStore.cacheTeamData(teams.value)
    
  } catch (error) {
    if (!isCurrent()) return
    console.error('Error loading teams:', error)
    notificationStore.error('Loading Error', 'Failed to load teams. Please try again.')
  } finally {
    loading.value = false
  }
}

watch(teams, async (list) => {
  const teamIds = list.filter(item => item.kind !== 'tournament').map(item => item.id)
  const tournamentIds = list.filter(item => item.kind === 'tournament').map(item => item.id)
  await Promise.all([
    followStore.loadFollowCounts('team', teamIds),
    followStore.loadFollowCounts('tournament', tournamentIds)
  ])
})

// Load user teams and messages
const loadUserData = async () => {
  const isCurrent = startSessionCheck()
  try {
    await teamStore.loadUserTeams()
    if (!isCurrent()) return
    await tournamentStore.loadMyTournaments()
    if (!isCurrent()) return
    viewingAsTeamStore.validateSelection()
    yourTeams.value = teamStore.activeTeams

    const result = await teamStore.getMatchRequests('all')
    if (!result.error) {
      matchRequests.value = result.data || []
    }
  } catch (error) {
    console.error('Error loading user data:', error)
  }
}

const sendMessage = async () => {
  try {
    sending.value = true
    const fromKind = viewingAsTeamStore.discoveringAsTournament ? 'tournament' : 'team'
    const fromId = fromKind === 'tournament' ? viewingAsTeamStore.selectedTournamentId : viewingAsTeamStore.selectedTeamId
    const targetKind = selectedTeam.value?.kind === 'tournament' ? 'tournament' : 'team'
    const targetId = selectedTeam.value?.id
    if (!fromId || !targetId) {
      notificationStore.error('No assignment selected', 'Open Discover from a team or tournament first.')
      return
    }
    const formattedMessage = formatMessageWithDates(messageData.value.message.trim(), selectedDates.value)
    const result = await feedStore.createInquiry({
      targetKind,
      targetId,
      fromKind,
      fromId,
      body: formattedMessage
    })
    if (result.error) throw result.error
    closeMessageModal()
  } catch (error) {
    console.error('Error posting inquiry:', error)
    notificationStore.error('Could not post to staff', error.message)
  } finally {
    sending.value = false
  }
}

const closeMessageModal = () => {
  showMessageModal.value = false
  selectedTeam.value = null
  messageData.value = {
    message: ''
  }
  selectedDates.value = []
}

watch(() => [viewingSportName.value, tournamentAges.value.join(), tournamentLevels.value.join()], () => {
  if (advancedFilters.value.ageGroup && !discoverAgeGroups.value.includes(advancedFilters.value.ageGroup)) {
    advancedFilters.value.ageGroup = ''
  }
  if (advancedFilters.value.skillLevel && !discoverLevels.value.includes(advancedFilters.value.skillLevel)) {
    advancedFilters.value.skillLevel = ''
  }
})

// Initialize
onMounted(async () => {
  const profileStore = useProfileStore()
  viewingAsTeamStore.restoreSavedSelection()
  const search = loadTeams()
  if (!profileStore.profile) await profileStore.loadProfile()
  await ensureMemberships()
  if (unmounted) return
  if (teamMembership.isPlayerSide || tournamentMembership.isPlayerSide) {
    router.push('/home')
    return
  }
  viewingAsTeamStore.validateSelection()
  yourTeams.value = teamStore.activeTeams
  await Promise.all([
    loadUserData(),
    followStore.loadFollows(),
    search
  ])
  if (applyDiscoverGenderDefault()) await loadTeams()
  if (!viewingAsTeamStore.selectedTournamentId && teams.value.length) {
    teams.value = sortTeams([...teams.value])
  }
})

// Message preview with embedded dates
const messagePreview = computed(() => {
  if (!messageData.value.message.trim()) return ''
  return createMessagePreview(messageData.value.message.trim(), selectedDates.value)
})

onUnmounted(() => {
  unmounted = true
  clearTimeout(debounceTimeout)
})

// Watch for viewing team changes and reload teams
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], () => {
  discoverGenderContext = ''
  loadTeams()
}, { immediate: false })
</script>

<style scoped>
.team-card {
  position: relative;
  transform: scale(1);
  transition: all 0.3s ease;
}

.team-card:hover {
  transform: scale(1.02);
}


</style> 