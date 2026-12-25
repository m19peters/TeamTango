<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <div class="flex flex-col lg:flex-row lg:items-end lg:justify-between gap-4">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
            <p class="text-gray-600 dark:text-gray-300">
              Your team ranking, and a way to browse registered teams across sports.
            </p>
          </div>
          <div v-if="ownTeams.length" class="w-full lg:w-96">
            <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
              Ranking for
            </label>
            <div v-if="ownTeams.length > 1" class="relative" data-testid="ranking-team-selector">
              <button
                type="button"
                class="w-full flex items-center gap-3 px-3 py-2 bg-white dark:bg-slate-800 rounded-lg border border-gray-200 dark:border-slate-600 text-left"
                :aria-expanded="teamMenuOpen"
                @click="teamMenuOpen = !teamMenuOpen"
              >
                <div class="w-10 h-10 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center text-sm font-bold shrink-0">
                  <img v-if="selectedTeam?.logo_url" :src="selectedTeam.logo_url" :alt="`${selectedTeam.name} logo`" class="w-full h-full object-cover" />
                  <span v-else>{{ selectedTeam?.name?.charAt(0).toUpperCase() }}</span>
                </div>
                <div class="min-w-0 flex-1">
                  <p class="text-sm font-medium text-gray-900 dark:text-gray-100 truncate">{{ selectedTeam?.name }}</p>
                  <p class="text-xs text-gray-500 dark:text-gray-400 truncate">{{ selectedTeam?.sport?.name }} · {{ selectedTeam?.age_group }} · {{ seasonLabel(selectedTeam) }}</p>
                </div>
              </button>
              <div
                v-if="teamMenuOpen"
                class="absolute right-0 z-20 mt-1 w-full rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1"
              >
                <button
                  v-for="team in ownTeams"
                  :key="team.id"
                  type="button"
                  class="w-full text-left px-3 py-2 hover:bg-gray-50 dark:hover:bg-slate-700"
                  :class="team.id === rankingTeamId ? 'bg-primary-50 dark:bg-primary-900/20' : ''"
                  @click="chooseRankingTeam(team.id)"
                >
                  <p class="text-sm font-medium text-gray-900 dark:text-gray-100 truncate">{{ team.name }}</p>
                  <p class="text-xs text-gray-500 dark:text-gray-400 truncate">{{ team.sport?.name }} · {{ team.age_group }} · {{ seasonLabel(team) }}</p>
                </button>
              </div>
            </div>
            <div v-else class="flex items-center gap-3 px-3 py-2 bg-white dark:bg-slate-800 rounded-lg border border-gray-200 dark:border-slate-600">
              <div class="w-10 h-10 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center text-sm font-bold">
                <img v-if="selectedTeam?.logo_url" :src="selectedTeam.logo_url" :alt="`${selectedTeam.name} logo`" class="w-full h-full object-cover" />
                <span v-else>{{ selectedTeam?.name?.charAt(0).toUpperCase() }}</span>
              </div>
              <div class="min-w-0">
                <p class="text-sm font-medium text-gray-900 dark:text-gray-100 truncate">{{ selectedTeam?.name }}</p>
                <p class="text-xs text-gray-500 dark:text-gray-400 truncate">{{ selectedTeam?.sport?.name }} · {{ selectedTeam?.age_group }}</p>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <div class="card border-amber-200 dark:border-amber-800 bg-amber-50 dark:bg-amber-950/30" data-testid="ranking-placeholder-note">
        <p class="text-sm font-medium text-amber-900 dark:text-amber-100">Ranked by followers for now</p>
        <p class="text-sm text-amber-800 dark:text-amber-200 mt-1">
          Each team’s rank is its place in one sport and age, ordered by follower count. A team with more followers ranks above a team with fewer. Teams with the same follower count are ordered by name. Score-based ranking comes later. A skill or level label is not a rank.
        </p>
      </div>

      <section class="card" data-testid="own-team-ranking">
        <div class="flex items-start justify-between gap-4 mb-4">
          <div>
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Your team ranking</h2>
            <p class="text-sm text-gray-600 dark:text-gray-300">The selected team’s place in its sport and age pool.</p>
          </div>
          <div class="text-right" data-testid="own-rank">
            <div class="text-3xl font-bold text-gray-900 dark:text-gray-100">{{ ownRankLabel }}</div>
            <div class="text-xs uppercase tracking-wide text-gray-500 dark:text-gray-400">{{ ownRankCaption }}</div>
            <div class="text-sm text-gray-600 dark:text-gray-300 mt-1" data-testid="own-follower-count">{{ ownFollowerLabel }}</div>
          </div>
        </div>

        <div v-if="pageLoading" class="text-sm text-gray-600 dark:text-gray-300">Loading your team...</div>

        <div v-else-if="!selectedTeam" class="text-center py-8" data-testid="own-ranking-empty">
          <h3 class="text-base font-medium text-gray-900 dark:text-gray-100 mb-2">No team ranking to show</h3>
          <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
            Create or join a team from Assignments. Then this page can show that team.
          </p>
          <router-link to="/assignments" class="btn btn-primary inline-flex">Open Assignments</router-link>
        </div>

        <div v-else class="flex flex-col sm:flex-row sm:items-start gap-4">
          <div class="w-16 h-16 shrink-0">
            <img
              v-if="selectedTeam.logo_url"
              :src="selectedTeam.logo_url"
              :alt="`${selectedTeam.name} logo`"
              class="w-full h-full rounded-full object-cover border border-gray-200 dark:border-gray-600"
            />
            <div
              v-else
              class="w-full h-full bg-gradient-to-br from-primary-500 to-primary-600 rounded-full flex items-center justify-center text-white text-xl font-bold"
            >
              {{ selectedTeam.name.charAt(0).toUpperCase() }}
            </div>
          </div>
          <div class="flex-1 min-w-0">
            <h3 class="text-xl font-bold text-gray-900 dark:text-gray-100">{{ selectedTeam.name }}</h3>
            <p class="text-sm text-gray-600 dark:text-gray-400 mt-1">
              {{ selectedTeam.sport?.name || 'Sport not set' }}
              • {{ selectedTeam.age_group || 'Age not set' }}
              • {{ selectedTeam.skill_level || 'Level not set' }}
              <template v-if="selectedTeam.season"> • {{ seasonLabel(selectedTeam) }}</template>
            </p>
            <p class="text-sm text-gray-600 dark:text-gray-400">
              {{ selectedTeam.city }}{{ selectedTeam.city && selectedTeam.state ? ', ' : '' }}{{ selectedTeam.state }}
            </p>
            <p class="text-sm text-gray-600 dark:text-gray-300 mt-3">
              Ranking pool: {{ selectedTeam.sport?.name || 'this sport' }}
              {{ selectedTeam.age_group || 'age group' }}.
              {{ ownPoolSummary }}
            </p>

            <div v-if="ownPeople.length" class="mt-4 space-y-2" data-testid="own-ranking-people">
              <p class="text-sm text-gray-600 dark:text-gray-300">
                {{ selectedTeamIsStaff ? 'Players on this team' : 'Your players on this team' }}
              </p>
              <div
                v-for="person in ownPeople"
                :key="person.id"
                class="flex items-center gap-3"
              >
                <UserAvatar :src="person.avatar_url" :name="person.name" size="sm" />
                <span class="text-sm text-gray-800 dark:text-gray-100">{{ person.name }}</span>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section class="card" data-testid="browse-rankings">
        <div class="mb-4">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Browse rankings</h2>
          <p class="text-sm text-gray-600 dark:text-gray-300">
            Look across sports. Each list is one sport, then an optional age group. Teams from different sports are not compared.
          </p>
        </div>

        <div class="flex flex-wrap gap-2 mb-4" data-testid="sport-browse">
          <button
            v-for="sport in sportChoices"
            :key="sport.id"
            type="button"
            class="px-3 py-1.5 rounded-full text-sm font-medium border transition-colors"
            :class="browseSportId === sport.id
              ? 'bg-primary-600 text-white border-primary-600'
              : 'bg-white dark:bg-slate-800 text-gray-700 dark:text-gray-200 border-gray-200 dark:border-slate-600 hover:border-primary-300'"
            @click="selectSport(sport.id)"
          >
            {{ sport.name }}
          </button>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-4 mb-6">
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Age group</label>
            <select v-model="browseAgeGroup" class="input-field" data-testid="browse-age-filter" @change="userChangedBrowse = true; loadBrowse()">
              <option value="">All ages</option>
              <option v-for="age in browseAgeGroups" :key="age" :value="age">{{ age }}</option>
            </select>
          </div>
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Level</label>
            <select v-model="browseLevel" class="input-field" data-testid="browse-level-filter" @change="userChangedBrowse = true; loadBrowse()">
              <option value="">All levels</option>
              <option v-for="level in browseLevels" :key="level" :value="level">{{ level }}</option>
            </select>
          </div>
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Team name</label>
            <input
              v-model="browseName"
              type="search"
              class="input-field"
              placeholder="Search team names..."
              data-testid="browse-name-filter"
            />
          </div>
        </div>

        <div class="overflow-x-auto">
          <table class="min-w-full text-sm">
            <thead>
              <tr class="text-left text-xs uppercase tracking-wide text-gray-500 dark:text-gray-400 border-b border-gray-200 dark:border-slate-700">
                <th class="py-2 pr-4 font-medium">Rank</th>
                <th class="py-2 pr-4 font-medium">Team</th>
                <th class="py-2 pr-4 font-medium">Followers</th>
                <th class="py-2 pr-4 font-medium">Age</th>
                <th class="py-2 pr-4 font-medium">Level</th>
                <th class="py-2 font-medium">Location</th>
              </tr>
            </thead>
            <tbody>
              <tr v-if="rankingsStore.loading">
                <td colspan="6" class="py-8 text-center text-gray-600 dark:text-gray-300">Loading teams...</td>
              </tr>
              <tr v-else-if="visibleBrowseTeams.length === 0">
                <td colspan="6" class="py-10 text-center" data-testid="browse-empty">
                  <p class="font-medium text-gray-900 dark:text-gray-100">No teams in this ranking pool</p>
                  <p class="text-gray-600 dark:text-gray-300 mt-1">
                    No registered {{ selectedSportName || 'sport' }} teams match these filters.
                  </p>
                </td>
              </tr>
              <template v-else>
                <tr
                  v-for="team in visibleBrowseTeams"
                  :key="team.id"
                  class="border-b border-gray-100 dark:border-slate-700"
                  :class="isOwnTeam(team.id) ? 'bg-primary-50/70 dark:bg-primary-900/20' : ''"
                  data-testid="browse-team-row"
                >
                  <td class="py-3 pr-4 text-gray-900 dark:text-gray-100 font-semibold" data-testid="browse-rank">{{ team.follower_rank ?? '—' }}</td>
                  <td class="py-3 pr-4">
                    <div class="flex items-center gap-3 min-w-0">
                      <div class="w-10 h-10 shrink-0">
                        <img
                          v-if="team.logo_url"
                          :src="team.logo_url"
                          :alt="`${team.name} logo`"
                          class="w-full h-full rounded-full object-cover border border-gray-200 dark:border-gray-600"
                        />
                        <div
                          v-else
                          class="w-full h-full bg-gradient-to-br from-primary-500 to-primary-600 rounded-full flex items-center justify-center text-white text-sm font-bold"
                        >
                          {{ team.name.charAt(0).toUpperCase() }}
                        </div>
                      </div>
                      <div class="min-w-0">
                        <div class="font-medium text-gray-900 dark:text-gray-100 truncate">
                          {{ team.name }}
                          <span v-if="isOwnTeam(team.id)" class="ml-1 text-xs font-semibold text-primary-700 dark:text-primary-300">Your team</span>
                        </div>
                        <div class="text-xs text-gray-500 dark:text-gray-400">
                          {{ team.sport?.name }}<template v-if="team.season"> • {{ seasonLabel(team) }}</template>
                        </div>
                      </div>
                    </div>
                  </td>
                  <td class="py-3 pr-4 text-gray-700 dark:text-gray-200" data-testid="browse-follower-count">{{ followerLabel(team.follower_count) }}</td>
                  <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.age_group || '—' }}</td>
                  <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.skill_level || '—' }}</td>
                  <td class="py-3 text-gray-700 dark:text-gray-200">
                    {{ team.city }}{{ team.city && team.state ? ', ' : '' }}{{ team.state }}
                  </td>
                </tr>
              </template>
            </tbody>
          </table>
        </div>
      </section>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAssignmentStore } from '../stores/assignments.js'
