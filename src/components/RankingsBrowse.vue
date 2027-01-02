<template>
  <section class="space-y-4" data-testid="browse-rankings">
    <Breadcrumbs
      v-if="openGroup || searchTerm"
      :parents="[rankingsCrumb]"
      :current="searchTerm ? 'Search' : openGroup.label"
      testid="rankings-group-breadcrumbs"
    />

    <div v-if="!openGroup || searchTerm" class="flex flex-wrap gap-2" data-testid="sport-browse">
      <button
        v-for="sport in sportChoices"
        :key="sport.id"
        type="button"
        class="px-3 py-1.5 rounded-full text-sm font-medium border transition-colors"
        :class="browseSportId === sport.id
          ? 'bg-primary-600 text-white border-primary-600'
          : 'bg-white dark:bg-slate-800 text-gray-700 dark:text-gray-200 border-gray-200 dark:border-slate-600 hover:border-primary-300'"
        :aria-pressed="browseSportId === sport.id"
        @click="selectSport(sport.id)"
      >
        {{ sport.name }}
      </button>
    </div>

    <div class="max-w-md">
      <label class="sr-only" for="browse-name">Search teams</label>
      <input
        id="browse-name"
        v-model="browseName"
        type="search"
        class="input-field"
        :placeholder="selectedSportName ? `Search ${selectedSportName} teams` : 'Search teams'"
        data-testid="browse-name-filter"
        @input="onNameInput"
      />
    </div>

    <h2 v-if="searchTerm" class="text-sm font-medium text-gray-700 dark:text-gray-200" data-testid="browse-search-heading">
      {{ selectedSportName }} teams matching “{{ searchTerm }}”
    </h2>
    <h2 v-else-if="openGroup" class="text-lg font-semibold text-gray-900 dark:text-gray-100" data-testid="browse-group-heading">
      {{ selectedSportName }} {{ openGroup.label }}
    </h2>

    <div v-if="!ready || rankingsStore.loading" class="py-8 text-center text-gray-600 dark:text-gray-300">Loading teams...</div>
    <div v-else-if="rankingsStore.error" class="py-10 text-center text-sm text-red-600 dark:text-red-400" data-testid="browse-error">
      Could not load rankings. Try again.
    </div>

    <template v-else-if="!showTeams">
      <div v-if="groups.length === 0" class="py-10 text-center" data-testid="browse-empty">
        <p class="font-medium text-gray-900 dark:text-gray-100">No ranked {{ selectedSportName }} teams yet</p>
      </div>
      <div v-else class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-3" data-testid="browse-groups">
        <router-link
          v-for="group in groups"
          :key="group.key"
          :to="group.to"
          class="rounded-xl border border-gray-200 dark:border-slate-700 bg-white dark:bg-slate-800 p-4 hover:border-primary-400 dark:hover:border-primary-400 transition-colors"
          data-testid="browse-group"
        >
          <p class="font-semibold text-gray-900 dark:text-gray-100" data-testid="browse-group-label">{{ group.label }}</p>
          <p class="text-sm text-gray-600 dark:text-gray-300" data-testid="browse-group-count">{{ group.count === 1 ? '1 team' : `${group.count} teams` }}</p>
        </router-link>
      </div>
    </template>

    <template v-else>
      <p v-if="rankingsStore.browseTotal > 100" class="text-sm text-gray-600 dark:text-gray-300" data-testid="browse-top-limit">
        Showing the top 100 teams.
      </p>
      <div v-if="rankingsStore.browseTeams.length === 0" class="py-10 text-center" data-testid="browse-empty">
        <p class="font-medium text-gray-900 dark:text-gray-100">{{ searchTerm ? 'No teams match this search' : 'No ranked teams in this group' }}</p>
      </div>
      <div v-else class="space-y-2 max-w-4xl" data-testid="browse-teams">
        <article
          v-for="team in rankingsStore.browseTeams"
          :key="team.id"
          class="flex items-center gap-2.5 rounded-lg border border-gray-200 dark:border-slate-700 px-3 py-2"
          :class="isOwnTeam(team.id) ? 'bg-primary-50/70 dark:bg-primary-900/20' : 'bg-white dark:bg-slate-800'"
          data-testid="browse-team-row"
        >
          <p class="w-8 shrink-0 text-center text-sm font-semibold text-gray-900 dark:text-gray-100" :aria-label="`Rank ${team.follower_rank}`" data-testid="browse-rank">{{ team.follower_rank ?? '—' }}</p>
          <button
            type="button"
            class="shrink-0 rounded-full focus:outline-none focus-visible:ring-2 focus-visible:ring-primary-500"
            :aria-label="`View ${team.name}`"
            data-testid="browse-team-avatar"
            @click="openPublicTeam(team)"
          >
            <UserAvatar :src="team.logo_url || ''" :name="team.name" />
          </button>
          <div class="min-w-0 flex-1 md:grid md:grid-cols-[minmax(0,1fr)_auto] md:gap-x-4">
            <div class="flex flex-wrap items-baseline gap-x-1.5">
              <a
                href="#"
                class="text-sm font-semibold text-primary-700 dark:text-primary-300 hover:underline break-words"
                data-testid="browse-team-name"
                @click.prevent="openPublicTeam(team)"
              >{{ team.name }}</a>
              <span v-if="isOwnTeam(team.id)" class="text-xs font-semibold text-primary-700 dark:text-primary-300">Your team</span>
            </div>
            <p class="text-xs text-gray-700 dark:text-gray-200 md:col-start-2 md:row-start-1 md:row-span-2 md:self-center md:text-sm md:text-right">
              <span class="font-semibold text-gray-900 dark:text-gray-100" data-testid="browse-rating">{{ teamRatingLabel(team.rating) }}</span>
              · <span data-testid="browse-follower-count">{{ followerLabel(team) }}</span>
            </p>
            <p class="text-xs text-gray-500 dark:text-gray-400" data-testid="browse-team-details">{{ detailsLabel(team) }}</p>
          </div>
          <FollowButton v-if="showFollow" kind="team" :target-id="team.id" class="!px-2.5 !py-1 !text-xs" />
        </article>
      </div>
    </template>

    <PublicTeamPageModal
      v-if="selectedPublicTeam"
      :team-id="selectedPublicTeam.id"
      :team-name="selectedPublicTeam.name"
      :back-label="searchTerm ? 'Search' : (openGroup ? openGroup.label : 'Rankings')"
      :ancestors="searchTerm || openGroup ? [{ label: 'Rankings', onClick: closeGroup }] : []"
      @close="selectedPublicTeam = null"
    />
  </section>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { useProfileStore } from '../stores/profile.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useTeamStore } from '../stores/teams.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { getSportAgeGroups } from '../data/sportOptions.js'
