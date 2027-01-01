<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-2 space-y-2 md:py-6 md:space-y-6 overflow-x-hidden">
      <Breadcrumbs class="md:-mb-3" :parents="[teamsCrumb]" :current="assignmentLabel" />
      <template v-if="team">
        <div v-if="team.listing_status === 'unofficial'" class="card space-y-3 border-amber-300 bg-amber-50 dark:bg-amber-950/30" data-testid="unofficial-assignment-warning">
          <p class="text-sm text-amber-900 dark:text-amber-100">This unofficial team must be resolved before it can rank, appear in Discover, or take a public page.</p>
          <router-link to="/teams" class="btn btn-primary text-sm inline-flex">Resolve teams</router-link>
        </div>
        <div class="card space-y-3 max-md:!p-4">
          <div class="flex items-start gap-4">
            <div class="w-16 h-16 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold">
              <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover" />
              <span v-else>{{ team.name.charAt(0) }}</span>
            </div>
            <div class="flex-1">
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ team.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.sport?.name }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.age_group }}</p>
              <p v-if="genderLabel(team.gender)" class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(team.gender) }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.skill_level }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ seasonLabel(team) }}</p>
              <p v-if="ratingLabel" class="text-sm text-gray-600 dark:text-gray-300" data-testid="team-home-rating">{{ ratingLabel }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">Your role: {{ membership.currentRole }}</p>
            </div>
            <button
              v-if="membership.isStaff"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="edit-team"
              @click="editTeam = true"
            >
              Edit
            </button>
          </div>
          <button
            type="button"
            class="text-sm text-primary-700 dark:text-primary-300"
            data-testid="team-profile-toggle"
            :aria-expanded="profileDetailsOpen"
            @click="profileDetailsOpen = !profileDetailsOpen"
          >
            {{ profileDetailsOpen ? 'See less' : 'See all' }}
          </button>
          <div v-if="profileDetailsOpen" class="space-y-3" data-testid="team-profile-details">
            <p class="text-sm">{{ team.city }}, {{ team.state }}</p>
            <p v-if="team.home_venue" class="text-sm">{{ team.home_venue }}</p>
            <p v-if="team.description" class="text-sm">{{ team.description }}</p>
            <p v-if="rankingReady && team.listing_status !== 'unofficial'" class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-page-ranking">
              <span data-testid="team-page-rank">{{ teamRankLabel }}</span>
            </p>
            <p v-if="rankingReady && team.listing_status !== 'unofficial'" class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-page-followers">{{ teamFollowerLabel }}</p>
            <p v-else-if="team.listing_status !== 'unofficial'" class="text-sm text-gray-500" data-testid="team-page-ranking-loading">Loading rank...</p>
            <p v-if="team.listing_status !== 'unofficial'" class="text-xs text-gray-400" data-testid="team-page-id">Team ID {{ team.join_code }}</p>
            <div class="pt-2 border-t border-gray-100 dark:border-slate-700 space-y-2">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Public message</p>
              <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-public-message">{{ teamMessages.public_message || 'No public message yet.' }}</p>
            </div>
            <div v-if="membership.isStaff" class="pt-2 border-t border-gray-100 dark:border-slate-700 space-y-2">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Private team message</p>
              <p class="text-sm text-gray-700 dark:text-gray-200" data-testid="team-private-message">{{ teamMessages.private_message || 'No private message yet.' }}</p>
            </div>
            <div class="pt-2 border-t border-gray-100 dark:border-slate-700">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Next event</p>
              <p v-if="!nextEvent" class="text-sm text-gray-600 dark:text-gray-300">No upcoming event.</p>
              <div v-else>
                <p class="text-sm font-semibold text-gray-900 dark:text-gray-100">{{ nextEventLabel }}</p>
                <p class="text-sm text-gray-600 dark:text-gray-300">{{ formatCalendarDate(nextEvent.date) }} {{ formatClockTime(nextEvent.time) }}</p>
              </div>
            </div>
            <div class="pt-2 border-t border-gray-100 dark:border-slate-700" data-testid="recent-games">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Recent games</p>
              <div v-if="recentGames.length" class="space-y-3 mt-2">
                <div v-for="game in recentGames" :key="game.id">
                  <p class="text-sm font-medium">{{ formatCalendarDate(game.date) }} {{ formatClockTime(game.time) }}</p>
                  <p class="text-sm font-medium">{{ game.opponent_name }}</p>
                  <p class="text-sm text-gray-600 dark:text-gray-300" data-testid="recent-game-result">{{ recentGameResultLabel(game) }}</p>
                </div>
              </div>
              <p v-else class="text-sm text-gray-600 dark:text-gray-300 mt-1">No recent games.</p>
            </div>
          </div>
        </div>

        <HomeTabRow
          ref="homeTabRow"
          :tabs="homeTabs"
          :model-value="homeTab"
          label="Team home"
          testid="team-home-tabs"
          tab-prefix="team-home-tab"
          @update:model-value="selectHomeTab"
        />

        <div v-if="homeTab === 'feed'" data-testid="team-home-panel-feed">
          <TeamFeed :team-id="team.id" :official="team.listing_status !== 'unofficial'" />
        </div>

        <div v-if="homeTab === 'promotions' && membership.isStaff" ref="promotionRoot" class="card space-y-3" data-testid="promotion-queue">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Promotions</h2>
          <div
            v-for="post in feedStore.promotions"
            :key="post.id"
            class="space-y-2 border-b border-gray-100 dark:border-slate-700 pb-3"
            :class="promotionHighlighted(post.id) ? 'outline outline-2 outline-offset-4 outline-primary-500 dark:outline-primary-400 rounded' : ''"
            :data-feed-id="post.id"
            :data-feed-highlighted="promotionHighlighted(post.id) ? 'true' : undefined"
          >
            <p class="text-sm font-medium">{{ post.author_name }}</p>
            <p class="text-sm text-gray-700 dark:text-gray-200 whitespace-pre-wrap">{{ feedBodyPlain(post.body) }}</p>
            <div class="flex gap-2">
              <button type="button" class="btn btn-primary text-sm" @click="feedStore.reviewPromotion(post.id, team.id, true)">Approve</button>
              <button type="button" class="btn btn-secondary text-sm" @click="feedStore.reviewPromotion(post.id, team.id, false)">Decline</button>
            </div>
          </div>
          <p v-if="!feedStore.promotions.length" class="text-sm text-gray-600 dark:text-gray-300">No pending promotions.</p>
        </div>

        <InquiryList v-if="homeTab === 'inquiries' && membership.isStaff" kind="team" :owner-id="team.id" />

        <TeamFollowers v-if="homeTab === 'followers' && membership.isStaff" :team-id="team.id" />

        <div v-if="homeTab === 'join' && membership.isStaff" class="card space-y-3" data-testid="join-requests">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Join requests</h2>
          <div v-for="request in membership.joinRequests" :key="request.id" class="flex items-center justify-between gap-3">
            <p class="text-sm">{{ request.requested_role }} {{ request.player_first_name || 'Player' }} {{ request.player_last_name || '' }}</p>
            <div class="flex gap-2">
              <button type="button" class="btn btn-primary text-sm" @click="review(request.id, true)">Approve</button>
              <button type="button" class="btn btn-secondary text-sm" @click="review(request.id, false)">Decline</button>
            </div>
          </div>
          <p v-if="!membership.joinRequests.length" class="text-sm text-gray-600 dark:text-gray-300">No pending requests.</p>
        </div>

        <div v-if="homeTab === 'staff'" class="card space-y-4" data-testid="team-staff-panel">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Staff</h2>
          <p v-if="!staffReady" class="text-sm text-gray-600 dark:text-gray-300">Loading staff...</p>
          <div v-for="person in staffReady ? membership.staff : []" :key="person.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
            <div class="flex items-center gap-3 min-w-0">
              <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
              <div class="min-w-0">
                <p class="font-medium text-gray-900 dark:text-gray-100 truncate">{{ person.display_name }}</p>
                <p class="text-xs text-gray-500">{{ person.role }}</p>
              </div>
            </div>
            <div class="flex flex-wrap gap-2">
              <a v-if="team?.phone" class="btn btn-secondary text-sm" :href="`tel:${team.phone}`">Call</a>
              <button
                v-if="canRemoveStaff(person)"
                type="button"
                class="btn text-sm bg-red-100 text-red-700"
                @click="staffToRemove = person"
              >
                Remove
              </button>
            </div>
          </div>
          <form v-if="membership.isStaff" class="space-y-3 pt-2" novalidate @submit.prevent="inviteStaff">
            <FormLabel html-for="staff-email" required>Staff email</FormLabel>
            <input id="staff-email" v-model="staffInvite.email" type="email" class="input-field" />
            <FormError :message="staffInviteError" testid="staff-invite-error" />
            <FormLabel html-for="staff-role" required>Role</FormLabel>
            <select id="staff-role" v-model="staffInvite.role" class="input-field">
              <option v-for="role in staffRoleOptions" :key="role" :value="role">{{ role }}</option>
            </select>
            <button type="submit" class="btn btn-primary">Invite staff</button>
            <p v-if="staffInviteLink" class="text-sm text-gray-600 dark:text-gray-300">They join by signing in with the invited email. TeamTango does not send that email.</p>
            <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" @click="copyStaffInvite">Copy invite link</button>
          </form>
        </div>
      </template>
    </div>

    <TeamEditorModal v-if="editTeam && team" :team="team" :back-label="team.name" @close="editTeam = false" @saved="reload" />
    <ConfirmDialog
      v-if="staffToRemove"
      title="Remove staff?"
      :message="`${staffToRemove.display_name} will leave this team's staff.`"
      :parents="[{ label: 'Staff', onClick: () => { staffToRemove = null } }]"
      current="Remove staff"
      confirm-label="Remove"
      danger
      :busy="removingStaff"
      confirm-testid="confirm-remove-staff"
      @cancel="staffToRemove = null"
      @confirm="confirmRemoveStaff"
    />
  </div>
</template>

<script setup>
import { computed, nextTick, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { loadMemberships } from '../stores/memberships.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useScheduleStore } from '../stores/schedule.js'
import { useFollowStore } from '../stores/follows.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useFeedStore } from '../stores/feeds.js'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import UserAvatar from '../components/UserAvatar.vue'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import TeamFeed from '../components/TeamFeed.vue'
import HomeTabRow from '../components/HomeTabRow.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import { formatClockTime } from '../utils/clockTime.js'
import { formatCalendarDate } from '../utils/calendarDate.js'
import { feedBodyPlain } from '../utils/feedBody.js'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import TeamFollowers from '../components/TeamFollowers.vue'
import InquiryList from '../components/InquiryList.vue'
import { genderLabel } from '../data/teamGender.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { teamRatingLabel } from '../data/teamRating.js'
import { supabase } from '../config/supabase.js'
import { recentGameResultLabel as formatRecentGameResult, resolveRecentGameResult } from '../utils/gameResult.js'

const { teamsCrumb, assignmentLabel } = usePageBreadcrumbs()
const staffToRemove = ref(null)
const removingStaff = ref(false)
const membership = useTeamMembershipStore()
const followStore = useFollowStore()
const rankingsStore = useRankingsStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const scheduleStore = useScheduleStore()
const feedStore = useFeedStore()

const editTeam = ref(false)
const staffInvite = reactive({ email: '', role: 'coach' })
const staffInviteLink = ref('')
const rankingReady = ref(false)
const staffReady = ref(false)
const teamMessages = ref({ public_message: '', private_message: '' })
const homeTab = ref('feed')
const homeTabRow = ref(null)
const staffInviteError = ref('')
const homeTabList = computed(() => homeTabRow.value?.list || null)
const profileDetailsOpen = ref(false)
const opponentSidesByGameId = ref({})
const opponentStatusById = ref({})

const team = computed(() => viewingAsTeamStore.selectedTeam)
const ratingLabel = computed(() => {
  const live = rankingsStore.ownRanking
  return teamRatingLabel(rankingReady.value && live && live.id === team.value?.id ? live.rating : team.value?.rating)
})
const staffRoleOptions = ['director', 'manager', 'coach']
const homeTabs = computed(() => {
  const tabs = [{ id: 'feed', label: 'Feed' }]
  if (membership.isStaff) {
    tabs.push(
      { id: 'promotions', label: 'Promotions' },
      { id: 'inquiries', label: 'Inquiries' },
      { id: 'followers', label: 'Followers' },
      { id: 'join', label: 'Join requests' }
    )
  }
  tabs.push({ id: 'staff', label: 'Staff' })
  return tabs
})

const scrollTabIntoView = async (tabId) => {
  await nextTick()
  const tab = homeTabList.value?.querySelector(`[data-testid="team-home-tab-${tabId}"]`)
  tab?.scrollIntoView({ inline: 'nearest', block: 'nearest' })
}

const selectHomeTab = async (tabId) => {
  if (feedStore.target?.surface === 'home') feedStore.clearTarget()
  homeTab.value = tabId
  await scrollTabIntoView(tabId)
}

const homeTarget = () => {
  const target = feedStore.target
  if (target?.surface !== 'home' || target.kind !== 'team') return null
  return target.ownerId === viewingAsTeamStore.selectedTeamId ? target : null
}

const targetTab = () => {
  const target = homeTarget()
  if (!target) return 'feed'
  return homeTabs.value.some(tab => tab.id === target.section) ? target.section : 'feed'
}

const showTargetTab = async () => {
  const tabId = targetTab()
  homeTab.value = tabId
  await nextTick()
  const list = homeTabList.value
  const tab = list?.querySelector(`[data-testid="team-home-tab-${tabId}"]`)
  if (list && tab) list.scrollLeft = Math.max(0, tab.offsetLeft - list.offsetLeft - 4)
}

const promotionRoot = ref(null)
const promotionTarget = useFeedTarget({
  root: promotionRoot,
  matches: target => target.surface === 'home' && target.section === 'promotions' && target.kind === 'team' && target.ownerId === team.value?.id,
  reload: () => feedStore.loadTeamFeed(team.value?.id),
  hasPost: target => feedStore.promotions.some(post => post.id === target.postId)
})
const promotionHighlighted = (postId) => feedStore.reveal?.scope === promotionTarget.scope
  && feedStore.reveal.highlighted && feedStore.reveal.postId === postId

const upcomingGames = computed(() => {
  const today = new Date().toISOString().slice(0, 10)
  return [...scheduleStore.games].filter(game => game.date >= today).sort((a, b) => `${a.date}${a.time || ''}`.localeCompare(`${b.date}${b.time || ''}`))
})
const nextEvent = computed(() => upcomingGames.value[0] || null)
const nextEventLabel = computed(() => {
  if (!nextEvent.value) return ''
  if (nextEvent.value.event_type === 'game') return `Game vs ${nextEvent.value.opponent_name}`
  return nextEvent.value.title || 'Event'
})
const recentGames = computed(() => {
  const today = new Date().toISOString().slice(0, 10)
  return [...scheduleStore.games].filter(game => game.event_type === 'game' && game.date < today).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 4)
})
const teamRankLabel = computed(() => {
  const rank = rankingsStore.ownRanking?.follower_rank
  return rank ? `Rank ${rank}` : 'Not ranked'
})

const teamFollowerLabel = computed(() => {
  const count = Number(rankingsStore.ownRanking?.follower_count) || 0
  return count === 1 ? '1 follower' : `${count} followers`
})

const recentGameResultLabel = (game) => {
  const opponentSide = game.game_id ? opponentSidesByGameId.value[game.game_id] : null
  const opponentStatus = game.opponent_team_id ? opponentStatusById.value[game.opponent_team_id] : null
  return formatRecentGameResult(resolveRecentGameResult(game, opponentSide, opponentStatus))
}

const loadOpponentResults = async (teamId, games) => {
  opponentSidesByGameId.value = {}
  opponentStatusById.value = {}
  const gameIds = [...new Set((games || []).map(game => game.game_id).filter(Boolean))]
  const opponentIds = [...new Set((games || []).map(game => game.opponent_team_id).filter(Boolean))]
  if (!teamId) return

  if (gameIds.length) {
    const { data, error } = await supabase
      .from('team_games')
      .select('team_id, game_id, outcome, team_score, opponent_score')
      .in('game_id', gameIds)
      .neq('team_id', teamId)
    if (error) {
      console.error('Error loading opponent game results:', error)
    } else {
      const sides = {}
      for (const side of data || []) {
        if (side.game_id && !sides[side.game_id]) sides[side.game_id] = side
      }
      opponentSidesByGameId.value = sides
    }
  }

  if (opponentIds.length) {
    const { data, error } = await supabase
      .from('teams')
      .select('id, listing_status')
      .in('id', opponentIds)
    if (error) {
      console.error('Error loading opponent listing status:', error)
    } else {
      const statuses = {}
      for (const row of data || []) statuses[row.id] = row.listing_status
      opponentStatusById.value = statuses
    }
  }
}

const canRemoveStaff = (person) => {
  if (!membership.isStaff) return false
  if (person.role === 'director' && !membership.isDirector) return false
  if (person.role === 'manager' && !membership.isManager) return false
  return true
}

const inviteStaff = async () => {
  staffInviteError.value = ''
  if (!String(staffInvite.email || '').trim()) {
    staffInviteError.value = 'Staff email is required.'
    return
  }
  if (!String(staffInvite.email).includes('@')) {
    staffInviteError.value = 'Enter a valid staff email.'
    return
  }
  const result = await membership.inviteStaff(team.value?.id, staffInvite.email, staffInvite.role)
  if (result.error) {
    staffInviteError.value = result.error.message || 'Could not create the staff invite.'
    return
  }
  if (result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/teams')}`
    staffInvite.email = ''
  }
}

const copyStaffInvite = async () => {
  if (!staffInviteLink.value) return
  await navigator.clipboard.writeText(staffInviteLink.value)
}

const confirmRemoveStaff = async () => {
  if (!staffToRemove.value) return
  removingStaff.value = true
  await membership.removeStaff(staffToRemove.value)
  removingStaff.value = false
  staffToRemove.value = null
}

const review = async (id, approve) => {
  await membership.reviewJoin(id, approve)
  await membership.loadJoinRequests(team.value?.id)
}

const loadTeamMessages = async (teamId) => {
  const { data, error } = await supabase.rpc('get_team_page_messages', { team_uuid: teamId })
  if (error) {
    console.error('Error loading team messages:', error)
    teamMessages.value = { public_message: '', private_message: '' }
    return
  }
  const row = Array.isArray(data) ? data[0] : data
  teamMessages.value = {
    public_message: row?.public_message || '',
    private_message: row?.private_message || ''
  }
}

const reload = async () => {
  editTeam.value = false
  homeTab.value = targetTab()
  profileDetailsOpen.value = false
  rankingReady.value = false
  staffReady.value = false
  await loadMemberships()
  if (homeTarget()) await showTargetTab()
  if (team.value?.id) {
    const teamId = team.value.id
    const token = feedStore.target?.token
    await Promise.all([
      scheduleStore.loadTeamSchedule(teamId).then(() => loadOpponentResults(teamId, scheduleStore.games)),
      membership.loadStaff(teamId).finally(() => { staffReady.value = true }),
      membership.loadJoinRequests(teamId),
      followStore.loadFollowCounts('team', [teamId]),
      feedStore.loadTeamFeed(teamId).then(() => promotionTarget.settle(token)),
      rankingsStore.loadOwnRanking(teamId).finally(() => { rankingReady.value = true }),
      loadTeamMessages(teamId)
    ])
  }
}

let unmounted = false
onMounted(async () => {
  await reload()
  if (unmounted) return
  rankingsStore.subscribeToRankingUpdates(() => {
    if (team.value?.id) rankingsStore.loadOwnRanking(team.value.id)
  })
})
watch(() => viewingAsTeamStore.selectedTeamId, (teamId) => {
  if (teamId) reload()
})
watch(() => feedStore.target?.token, async () => {
  if (homeTarget()) await showTargetTab()
})
onUnmounted(() => {
  unmounted = true
  if (feedStore.target?.surface === 'home' && feedStore.target.kind === 'team') feedStore.clearTarget()
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>