import { useProfileStore } from '../stores/profile.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useRosterStore } from '../stores/roster.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import { seasonLabel } from '../data/seasonOptions.js'
import UserAvatar from '../components/UserAvatar.vue'

const STAFF_ROLES = new Set(['manager', 'coach', 'director', 'staff'])

const assignmentStore = useAssignmentStore()
const profileStore = useProfileStore()
const rankingsStore = useRankingsStore()
const rosterStore = useRosterStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const pageLoading = ref(true)
const rankingTeamId = ref('')
const teamMenuOpen = ref(false)
const browseSportId = ref('')
const browseAgeGroup = ref('')
const browseLevel = ref('')
const browseName = ref('')
const rosterRows = ref([])
const staffRoster = ref([])
const userChangedBrowse = ref(false)

const ownTeams = computed(() => {
  return viewingAsTeamStore.contextTeams
    .filter(team => team.active !== false)
    .slice()
    .sort((left, right) => {
      const nameOrder = String(left.name || '').localeCompare(String(right.name || ''))
      if (nameOrder !== 0) return nameOrder
      return Number(right.season_year || 0) - Number(left.season_year || 0)
    })
})
const selectedTeam = computed(() => ownTeams.value.find(team => team.id === rankingTeamId.value) || null)
const selectedTeamIsStaff = computed(() => STAFF_ROLES.has(assignmentStore.roleForTeam(selectedTeam.value?.id)))

