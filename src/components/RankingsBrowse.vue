<template>
  <section class="space-y-4" data-testid="browse-rankings">
    <div class="flex flex-wrap gap-2" data-testid="sport-browse">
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

    <div class="grid grid-cols-1 md:grid-cols-4 gap-4">
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="browse-age">Age group</label>
        <select id="browse-age" v-model="browseAgeGroup" class="input-field" data-testid="browse-age-filter" @change="onFilterChange">
          <option value="">All ages</option>
          <option v-for="age in browseAgeGroups" :key="age" :value="age">{{ age }}</option>
        </select>
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="browse-gender">Gender</label>
        <select id="browse-gender" v-model="browseGender" class="input-field" data-testid="browse-gender-filter" @change="onFilterChange">
          <option value="">All genders</option>
          <option value="boys">boys</option>
          <option value="girls">girls</option>
        </select>
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="browse-level">Level</label>
        <select id="browse-level" v-model="browseLevel" class="input-field" data-testid="browse-level-filter" @change="onFilterChange">
          <option value="">All levels</option>
          <option v-for="level in browseLevels" :key="level" :value="level">{{ level }}</option>
        </select>
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="browse-name">Team name</label>
        <input
          id="browse-name"
          v-model="browseName"
          type="search"
          class="input-field"
          data-testid="browse-name-filter"
          @input="onNameInput"
        />
      </div>
    </div>

    <p v-if="rankingsStore.browseTotal > 100" class="text-sm text-gray-600 dark:text-gray-300" data-testid="browse-top-limit">
      Showing the top 100 teams for these filters.
    </p>

    <div v-if="rankingsStore.loading" class="py-8 text-center text-gray-600 dark:text-gray-300">Loading teams...</div>
    <div v-else-if="pageTeams.length === 0" class="py-10 text-center" data-testid="browse-empty">
      <p class="font-medium text-gray-900 dark:text-gray-100">No teams match these filters</p>
    </div>
    <div v-else>
      <div class="hidden md:block overflow-x-auto">
        <table class="min-w-full text-sm">
          <thead>
            <tr class="text-left text-xs text-gray-500 dark:text-gray-400 border-b border-gray-200 dark:border-slate-700">
              <th class="py-2 pr-4 font-medium">Rank</th>
              <th class="py-2 pr-4 font-medium">Team</th>
              <th class="py-2 pr-4 font-medium">Rating</th>
              <th class="py-2 pr-4 font-medium">Followers</th>
              <th class="py-2 pr-4 font-medium">Age</th>
              <th class="py-2 pr-4 font-medium">Gender</th>
              <th class="py-2 pr-4 font-medium">Level</th>
              <th class="py-2 pr-4 font-medium">Location</th>
              <th v-if="showFollow" class="py-2 font-medium">Follow</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="team in pageTeams"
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
                      class="w-full h-full bg-primary-600 rounded-full flex items-center justify-center text-white text-sm font-bold"
                    >
                      {{ team.name.charAt(0).toUpperCase() }}
                    </div>
                  </div>
                  <div class="min-w-0">
                    <div class="font-medium truncate">
                      <a
                        href="#"
                        class="text-primary-700 dark:text-primary-300 hover:underline"
                        data-testid="browse-team-name"
                        @click.prevent="openPublicTeam(team)"
                      >
                        {{ team.name }}
                      </a>
                      <span v-if="isOwnTeam(team.id)" class="ml-1 text-xs font-semibold text-primary-700 dark:text-primary-300">Your team</span>
                    </div>
                    <div class="text-xs text-gray-500 dark:text-gray-400">{{ seasonLabel(team) }}</div>
                  </div>
                </div>
              </td>
              <td class="py-3 pr-4 text-gray-900 dark:text-gray-100 font-medium" data-testid="browse-rating">{{ Number(team.rating) }}</td>
              <td class="py-3 pr-4 text-gray-700 dark:text-gray-200" data-testid="browse-follower-count">{{ followerLabel(team) }}</td>
              <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.age_group || '—' }}</td>
              <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ genderLabel(team.gender) || '—' }}</td>
              <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ team.skill_level || '—' }}</td>
              <td class="py-3 pr-4 text-gray-700 dark:text-gray-200">{{ locationLabel(team) }}</td>
              <td v-if="showFollow" class="py-3">
                <FollowButton kind="team" :target-id="team.id" />
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="md:hidden space-y-3">
        <article
          v-for="team in pageTeams"
          :key="team.id"
          class="border border-gray-200 dark:border-slate-700 rounded-xl p-4 space-y-2"
          :class="isOwnTeam(team.id) ? 'bg-primary-50/70 dark:bg-primary-900/20' : 'bg-white dark:bg-slate-800'"
          data-testid="browse-team-row"
        >
          <div class="flex items-start justify-between gap-3">
            <div>
              <a
                href="#"
                class="font-semibold text-primary-700 dark:text-primary-300 hover:underline"
                data-testid="browse-team-name"
                @click.prevent="openPublicTeam(team)"
              >
                {{ team.name }}
              </a>
              <p class="text-sm text-gray-600 dark:text-gray-300" data-testid="browse-rank">Rank {{ team.follower_rank ?? '—' }}</p>
            </div>
            <FollowButton v-if="showFollow" kind="team" :target-id="team.id" />
          </div>
          <p class="text-sm font-medium text-gray-900 dark:text-gray-100" data-testid="browse-rating">{{ teamRatingLabel(team.rating) }}</p>
          <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="browse-follower-count">{{ followerLabel(team) }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.age_group || '—' }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(team.gender) || '—' }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.skill_level || '—' }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ locationLabel(team) }}</p>
        </article>
      </div>
    </div>

    <div v-if="pageCount > 1" class="flex items-center justify-between gap-3" data-testid="browse-pagination">
      <button type="button" class="btn btn-secondary text-sm" :disabled="page <= 1" @click="page -= 1">Previous</button>
      <p class="text-sm text-gray-600 dark:text-gray-300">Page {{ page }} of {{ pageCount }}</p>
      <button type="button" class="btn btn-secondary text-sm" :disabled="page >= pageCount" @click="page += 1">Next</button>
    </div>

    <PublicTeamPageModal
      v-if="selectedPublicTeam"
      :team-id="selectedPublicTeam.id"
      :team-name="selectedPublicTeam.name"
      @close="selectedPublicTeam = null"
    />
  </section>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { useProfileStore } from '../stores/profile.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { getSportAgeGroups, getSportLevels } from '../data/sportOptions.js'
