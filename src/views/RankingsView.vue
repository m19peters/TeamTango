<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
        <p class="text-gray-600 dark:text-gray-300">
          Browse registered teams by sport. Search by team name if you want to find one.
        </p>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
      <section class="card" data-testid="browse-rankings">
        <div class="mb-4">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Browse rankings</h2>
          <p class="text-sm text-gray-600 dark:text-gray-300">
            Each list is one sport, then an optional age group. Teams are ranked by follower count for now. A team with more followers ranks above a team with fewer. Teams with the same follower count are ordered by name. Score-based ranking comes later.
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
            <select v-model="browseAgeGroup" class="input-field" data-testid="browse-age-filter" @change="loadBrowse()">
              <option value="">All ages</option>
              <option v-for="age in browseAgeGroups" :key="age" :value="age">{{ age }}</option>
            </select>
          </div>
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Level</label>
            <select v-model="browseLevel" class="input-field" data-testid="browse-level-filter" @change="loadBrowse()">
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
import { useAssignmentStore } from '../stores/assignments.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import { seasonLabel } from '../data/seasonOptions.js'

const assignmentStore = useAssignmentStore()
const rankingsStore = useRankingsStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const browseSportId = ref('')
const browseAgeGroup = ref('')
const browseLevel = ref('')
const browseName = ref('')

const ownTeamIds = computed(() => new Set(
  viewingAsTeamStore.contextTeams
    .filter(team => team.active !== false)
    .map(team => team.id)
))

const sportChoices = computed(() => {
  const sports = [...(teamStore.sports || [])]
  return sports.sort((a, b) => a.name.localeCompare(b.name))
})

const selectedSport = computed(() => sportChoices.value.find(sport => sport.id === browseSportId.value) || null)
const selectedSportName = computed(() => selectedSport.value?.name || '')
const browseAgeGroups = computed(() => getSportAgeGroups(selectedSportName.value))
const browseLevels = computed(() => getSportLevels(selectedSportName.value))

const visibleBrowseTeams = computed(() => {
  const term = browseName.value.trim().toLowerCase()
  return rankingsStore.browseTeams.filter(team => {
    if (!term) return true
    return String(team.name || '').toLowerCase().includes(term)
  })
})

const followerLabel = (count) => {
  const value = Number(count) || 0
  return value === 1 ? '1 follower' : `${value} followers`
}

const isOwnTeam = (teamId) => ownTeamIds.value.has(teamId)

const loadBrowse = async ({ quiet = false } = {}) => {
  await rankingsStore.loadBrowseTeams({
    sportId: browseSportId.value,
    ageGroup: browseAgeGroup.value,
    skillLevel: browseLevel.value,
    quiet
  })
}

const selectSport = async (sportId) => {
  browseSportId.value = sportId
  browseAgeGroup.value = ''
  browseLevel.value = ''
  browseName.value = ''
  await loadBrowse()
}

const ensureSport = () => {
  if (browseSportId.value || !sportChoices.value.length) return false
  browseSportId.value = sportChoices.value[0].id
  return true
}

watch(() => teamStore.sports, async () => {
  if (ensureSport()) await loadBrowse()
})

onMounted(async () => {
  if (!assignmentStore.roles.length) {
    await assignmentStore.loadAll()
  }
  if (!teamStore.sports.length) {
    await teamStore.loadSports()
  }
  ensureSport()
  await loadBrowse()
  rankingsStore.subscribeToRankingUpdates(() => {
    loadBrowse({ quiet: true })
  })
})

onUnmounted(() => {
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>