import { genderLabel, storedGendersForMapped } from '../data/teamGender.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { teamRatingLabel } from '../data/teamRating.js'
import Breadcrumbs from './Breadcrumbs.vue'
import FollowButton from './FollowButton.vue'
import PublicTeamPageModal from './PublicTeamPageModal.vue'
import UserAvatar from './UserAvatar.vue'

const PUBLIC_DEFAULT_KEY = 'publicRankingsDefault'

const props = defineProps({
  showFollow: { type: Boolean, default: false },
  persistForUser: { type: Boolean, default: false }
})

const route = useRoute()
const router = useRouter()
const authStore = useAuthStore()
const followStore = useFollowStore()
const profileStore = useProfileStore()
const rankingsStore = useRankingsStore()
const teamStore = useTeamStore()
const viewingAsTeamStore = useViewingAsTeamStore()

const pagePath = route.path
const browseSportId = ref('')
const browseName = ref('')
const searchTerm = ref('')
const ready = ref(false)
const selectedPublicTeam = ref(null)
let nameTimer = null

const sportChoices = computed(() => {
  const sports = [...(teamStore.sports || [])]
  return sports.sort((a, b) => a.name.localeCompare(b.name))
})

const selectedSport = computed(() => sportChoices.value.find(sport => sport.id === browseSportId.value) || null)
const selectedSportName = computed(() => selectedSport.value?.name || '')

const groupLabel = (ageGroup, gender) => (gender === 'girls' ? `${ageGroup} Girls` : ageGroup)

// The open group lives in the URL so it survives a refresh.
const openGroup = computed(() => {
  const { sport, age, gender } = route.query
  if (route.path !== pagePath || !ready.value) return null
  if (typeof age !== 'string' || !age || typeof gender !== 'string' || !storedGendersForMapped(gender)) return null
  if (!sportChoices.value.some(choice => choice.id === sport)) return null
  return { sportId: sport, ageGroup: age, gender, label: groupLabel(age, gender) }
})

const showTeams = computed(() => Boolean(searchTerm.value || openGroup.value))

