<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-20 md:pb-0">
    <div class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700 md:mt-16">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-4">
        <div class="flex flex-col lg:flex-row lg:items-end lg:justify-between gap-4">
          <div>
            <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
            <p class="text-gray-600 dark:text-gray-300">
              Your team ranking, and a way to browse registered teams across sports.
            </p>
          </div>
          <div class="w-full sm:w-auto">
            <label class="block text-xs font-medium text-gray-500 dark:text-gray-400 mb-1 uppercase tracking-wide">
              Ranking for
            </label>
            <ViewingAsTeamSelector />
          </div>
        </div>
      </div>
    </div>

    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <div class="card border-amber-200 dark:border-amber-800 bg-amber-50 dark:bg-amber-950/30" data-testid="ranking-placeholder-note">
        <p class="text-sm font-medium text-amber-900 dark:text-amber-100">Ranks are not calculated yet</p>
        <p class="text-sm text-amber-800 dark:text-amber-200 mt-1">
          This page lists registered teams in ranking pools by sport and age. Rank, rating, and record stay empty until a later ranking build. A skill or level label is not a rank.
        </p>
      </div>

      <section class="card" data-testid="own-team-ranking">
        <div class="flex items-start justify-between gap-4 mb-4">
          <div>
            <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Your team ranking</h2>
            <p class="text-sm text-gray-600 dark:text-gray-300">The selected team’s place in its sport and age pool.</p>
          </div>
          <div class="text-right" data-testid="own-rank-placeholder">
            <div class="text-3xl font-bold text-gray-400 dark:text-gray-500">—</div>
            <div class="text-xs uppercase tracking-wide text-gray-500 dark:text-gray-400">Not ranked</div>
          </div>
        </div>

        <div v-if="pageLoading" class="text-sm text-gray-600 dark:text-gray-300">Loading your team...</div>

        <div v-else-if="!selectedTeam" class="text-center py-8" data-testid="own-ranking-empty">
          <h3 class="text-base font-medium text-gray-900 dark:text-gray-100 mb-2">No team ranking to show</h3>
          <p class="text-sm text-gray-600 dark:text-gray-300">
            {{ profileStore.isPlayerSide
              ? 'Ask a team manager to roster your player, or accept an invite. Then this page can show that team.'
              : 'Create a team on Home to see its ranking here.' }}
          </p>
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
              This team has no published rank yet.
            </p>

            <div v-if="ownPeople.length" class="mt-4 space-y-2" data-testid="own-ranking-people">
              <p class="text-sm text-gray-600 dark:text-gray-300">
                {{ profileStore.isPlayerSide ? 'Your players on this team' : 'Players on this team' }}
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
            <select v-model="browseAgeGroup" class="input-field" data-testid="browse-age-filter" @change="loadBrowse">
              <option value="">All ages</option>
              <option v-for="age in browseAgeGroups" :key="age" :value="age">{{ age }}</option>
            </select>
          </div>
          <div>
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Level</label>
            <select v-model="browseLevel" class="input-field" data-testid="browse-level-filter" @change="loadBrowse">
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
                <th class="py-2 pr-4 font-medium">Age</th>
                <th class="py-2 pr-4 font-medium">Level</th>
                <th class="py-2 pr-4 font-medium">Location</th>
                <th class="py-2 font-medium">Record</th>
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
                    No registered {{ selectedSportName || 'sport' }} teams match these filters. Ranks stay empty until a later ranking build.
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
                <td class="py-3 pr-4 text-gray-400 dark:text-gray-500 font-semibold" data-testid="browse-rank-placeholder">—</td>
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
                <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.age_group || '—' }}</td>
                <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.skill_level || '—' }}</td>
                <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">
                  {{ team.city }}{{ team.city && team.state ? ', ' : '' }}{{ team.state }}
                </td>
                <td class="py-3 text-gray-400 dark:text-gray-500">—</td>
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
import { computed, onMounted, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { useProfileStore } from '../stores/profile.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useRosterStore } from '../stores/roster.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import { seasonLabel } from '../data/seasonOptions.js'
import UserAvatar from '../components/UserAvatar.vue'
import ViewingAsTeamSelector from '../components/ViewingAsTeamSelector.vue'

const profileStore = useProfileStore()
const rankingsStore = useRankingsStore()
const rosterStore = useRosterStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const pageLoading = ref(true)
const browseSportId = ref('')
const browseAgeGroup = ref('')
const browseLevel = ref('')
const browseName = ref('')
const rosterRows = ref([])
const managerRoster = ref([])
const didApplyOwnDefaults = ref(false)

const selectedTeam = computed(() => viewingAsTeamStore.selectedTeam)

const sportChoices = computed(() => {
  const sports = [...(teamStore.sports || [])]
  return sports.sort((a, b) => a.name.localeCompare(b.name))
})

const selectedSport = computed(() => sportChoices.value.find(sport => sport.id === browseSportId.value) || null)
const selectedSportName = computed(() => selectedSport.value?.name || '')
const browseAgeGroups = computed(() => getSportAgeGroups(selectedSportName.value))
const browseLevels = computed(() => getSportLevels(selectedSportName.value))

const ownTeamIds = computed(() => {
  const teams = profileStore.isPlayerSide ? rosterStore.rosterTeams : teamStore.userTeams
  return new Set((teams || []).map(team => team.id))
})

const visibleBrowseTeams = computed(() => {
  const term = browseName.value.trim().toLowerCase()
  return rankingsStore.browseTeams.filter(team => {
    if (!term) return true
    return String(team.name || '').toLowerCase().includes(term)
  })
})

const ownPeople = computed(() => {
  if (!selectedTeam.value) return []
  if (profileStore.isPlayerSide) {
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
  }
  return managerRoster.value.map(row => ({
    id: row.player_id || row.id,
    name: rosterStore.playerName(row.player),
    avatar_url: row.player?.avatar_url
  }))
})

const isOwnTeam = (teamId) => ownTeamIds.value.has(teamId)

const loadOwnPeople = async () => {
  rosterRows.value = []
  managerRoster.value = []
  if (!selectedTeam.value) return

  if (profileStore.isPlayerSide) {
    const playerIds = rosterStore.myPlayers.map(player => player.id)
    if (!playerIds.length) return
    const { data } = await supabase
      .from('team_roster')
      .select('team_id, player_id')
      .in('player_id', playerIds)
    rosterRows.value = data || []
    return
  }

  const result = await rosterStore.loadManagerTeamRoster(selectedTeam.value.id)
  managerRoster.value = result.data || []
}

const loadBrowse = async () => {
  await rankingsStore.loadBrowseTeams({
    sportId: browseSportId.value,
    ageGroup: browseAgeGroup.value,
    skillLevel: browseLevel.value
  })
}

const selectSport = async (sportId) => {
  browseSportId.value = sportId
  browseAgeGroup.value = ''
  browseLevel.value = ''
  browseName.value = ''
  await loadBrowse()
}

const applyOwnDefaults = () => {
  if (didApplyOwnDefaults.value) return
  const team = selectedTeam.value
  if (!team?.sport_id && !sportChoices.value.length) return

  if (team?.sport_id) {
    browseSportId.value = team.sport_id
    browseAgeGroup.value = team.age_group || ''
  } else if (sportChoices.value.length) {
    browseSportId.value = sportChoices.value[0].id
  }
  didApplyOwnDefaults.value = true
}

watch(selectedTeam, async () => {
  if (!didApplyOwnDefaults.value) {
    applyOwnDefaults()
    await loadBrowse()
  }
  await loadOwnPeople()
})

watch(() => teamStore.sports, async () => {
  if (!browseSportId.value) {
    applyOwnDefaults()
    if (browseSportId.value) await loadBrowse()
  }
})

onMounted(async () => {
  pageLoading.value = true
  await profileStore.loadProfile()
  if (!teamStore.sports.length) {
    await teamStore.loadSports()
  }
  if (profileStore.isPlayerSide) {
    await rosterStore.loadRosterContext()
  } else if (!teamStore.userTeams.length) {
    await teamStore.loadUserTeams()
  }
  viewingAsTeamStore.initializeViewingAsTeam()
  applyOwnDefaults()
  await loadOwnPeople()
  await loadBrowse()
  pageLoading.value = false
})
</script>