const sportChoices = computed(() => {
  const sports = [...(teamStore.sports || [])]
  return sports.sort((a, b) => a.name.localeCompare(b.name))
})

const selectedSport = computed(() => sportChoices.value.find(sport => sport.id === browseSportId.value) || null)
const selectedSportName = computed(() => selectedSport.value?.name || '')
const browseAgeGroups = computed(() => getSportAgeGroups(selectedSportName.value))
const browseLevels = computed(() => getSportLevels(selectedSportName.value))

const ownTeamIds = computed(() => new Set(ownTeams.value.map(team => team.id)))

const visibleBrowseTeams = computed(() => {
  const term = browseName.value.trim().toLowerCase()
  return rankingsStore.browseTeams.filter(team => {
    if (!term) return true
    return String(team.name || '').toLowerCase().includes(term)
  })
})

const ownPeople = computed(() => {
  if (!selectedTeam.value) return []
  if (selectedTeamIsStaff.value) {
    return staffRoster.value.map(row => ({
      id: row.player_id || row.id,
      name: rosterStore.playerName(row.player),
      avatar_url: row.player?.avatar_url
    }))
  }
  const playerIds = new Set(
    rosterRows.value.filter(row => row.team_id === selectedTeam.value.id).map(row => row.player_id)
  )
  return rosterStore.myPlayers
    .filter(player => playerIds.has(player.id))
    .map(player => ({
      id: player.id,
      name: rosterStore.playerName(player),
      avatar_url: player.avatar_url
    }))
})

