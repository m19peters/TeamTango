<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-2 space-y-2 md:py-6 md:space-y-6 overflow-x-hidden">
      <Breadcrumbs
        v-if="assignmentStore.assignmentOpen"
        class="md:-mb-3"
        :parents="[teamsCrumb]"
        :current="assignmentLabel"
      />
      <div v-if="!assignmentStore.assignmentOpen" class="card text-center py-10">
        <p class="text-gray-700 dark:text-gray-200">Choose a team first.</p>
        <router-link to="/assignments" class="btn btn-primary mt-4 inline-flex">Open Teams</router-link>
      </div>

      <template v-else-if="assignmentStore.currentKind === 'tournament' && tournament">
        <div class="card space-y-3">
          <div class="flex items-start justify-between gap-3">
            <div>
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ tournament.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.sports?.name || 'Sport not set' }}</p>
              <p v-if="tournament.event_kind !== 'training' && genderLabel(tournament.gender)" class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(tournament.gender) }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.start_date }} to {{ tournament.end_date }}</p>
            </div>
            <button v-if="assignmentStore.isTournamentStaff" type="button" class="btn btn-secondary text-sm" @click="editTournament = true">Edit</button>
          </div>
          <p v-if="tournament.venue || tournament.city" class="text-sm">{{ [tournament.venue, tournament.city, tournament.state].filter(Boolean).join(', ') }}</p>
          <p v-if="tournament.age_groups?.length" class="text-sm">Age groups: {{ tournament.age_groups.join(', ') }}</p>
          <p v-if="tournament.skill_levels?.length" class="text-sm">Skill levels: {{ tournament.skill_levels.join(', ') }}</p>
          <p v-if="tournament.registration" class="text-sm">Registration: {{ tournament.registration }}</p>
          <p v-if="tournament.details" class="text-sm">{{ tournament.details }}</p>
          <p class="text-sm text-gray-500">{{ eventKindLabel(tournament) }} ID: {{ tournament.join_code }}</p>
          <FollowCount kind="tournament" :target-id="tournament.id" />
        </div>
        <TournamentFeed v-if="tournament.event_kind === 'training'" :tournament-id="tournament.id" :can-post="assignmentStore.isTournamentStaff" :event-kind="tournament.event_kind" />
        <InquiryList v-if="assignmentStore.isTournamentStaff && tournament.event_kind === 'training'" kind="tournament" :owner-id="tournament.id" :event-kind="tournament.event_kind" />

        <template v-if="tournament.event_kind !== 'training'">
          <div
            ref="homeTabList"
            class="flex flex-nowrap gap-1 overflow-x-auto overscroll-x-contain border-b border-gray-200 dark:border-slate-700 -mx-1 px-1"
            data-testid="tournament-home-tabs"
            role="tablist"
            aria-label="Tournament home"
          >
            <button
              v-for="tab in homeTabs"
              :key="tab.id"
              type="button"
              role="tab"
              class="shrink-0 px-3 py-2 text-sm font-medium border-b-2 -mb-px whitespace-nowrap"
              :class="homeTab === tab.id
                ? 'border-primary-600 text-primary-700 dark:text-primary-300'
                : 'border-transparent text-gray-600 dark:text-gray-300'"
              :aria-selected="homeTab === tab.id"
              :data-testid="`tournament-home-tab-${tab.id}`"
              @click="selectHomeTab(tab.id)"
            >
              {{ tab.label }}
            </button>
          </div>

          <div v-if="homeTab === 'feed'" data-testid="tournament-home-panel-feed">
            <TournamentFeed
              :tournament-id="tournament.id"
              :can-post="assignmentStore.isTournamentStaff"
              :event-kind="tournament.event_kind"
            />
          </div>

          <TournamentTeamThreads
            v-if="homeTab === 'threads' && assignmentStore.isStaff"
            :tournament-id="tournament.id"
          />

          <div v-if="homeTab === 'inquiries' && assignmentStore.isTournamentStaff" class="space-y-3" data-testid="tournament-inquiry-register">
            <p class="text-sm text-gray-600 dark:text-gray-300">Reply in the staff thread, then register the team into an age group. The team's level stays visible when a division is assigned later.</p>
            <InquiryList kind="tournament" :owner-id="tournament.id" event-kind="tournament" pre-registration-only />
            <div v-for="post in inquiryTeams" :key="post.id" class="card flex flex-col sm:flex-row sm:items-center gap-2">
              <p class="text-sm flex-1">{{ post.teamName }} · {{ post.ageGroup || 'Age not set' }} {{ genderLabel(post.gender) }} {{ post.skillLevel || '' }}</p>
              <p v-if="registrationGenderMismatch(tournament.gender, post.gender)" class="text-xs text-amber-700 dark:text-amber-300">Gender does not match this tournament.</p>
              <select v-model="registerAge[post.teamId]" class="input-field sm:w-40">
                <option value="">Age group</option>
                <option v-for="age in inquiryAgeChoices(post)" :key="age" :value="age">{{ age }}</option>
              </select>
              <button type="button" class="btn btn-primary text-sm" :disabled="!registerAge[post.teamId]" @click="registerInquiryTeam(post.teamId)">Register</button>
            </div>
          </div>
        </template>
        <TournamentHomePanel
          v-if="tournament.event_kind !== 'training'"
          :tournament-id="tournament.id"
          :tournament-name="tournament.name"
          :sport-name="tournament.sports?.name || ''"
          :age-groups="tournament.age_groups || []"
          :tournament-gender="tournament.gender || ''"
          :can-manage="assignmentStore.isTournamentStaff"
        />
      </template>

      <template v-else-if="team">
        <div v-if="team.listing_status === 'unofficial'" class="card space-y-3 border-amber-300 bg-amber-50 dark:bg-amber-950/30" data-testid="unofficial-assignment-warning">
          <p class="text-sm text-amber-900 dark:text-amber-100">This unofficial team must be resolved before it can rank, appear in Discover, or take a public page.</p>
          <router-link to="/assignments" class="btn btn-primary text-sm inline-flex">Resolve teams</router-link>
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
              <p class="text-sm text-gray-600 dark:text-gray-300">Your role: {{ assignmentStore.currentRole }}</p>
            </div>
            <button
              v-if="assignmentStore.isStaff"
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
            <div class="pt-2 border-t border-gray-100 dark:border-slate-700">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Next event</p>
              <p v-if="!nextEvent" class="text-sm text-gray-600 dark:text-gray-300">No upcoming event.</p>
              <div v-else>
                <p class="text-sm font-semibold text-gray-900 dark:text-gray-100">{{ nextEventLabel }}</p>
                <p class="text-sm text-gray-600 dark:text-gray-300">{{ nextEvent.date }} {{ nextEvent.time || '' }}</p>
              </div>
            </div>
            <div class="pt-2 border-t border-gray-100 dark:border-slate-700" data-testid="recent-games">
              <p class="text-xs font-medium uppercase tracking-wide text-gray-500">Recent games</p>
              <div v-if="recentGames.length" class="space-y-3 mt-2">
                <div v-for="game in recentGames" :key="game.id">
                  <p class="text-sm font-medium">{{ game.date }}</p>
                  <p class="text-sm font-medium">{{ game.opponent_name }}</p>
                  <p class="text-sm text-gray-600 dark:text-gray-300" data-testid="recent-game-result">{{ recentGameResultLabel(game) }}</p>
                </div>
              </div>
              <p v-else class="text-sm text-gray-600 dark:text-gray-300 mt-1">No recent games.</p>
            </div>
          </div>
        </div>

        <div
          ref="homeTabList"
          class="flex flex-nowrap gap-1 overflow-x-auto overscroll-x-contain border-b border-gray-200 dark:border-slate-700 -mx-1 px-1"
          data-testid="team-home-tabs"
          role="tablist"
          aria-label="Team home"
        >
          <button
            v-for="tab in homeTabs"
            :key="tab.id"
            type="button"
            role="tab"
            class="shrink-0 px-3 py-2 text-sm font-medium border-b-2 -mb-px whitespace-nowrap"
            :class="homeTab === tab.id
              ? 'border-primary-600 text-primary-700 dark:text-primary-300'
              : 'border-transparent text-gray-600 dark:text-gray-300'"
            :aria-selected="homeTab === tab.id"
            :data-testid="`team-home-tab-${tab.id}`"
            @click="selectHomeTab(tab.id)"
          >
            {{ tab.label }}
          </button>
        </div>

        <div v-if="homeTab === 'feed'" data-testid="team-home-panel-feed">
          <TeamFeed :team-id="team.id" :official="team.listing_status !== 'unofficial'" />
        </div>

        <div v-if="homeTab === 'promotions' && assignmentStore.isStaff" ref="promotionRoot" class="card space-y-3" data-testid="promotion-queue">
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

        <InquiryList v-if="homeTab === 'inquiries' && assignmentStore.isStaff" kind="team" :owner-id="team.id" />

        <TeamFollowers v-if="homeTab === 'followers' && assignmentStore.isStaff" :team-id="team.id" />

        <div v-if="homeTab === 'join' && assignmentStore.isStaff" class="card space-y-3" data-testid="join-requests">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Join requests</h2>
          <div v-for="request in assignmentStore.joinRequests" :key="request.id" class="flex items-center justify-between gap-3">
            <p class="text-sm">{{ request.requested_role }} {{ request.player_first_name || 'Player' }} {{ request.player_last_name || '' }}</p>
            <div class="flex gap-2">
              <button type="button" class="btn btn-primary text-sm" @click="review(request.id, true)">Approve</button>
              <button type="button" class="btn btn-secondary text-sm" @click="review(request.id, false)">Decline</button>
            </div>
          </div>
          <p v-if="!assignmentStore.joinRequests.length" class="text-sm text-gray-600 dark:text-gray-300">No pending requests.</p>
        </div>

        <div v-if="homeTab === 'staff'" class="card space-y-4" data-testid="team-staff-panel">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Staff</h2>
          <p v-if="!staffReady" class="text-sm text-gray-600 dark:text-gray-300">Loading staff...</p>
          <div v-for="person in staffReady ? currentStaff : []" :key="person.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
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
                @click="removeStaff(person)"
              >
                Remove
              </button>
            </div>
          </div>
          <form v-if="assignmentStore.isStaff" class="space-y-3 pt-2" @submit.prevent="inviteStaff">
            <label class="block text-sm font-medium" for="staff-email">Staff email</label>
            <input id="staff-email" v-model="staffInvite.email" type="email" required class="input-field" />
            <label class="block text-sm font-medium" for="staff-role">Role</label>
            <select id="staff-role" v-model="staffInvite.role" class="input-field">
              <option v-for="role in staffRoleOptions" :key="role" :value="role">{{ role }}</option>
            </select>
            <button type="submit" class="btn btn-primary">Invite staff</button>
            <p v-if="staffInviteLink" class="text-xs break-all text-gray-600 dark:text-gray-300">They join by signing in with the invited email. {{ staffInviteLink }}</p>
            <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" @click="copyStaffInvite">Copy invite link</button>
          </form>
        </div>

      </template>

      <div v-if="assignmentStore.assignmentOpen && assignmentStore.currentKind === 'tournament' && assignmentStore.isTournamentStaff" class="card space-y-4">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Staff</h2>
        </div>
        <p v-if="!staffReady" class="text-sm text-gray-600 dark:text-gray-300">Loading staff...</p>
        <div v-for="person in staffReady ? currentStaff : []" :key="person.id" class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div class="flex items-center gap-3 min-w-0">
            <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
            <div class="min-w-0">
              <p class="font-medium text-gray-900 dark:text-gray-100 truncate">{{ person.display_name }}</p>
              <p class="text-xs text-gray-500">{{ person.role }}</p>
            </div>
          </div>
          <div class="flex flex-wrap gap-2">
            <button
              v-if="canRemoveStaff(person)"
              type="button"
              class="btn text-sm bg-red-100 text-red-700"
              @click="removeStaff(person)"
            >
              Remove
            </button>
          </div>
        </div>

        <form v-if="assignmentStore.isTournamentStaff" class="space-y-3 pt-2" @submit.prevent="inviteStaff">
          <label class="block text-sm font-medium" for="tournament-staff-email">Staff email</label>
          <input id="tournament-staff-email" v-model="staffInvite.email" type="email" required class="input-field" />
          <label class="block text-sm font-medium" for="tournament-staff-role">Role</label>
          <select id="tournament-staff-role" v-model="staffInvite.role" class="input-field">
            <option v-for="role in staffRoleOptions" :key="role" :value="role">{{ role }}</option>
          </select>
          <button type="submit" class="btn btn-primary">Invite staff</button>
          <p v-if="staffInviteLink" class="text-xs break-all text-gray-600 dark:text-gray-300">They join by signing in with the invited email. {{ staffInviteLink }}</p>
          <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" @click="copyStaffInvite">Copy invite link</button>
        </form>
      </div>

    </div>

    <TeamEditorModal v-if="editTeam && team" :team="team" :back-label="team.name" @close="editTeam = false" @saved="reload" />
    <TournamentEditorModal v-if="editTournament && tournament" :tournament="tournament" :back-label="tournament.name" @close="editTournament = false" @saved="reload" />
  </div>