import { genderLabel } from '../data/teamGender.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { teamRatingLabel } from '../data/teamRating.js'
import FollowButton from './FollowButton.vue'
import PublicTeamPageModal from './PublicTeamPageModal.vue'

const PAGE_SIZE = 100
const PUBLIC_DEFAULT_KEY = 'publicRankingsDefault'

const props = defineProps({
  showFollow: { type: Boolean, default: false },
  persistForUser: { type: Boolean, default: false }
})

const authStore = useAuthStore()
const followStore = useFollowStore()
const profileStore = useProfileStore()
const rankingsStore = useRankingsStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const browseSportId = ref('')
const browseAgeGroup = ref('')
const browseGender = ref('')
const browseLevel = ref('')
const browseName = ref('')
const page = ref(1)
const ready = ref(false)
const selectedPublicTeam = ref(null)
let nameTimer = null
let saveTimer = null

const sportChoices = computed(() => {
  const sports = [...(teamStore.sports || [])]
  return sports.sort((a, b) => a.name.localeCompare(b.name))
})

const selectedSport = computed(() => sportChoices.value.find(sport => sport.id === browseSportId.value) || null)
const selectedSportName = computed(() => selectedSport.value?.name || '')
const browseAgeGroups = computed(() => getSportAgeGroups(selectedSportName.value))
const browseLevels = computed(() => getSportLevels(selectedSportName.value))

const ownTeamIds = computed(() => new Set(
  viewingAsTeamStore.contextTeams
    .filter(team => team.active !== false)
    .map(team => team.id)
))