const followerLabel = (count) => {
  const value = Number(count) || 0
  return value === 1 ? '1 follower' : `${value} followers`
}

const ownRankLabel = computed(() => {
  const rank = rankingsStore.ownRanking?.follower_rank
  return rank ? String(rank) : '—'
})

const ownRankCaption = computed(() => {
  return rankingsStore.ownRanking?.follower_rank ? 'Rank' : 'Not ranked'
})

const ownFollowerLabel = computed(() => {
  if (!selectedTeam.value) return ''
  return followerLabel(rankingsStore.ownRanking?.follower_count)
})

const ownPoolSummary = computed(() => {
  const rank = rankingsStore.ownRanking?.follower_rank
  const followers = followerLabel(rankingsStore.ownRanking?.follower_count)
  if (!rank) return `This team is not in the active ranking pool. ${followers}.`
  return `Rank ${rank}, ${followers}.`
})

const isOwnTeam = (teamId) => ownTeamIds.value.has(teamId)

const ensureRankingTeam = () => {
  if (rankingTeamId.value && ownTeams.value.some(team => team.id === rankingTeamId.value)) return
  rankingTeamId.value = ownTeams.value[0]?.id || ''
}

const chooseRankingTeam = (teamId) => {
  rankingTeamId.value = teamId
  teamMenuOpen.value = false
}