</template>

<script setup>
import { computed, nextTick, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useAssignmentStore } from '../stores/assignments.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useScheduleStore } from '../stores/schedule.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useFollowStore } from '../stores/follows.js'
import { useRankingsStore } from '../stores/rankings.js'
import { useFeedStore } from '../stores/feeds.js'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import FollowCount from '../components/FollowCount.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import UserAvatar from '../components/UserAvatar.vue'
import TeamEditorModal from '../components/TeamEditorModal.vue'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import TeamFeed from '../components/TeamFeed.vue'
import { feedBodyPlain } from '../utils/feedBody.js'
import TeamFollowers from '../components/TeamFollowers.vue'
import TournamentFeed from '../components/TournamentFeed.vue'
import TournamentHomePanel from '../components/TournamentHomePanel.vue'
import TournamentTeamThreads from '../components/TournamentTeamThreads.vue'
import InquiryList from '../components/InquiryList.vue'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import { getSportAgeGroups } from '../data/sportOptions.js'
import { genderLabel, registrationGenderMismatch } from '../data/teamGender.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { eventKindLabel } from '../utils/eventKind.js'
import { teamRatingLabel } from '../data/teamRating.js'
import { supabase } from '../config/supabase.js'
import { recentGameResultLabel as formatRecentGameResult, resolveRecentGameResult } from '../utils/gameResult.js'