const groups = computed(() => {
  const order = getSportAgeGroups(selectedSportName.value)
  const position = (age) => {
    const index = order.indexOf(age)
    return index === -1 ? order.length : index
  }
  return [...rankingsStore.browseGroups]
    .sort((a, b) => position(a.age_group) - position(b.age_group)
      || a.age_group.localeCompare(b.age_group, undefined, { numeric: true })
      || a.gender.localeCompare(b.gender))
    .map(group => ({
      key: `${group.age_group}-${group.gender}`,
      label: groupLabel(group.age_group, group.gender),
      count: group.team_count,
      to: { path: pagePath, query: { sport: browseSportId.value, age: group.age_group, gender: group.gender } }
    }))
})

const rankingsCrumb = {
  label: 'Rankings',
  to: { path: pagePath },
  onClick: () => {
    clearSearch()
    router.push({ path: pagePath })
  }
}
const closeGroup = () => {
  clearSearch()
  router.push({ path: pagePath })
}

const ownTeamIds = computed(() => new Set(
  viewingAsTeamStore.contextTeams
    .filter(team => team.active !== false)
    .map(team => team.id)
))

const followerLabel = (team) => {
  const liveCount = followStore.followerCount('team', team.id)
  const value = liveCount == null ? (Number(team.follower_count) || 0) : liveCount
  return value === 1 ? '1 follower' : `${value} followers`
}

const locationLabel = (team) => [team.city, team.state].filter(Boolean).join(', ')
const detailsLabel = (team) => [
  team.age_group,
  genderLabel(team.gender),
  team.skill_level,
  seasonLabel(team),
  locationLabel(team)
].filter(Boolean).join(' · ')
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
  const savedSportId = props.persistForUser
    ? profileStore.profile?.rankings_sport_id
    : readPublicDefault()?.sportId
  if (savedSportId && sportChoices.value.some(sport => sport.id === savedSportId)) {
    browseSportId.value = savedSportId
  } else if (!browseSportId.value && sportChoices.value.length) {
    browseSportId.value = sportChoices.value[0].id
  }
}

const persistDefault = () => {
  const payload = { sportId: browseSportId.value }
  if (props.persistForUser && authStore.isAuthenticated) {
    profileStore.saveRankingsDefault(payload)
    return
  }
  localStorage.setItem(PUBLIC_DEFAULT_KEY, JSON.stringify(payload))
}

const loadBrowse = async ({ quiet = false } = {}) => {
  if (!browseSportId.value) return
  if (searchTerm.value) {
    await rankingsStore.loadBrowseTeams({ sportId: browseSportId.value, teamName: searchTerm.value, quiet })
  } else if (openGroup.value) {
    const { sportId, ageGroup, gender } = openGroup.value
    await rankingsStore.loadBrowseTeams({ sportId, ageGroup, gender, quiet })
  } else {
    await rankingsStore.loadBrowseGroups({ sportId: browseSportId.value, quiet })
    return
  }
  await followStore.loadFollowCounts('team', rankingsStore.browseTeams.map(team => team.id))
}

const clearSearch = () => {
  clearTimeout(nameTimer)
  browseName.value = ''
  searchTerm.value = ''
}

const onNameInput = () => {
  clearTimeout(nameTimer)
  nameTimer = setTimeout(() => {
    const next = browseName.value.trim()
    if (next === searchTerm.value) return
    searchTerm.value = next
    if (next && (route.query.age || route.query.gender)) {
      router.replace({ path: pagePath, query: browseSportId.value ? { sport: browseSportId.value } : {} })
      return
    }
    loadBrowse()
  }, 250)
}

const selectSport = async (sportId) => {
  browseSportId.value = sportId
  clearSearch()
  persistDefault()
  await loadBrowse()
}

watch(() => [route.query.sport, route.query.age, route.query.gender].join('|'), () => {
  if (!ready.value || route.path !== pagePath) return
  if (openGroup.value) browseSportId.value = openGroup.value.sportId
  else if (typeof route.query.sport === 'string' && sportChoices.value.some(sport => sport.id === route.query.sport)) {
    browseSportId.value = route.query.sport
  }
  if (searchTerm.value && !openGroup.value) {
    loadBrowse()
    return
  }
  clearSearch()
  loadBrowse()
})

onMounted(async () => {
  if (!teamStore.sports.length) await teamStore.loadSports()
  if (authStore.isAuthenticated) await followStore.loadFollows()
  if (props.persistForUser && !profileStore.profile) await profileStore.loadProfile()
  applySavedDefault()
  ready.value = true
  if (openGroup.value) browseSportId.value = openGroup.value.sportId
  await loadBrowse()
  if (unmounted) return
  rankingsStore.subscribeToRankingUpdates(() => {
    loadBrowse({ quiet: true })
  })
})

let unmounted = false
onUnmounted(() => {
  unmounted = true
  clearTimeout(nameTimer)
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>