const loadOwnPeople = async () => {
  rosterRows.value = []
  staffRoster.value = []
  if (!selectedTeam.value) return

  if (selectedTeamIsStaff.value) {
    const result = await rosterStore.loadManagerTeamRoster(selectedTeam.value.id)
    staffRoster.value = result.data || []
    return
  }

  const playerIds = rosterStore.myPlayers.map(player => player.id)
  if (!playerIds.length) return
  const { data } = await supabase
    .from('team_roster')
    .select('team_id, player_id')
    .in('player_id', playerIds)
  rosterRows.value = data || []
}

const loadBrowse = async ({ quiet = false } = {}) => {
  await rankingsStore.loadBrowseTeams({
    sportId: browseSportId.value,
    ageGroup: browseAgeGroup.value,
    skillLevel: browseLevel.value,
    quiet
  })
}

const loadOwnRanking = async () => {
  await rankingsStore.loadOwnRanking(selectedTeam.value?.id || '')
}

const refreshRankings = async () => {
  await Promise.all([loadOwnRanking(), loadBrowse({ quiet: true })])
}

const selectSport = async (sportId) => {
  userChangedBrowse.value = true
  browseSportId.value = sportId
  browseAgeGroup.value = ''
  browseLevel.value = ''
  browseName.value = ''
  await loadBrowse()
}

const applyOwnDefaults = () => {
  if (userChangedBrowse.value) return false
  const team = selectedTeam.value
  if (team?.sport_id) {
    browseSportId.value = team.sport_id
    browseAgeGroup.value = team.age_group || ''
    return true
  }
  if (!browseSportId.value && sportChoices.value.length) {
    browseSportId.value = sportChoices.value[0].id
    return true
  }
  return false
}

watch(rankingTeamId, async () => {
  if (applyOwnDefaults()) await loadBrowse()
  await loadOwnRanking()
  await loadOwnPeople()
})

watch(ownTeams, async () => {
  ensureRankingTeam()
  if (applyOwnDefaults()) await loadBrowse()
})

watch(() => teamStore.sports, async () => {
  if (applyOwnDefaults()) await loadBrowse()
})

onMounted(async () => {
  pageLoading.value = true
  await profileStore.loadProfile()
  if (!assignmentStore.roles.length) {
    await assignmentStore.loadAll()
  }
  if (!teamStore.sports.length) {
    await teamStore.loadSports()
  }
  ensureRankingTeam()
  applyOwnDefaults()
  await loadOwnPeople()
  await loadOwnRanking()
  await loadBrowse()
  rankingsStore.subscribeToRankingUpdates(() => {
    refreshRankings()
  })
  pageLoading.value = false
})

onUnmounted(() => {
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>