const { teamsCrumb, assignmentLabel } = usePageBreadcrumbs()
const assignmentStore = useAssignmentStore()
const followStore = useFollowStore()
const rankingsStore = useRankingsStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const scheduleStore = useScheduleStore()
const tournamentStore = useTournamentStore()
const feedStore = useFeedStore()
const manage = useTournamentManageStore()
const registerAge = reactive({})
const inquiryTeamDetails = ref({})

const editTeam = ref(false)
const editTournament = ref(false)
const staffInvite = reactive({ email: '', role: 'coach' })
const staffInviteLink = ref('')
const rankingReady = ref(false)
const staffReady = ref(false)
const teamMessages = ref({ public_message: '', private_message: '' })
const homeTab = ref('feed')
const homeTabList = ref(null)
const profileDetailsOpen = ref(false)
const opponentSidesByGameId = ref({})
const opponentStatusById = ref({})

const team = computed(() => viewingAsTeamStore.selectedTeam)
const ratingLabel = computed(() => {
  const live = rankingsStore.ownRanking
  return teamRatingLabel(rankingReady.value && live && live.id === team.value?.id ? live.rating : team.value?.rating)
})
const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const currentStaff = computed(() => assignmentStore.currentKind === 'tournament' ? assignmentStore.tournamentStaff : assignmentStore.staff)
const staffRoleOptions = computed(() => assignmentStore.currentKind === 'tournament' ? ['director', 'staff'] : ['manager', 'coach'])
const homeTabs = computed(() => {
  if (assignmentStore.currentKind === 'tournament') {
    const tabs = [{ id: 'feed', label: 'Feed' }]
    if (assignmentStore.isStaff) tabs.push({ id: 'threads', label: 'Team threads' })
    if (assignmentStore.isTournamentStaff) tabs.push({ id: 'inquiries', label: 'Inquiries' })
    return tabs
  }
  const tabs = [{ id: 'feed', label: 'Feed' }]
  if (assignmentStore.isStaff) {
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

const inquiryTeams = computed(() => {
  const seen = new Set(manage.registrations.filter(row => row.status === 'registered').map(row => row.team_id))
  const rows = []
  for (const post of feedStore.inquiries) {
    const teamId = post.from_kind === 'team' ? post.from_id : (post.owner_kind === 'team' ? post.owner_id : null)
    const teamName = post.from_kind === 'team' ? post.from_name : post.owner_name
    if (!teamId || seen.has(teamId) || rows.some(row => row.teamId === teamId)) continue
    const details = inquiryTeamDetails.value[teamId] || {}
    rows.push({
      id: post.id,
      teamId,
      teamName: teamName || 'Team',
      ageGroup: details.age_group || '',
      gender: details.gender || '',
      skillLevel: details.skill_level || ''
    })
  }
  return rows
})

const inquiryAgeChoices = (post) => {
  const sportAges = getSportAgeGroups(tournament.value?.sports?.name || '')
  const advertised = tournament.value?.age_groups || []
  return [...new Set([post.ageGroup, ...advertised, ...sportAges].filter(Boolean))]
}

const loadInquiryTeamDetails = async () => {
  const ids = [...new Set(inquiryTeams.value.map(row => row.teamId))]
  if (!ids.length) {
    inquiryTeamDetails.value = {}
    return
  }
  const { data, error } = await supabase
    .from('teams')
    .select('id, age_group, gender, skill_level')
    .in('id', ids)
  if (error) {
    console.error('Error loading inquiry teams:', error)
    return
  }
  const next = {}
  for (const row of data || []) next[row.id] = row
  inquiryTeamDetails.value = next
  for (const row of inquiryTeams.value) {
    if (!registerAge[row.teamId]) registerAge[row.teamId] = row.ageGroup || next[row.teamId]?.age_group || ''
  }
}

const inquiryTeamId = (post) => (post?.from_kind === 'team' ? post.from_id : (post?.owner_kind === 'team' ? post.owner_id : null))

const registerInquiryTeam = async (teamId) => {
  const result = await manage.registerTeam(tournament.value.id, teamId, registerAge[teamId])
  if (!result.error) await feedStore.loadTournamentHomeFeed(tournament.value.id)
}

const scrollTabIntoView = async (tabId) => {
  await nextTick()
  const tab = homeTabList.value?.querySelector(`[data-testid="team-home-tab-${tabId}"], [data-testid="tournament-home-tab-${tabId}"]`)
  tab?.scrollIntoView({ inline: 'nearest', block: 'nearest' })
}

const selectHomeTab = async (tabId) => {
  if (feedStore.target?.surface === 'home') feedStore.clearTarget()
  homeTab.value = tabId
  await scrollTabIntoView(tabId)
}

const homeTarget = () => {
  const target = feedStore.target
  if (target?.surface !== 'home' || target.kind !== assignmentStore.currentKind) return null
  const ownerId = target.kind === 'tournament' ? viewingAsTeamStore.selectedTournamentId : viewingAsTeamStore.selectedTeamId
  return target.ownerId === ownerId ? target : null
}

const targetTab = () => {
  const target = homeTarget()
  if (!target) return 'feed'
  if (target.kind === 'tournament') {
    if (target.section === 'inquiries' || target.section === 'threads') {
      const post = feedStore.inquiries.find(item => item.id === target.postId)
      const teamId = inquiryTeamId(post)
      const registered = teamId && manage.registrations.some(row => row.status === 'registered' && row.team_id === teamId)
      if (registered && assignmentStore.isStaff) return 'threads'
      if (assignmentStore.isTournamentStaff) return 'inquiries'
      if (assignmentStore.isStaff) return 'threads'
    }
    return homeTabs.value.some(tab => tab.id === target.section) ? target.section : 'feed'
  }
  if (target.kind !== 'team') return 'feed'
  return homeTabs.value.some(tab => tab.id === target.section) ? target.section : 'feed'
}

const showTargetTab = async () => {
  const tabId = targetTab()
  homeTab.value = tabId
  await nextTick()
  const list = homeTabList.value
  const tab = list?.querySelector(`[data-testid="team-home-tab-${tabId}"], [data-testid="tournament-home-tab-${tabId}"]`)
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
  if (assignmentStore.currentKind === 'tournament' && !assignmentStore.isTournamentStaff) return false
  if (!assignmentStore.isStaff) return false
  if (assignmentStore.currentKind === 'team' && person.role === 'manager' && !assignmentStore.isManager) return false
  return true
}

const inviteStaff = async () => {
  const result = await assignmentStore.inviteStaff({
    teamId: assignmentStore.currentKind === 'team' ? team.value?.id : null,
    tournamentId: assignmentStore.currentKind === 'tournament' ? tournament.value?.id : null,
    email: staffInvite.email,
    role: staffInvite.role
  })
  if (!result.error && result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/assignments')}`
    staffInvite.email = ''
  }
}

const copyStaffInvite = async () => {
  if (!staffInviteLink.value) return
  await navigator.clipboard.writeText(staffInviteLink.value)
}

const removeStaff = async (person) => {
  if (assignmentStore.currentKind === 'tournament') await assignmentStore.removeTournamentStaff(person)
  else await assignmentStore.removeTeamStaff(person)
}

const review = async (id, approve) => {
  await assignmentStore.reviewJoin(id, approve)
  await assignmentStore.loadJoinRequests(team.value?.id)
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
  editTournament.value = false
  homeTab.value = targetTab()
  profileDetailsOpen.value = false
  rankingReady.value = false
  staffReady.value = false
  await assignmentStore.loadAll()
  if (viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTournament) {
    await tournamentStore.loadTournament(viewingAsTeamStore.selectedTournamentId)
  }
  if (homeTarget()) await showTargetTab()
  if (team.value?.id) {
    const teamId = team.value.id
    const token = feedStore.target?.token
    await Promise.all([
      scheduleStore.loadTeamSchedule(teamId).then(() => loadOpponentResults(teamId, scheduleStore.games)),
      assignmentStore.loadStaffForTeam(teamId).finally(() => { staffReady.value = true }),
      assignmentStore.loadJoinRequests(teamId),
      followStore.loadFollowCounts('team', [teamId]),
      feedStore.loadTeamFeed(teamId).then(() => promotionTarget.settle(token)),
      rankingsStore.loadOwnRanking(teamId).finally(() => { rankingReady.value = true }),
      loadTeamMessages(teamId)
    ])
  }
  if (tournament.value?.id) {
    await assignmentStore.loadStaffForTournament(tournament.value.id)
    staffReady.value = true
    await followStore.loadFollowCounts('tournament', [tournament.value.id])
    if (tournament.value.event_kind !== 'training' && homeTarget()) {
      await Promise.all([
        manage.loadRegistrations(tournament.value.id),
        assignmentStore.isStaff ? feedStore.loadInquiries('tournament', tournament.value.id) : Promise.resolve()
      ])
      homeTab.value = targetTab()
      await showTargetTab()
    }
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
watch(() => [viewingAsTeamStore.selectedTeamId, viewingAsTeamStore.selectedTournamentId], reload)
watch(() => feedStore.inquiries.map(post => post.id).join(','), () => {
  if (assignmentStore.currentKind === 'tournament') loadInquiryTeamDetails()
})
watch(() => feedStore.target?.token, async () => {
  const target = homeTarget()
  if (!target) return
  if (target.kind === 'tournament' && tournament.value?.id) {
    await Promise.all([
      manage.loadRegistrations(tournament.value.id),
      assignmentStore.isStaff ? feedStore.loadInquiries('tournament', tournament.value.id) : Promise.resolve()
    ])
  }
  await showTargetTab()
})
onUnmounted(() => {
  unmounted = true
  if (feedStore.target?.surface === 'home') feedStore.clearTarget()
  rankingsStore.unsubscribeFromRankingUpdates()
})
</script>

<style scoped>
.dashboard-tile {
  @apply bg-gray-50 dark:bg-slate-900 rounded-xl p-4 border border-gray-200 dark:border-slate-700;
}
</style>