const pageCount = computed(() => Math.max(1, Math.ceil(rankingsStore.browseTeams.length / PAGE_SIZE)))
const pageTeams = computed(() => {
  const start = (page.value - 1) * PAGE_SIZE
  return rankingsStore.browseTeams.slice(start, start + PAGE_SIZE)
})

const followerLabel = (team) => {
  const liveCount = followStore.followerCount('team', team.id)
  const value = liveCount == null ? (Number(team.follower_count) || 0) : liveCount
  return value === 1 ? '1 follower' : `${value} followers`
}

const locationLabel = (team) => [team.city, team.state].filter(Boolean).join(', ')
const isOwnTeam = (teamId) => props.persistForUser && ownTeamIds.value.has(teamId)

const openPublicTeam = (team) => {
  selectedPublicTeam.value = team
}

const readPublicDefault = () => {
  try {
    return JSON.parse(localStorage.getItem(PUBLIC_DEFAULT_KEY) || 'null')
  } catch {
    return null
  }
}

const applySavedDefault = () => {
  const saved = props.persistForUser
    ? {
        sportId: profileStore.profile?.rankings_sport_id || '',
        ageGroup: profileStore.profile?.rankings_age_group || '',
        gender: profileStore.profile?.rankings_gender || '',
        skillLevel: profileStore.profile?.rankings_skill_level || '',
        teamName: profileStore.profile?.rankings_team_name || ''
      }
    : (readPublicDefault() || {})

  if (saved.sportId && sportChoices.value.some(sport => sport.id === saved.sportId)) {
    browseSportId.value = saved.sportId
  } else if (!browseSportId.value && sportChoices.value.length) {
    browseSportId.value = sportChoices.value[0].id
  }
  browseAgeGroup.value = saved.ageGroup || ''
  browseGender.value = saved.gender || ''
  browseLevel.value = saved.skillLevel || ''
  browseName.value = saved.teamName || ''
}

const persistDefault = () => {
  const payload = {
    sportId: browseSportId.value,
    ageGroup: browseAgeGroup.value,
    gender: browseGender.value,
    skillLevel: browseLevel.value,
    teamName: browseName.value.trim()
  }
  if (props.persistForUser && authStore.isAuthenticated) {
    clearTimeout(saveTimer)
    saveTimer = setTimeout(() => {
      profileStore.saveRankingsDefault(payload)
    }, 250)
    return
  }
  localStorage.setItem(PUBLIC_DEFAULT_KEY, JSON.stringify(payload))
}

const loadBrowse = async ({ quiet = false } = {}) => {
  if (!quiet) page.value = 1
  await rankingsStore.loadBrowseTeams({
    sportId: browseSportId.value,
    ageGroup: browseAgeGroup.value,
    gender: browseGender.value,
    skillLevel: browseLevel.value,
    teamName: browseName.value,
    quiet
  })
  await followStore.loadFollowCounts('team', rankingsStore.browseTeams.map(team => team.id))
}

const onFilterChange = async () => {
  persistDefault()
  await loadBrowse()
}

const onNameInput = () => {
  clearTimeout(nameTimer)
  nameTimer = setTimeout(() => {
    onFilterChange()
  }, 250)
}

const selectSport = async (sportId) => {
  browseSportId.value = sportId
  browseAgeGroup.value = ''
  browseGender.value = ''
  browseLevel.value = ''
  browseName.value = ''
  await onFilterChange()
}

watch(pageCount, (count) => {
  if (page.value > count) page.value = count
})

onMounted(async () => {
  if (!teamStore.sports.length) await teamStore.loadSports()
  if (authStore.isAuthenticated) await followStore.loadFollows()
  if (props.persistForUser && !profileStore.profile) await profileStore.loadProfile()
  applySavedDefault()
  ready.value = true
  await loadBrowse()
  rankingsStore.subscribeToRankingUpdates(() => {
    loadBrowse({ quiet: true })
  })
})

onUnmounted(() => {
  clearTimeout(nameTimer)
  clearTimeout(saveTimer)
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>
