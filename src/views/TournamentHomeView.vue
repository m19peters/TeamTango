<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-2 space-y-2 md:py-6 md:space-y-6 overflow-x-hidden">
      <Breadcrumbs class="md:-mb-3" :parents="[tournamentsCrumb]" :current="assignmentLabel" />
      <template v-if="tournament">
        <div class="card space-y-3">
          <div class="flex items-start justify-between gap-3">
            <div>
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ tournament.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.sports?.name || 'Sport not set' }}</p>
              <p v-if="tournament.event_kind !== 'training' && genderLabel(tournament.gender)" class="text-sm text-gray-600 dark:text-gray-300">{{ genderLabel(tournament.gender) }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ tournament.start_date }} to {{ tournament.end_date }}</p>
              <p v-if="tournament.published === false" class="text-sm font-medium text-amber-700 dark:text-amber-300" data-testid="tournament-unpublished">{{ membership.isTournamentStaff ? 'Unpublished. Edit to publish.' : 'Unpublished' }}</p>
            </div>
            <button v-if="membership.isTournamentStaff" type="button" class="btn btn-secondary text-sm" @click="editTournament = true">Edit</button>
          </div>
          <p v-if="tournament.venue || tournament.city" class="text-sm">{{ [tournament.venue, tournament.city, tournament.state].filter(Boolean).join(', ') }}</p>
          <p v-if="tournament.age_groups?.length" class="text-sm">Age groups: {{ tournament.age_groups.join(', ') }}</p>
          <p v-if="tournament.skill_levels?.length" class="text-sm">Skill levels: {{ tournament.skill_levels.join(', ') }}</p>
          <p v-if="tournament.registration" class="text-sm">Registration: {{ tournament.registration }}</p>
          <p v-if="tournament.details" class="text-sm">{{ tournament.details }}</p>
          <p class="text-sm text-gray-500">{{ eventKindLabel(tournament) }} ID: {{ tournament.join_code }}</p>
          <FollowCount kind="tournament" :target-id="tournament.id" />
        </div>
        <TournamentFeed v-if="tournament.event_kind === 'training'" :tournament-id="tournament.id" :can-post="membership.isTournamentStaff" :event-kind="tournament.event_kind" />
        <InquiryList v-if="membership.isTournamentStaff && tournament.event_kind === 'training'" kind="tournament" :owner-id="tournament.id" :event-kind="tournament.event_kind" />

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
              :can-post="membership.isTournamentStaff"
              :event-kind="tournament.event_kind"
            />
          </div>

          <TournamentTeamThreads
            v-if="homeTab === 'threads' && membership.isStaff"
            :tournament-id="tournament.id"
          />

          <div v-if="homeTab === 'inquiries' && membership.isTournamentStaff" class="space-y-3" data-testid="tournament-inquiry-register">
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
          :can-manage="membership.isTournamentStaff"
        />
      </template>

      <div v-if="membership.isTournamentStaff" class="card space-y-4">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Staff</h2>
        </div>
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

        <form v-if="membership.isTournamentStaff" class="space-y-3 pt-2" @submit.prevent="inviteStaff">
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

    <TournamentEditorModal v-if="editTournament && tournament" :tournament="tournament" :back-label="tournament.name" @close="editTournament = false" @saved="reload" />
  </div>
</template>

<script setup>
import { computed, nextTick, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { loadMemberships } from '../stores/memberships.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentStore } from '../stores/tournaments.js'
import { useFollowStore } from '../stores/follows.js'
import { useFeedStore } from '../stores/feeds.js'
import FollowCount from '../components/FollowCount.vue'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import UserAvatar from '../components/UserAvatar.vue'
import TournamentEditorModal from '../components/TournamentEditorModal.vue'
import TournamentFeed from '../components/TournamentFeed.vue'
import TournamentHomePanel from '../components/TournamentHomePanel.vue'
import TournamentTeamThreads from '../components/TournamentTeamThreads.vue'
import InquiryList from '../components/InquiryList.vue'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import { getSportAgeGroups } from '../data/sportOptions.js'
import { genderLabel, registrationGenderMismatch } from '../data/teamGender.js'
import { eventKindLabel } from '../utils/eventKind.js'
import { supabase } from '../config/supabase.js'

const { tournamentsCrumb, assignmentLabel } = usePageBreadcrumbs()
const membership = useTournamentMembershipStore()
const followStore = useFollowStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const tournamentStore = useTournamentStore()
const feedStore = useFeedStore()
const manage = useTournamentManageStore()
const registerAge = reactive({})
const inquiryTeamDetails = ref({})

const editTournament = ref(false)
const staffInvite = reactive({ email: '', role: 'staff' })
const staffInviteLink = ref('')
const staffReady = ref(false)
const homeTab = ref('feed')
const homeTabList = ref(null)

const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const staffRoleOptions = ['director', 'staff']
const homeTabs = computed(() => {
  const tabs = [{ id: 'feed', label: 'Feed' }]
  if (membership.isStaff) tabs.push({ id: 'threads', label: 'Team threads' })
  if (membership.isTournamentStaff) tabs.push({ id: 'inquiries', label: 'Inquiries' })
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
  const tab = homeTabList.value?.querySelector(`[data-testid="tournament-home-tab-${tabId}"]`)
  tab?.scrollIntoView({ inline: 'nearest', block: 'nearest' })
}

const selectHomeTab = async (tabId) => {
  if (feedStore.target?.surface === 'home') feedStore.clearTarget()
  homeTab.value = tabId
  await scrollTabIntoView(tabId)
}

const homeTarget = () => {
  const target = feedStore.target
  if (target?.surface !== 'home' || target.kind !== 'tournament') return null
  return target.ownerId === viewingAsTeamStore.selectedTournamentId ? target : null
}

const targetTab = () => {
  const target = homeTarget()
  if (!target) return 'feed'
  if (target.section === 'inquiries' || target.section === 'threads') {
    const post = feedStore.inquiries.find(item => item.id === target.postId)
    const teamId = inquiryTeamId(post)
    const registered = teamId && manage.registrations.some(row => row.status === 'registered' && row.team_id === teamId)
    if (registered && membership.isStaff) return 'threads'
    if (membership.isTournamentStaff) return 'inquiries'
    if (membership.isStaff) return 'threads'
  }
  return homeTabs.value.some(tab => tab.id === target.section) ? target.section : 'feed'
}

const showTargetTab = async () => {
  const tabId = targetTab()
  homeTab.value = tabId
  await nextTick()
  const list = homeTabList.value
  const tab = list?.querySelector(`[data-testid="tournament-home-tab-${tabId}"]`)
  if (list && tab) list.scrollLeft = Math.max(0, tab.offsetLeft - list.offsetLeft - 4)
}

const canRemoveStaff = () => membership.isTournamentStaff

const inviteStaff = async () => {
  const result = await membership.inviteStaff(tournament.value?.id, staffInvite.email, staffInvite.role)
  if (!result.error && result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/tournaments')}`
    staffInvite.email = ''
  }
}

const copyStaffInvite = async () => {
  if (!staffInviteLink.value) return
  await navigator.clipboard.writeText(staffInviteLink.value)
}

const removeStaff = async (person) => {
  await membership.removeStaff(person)
}

const loadTargetContext = (tournamentId) => Promise.all([
  manage.loadRegistrations(tournamentId),
  membership.isStaff ? feedStore.loadInquiries('tournament', tournamentId) : Promise.resolve()
])

const reload = async () => {
  editTournament.value = false
  homeTab.value = targetTab()
  staffReady.value = false
  await loadMemberships()
  if (viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTournament) {
    await tournamentStore.loadTournament(viewingAsTeamStore.selectedTournamentId)
  }
  if (homeTarget()) await showTargetTab()
  if (tournament.value?.id) {
    await membership.loadStaff(tournament.value.id)
    staffReady.value = true
    await followStore.loadFollowCounts('tournament', [tournament.value.id])
    if (tournament.value.event_kind !== 'training' && homeTarget()) {
      await loadTargetContext(tournament.value.id)
      await showTargetTab()
    }
  }
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTournamentId, (tournamentId) => {
  if (tournamentId) reload()
})
watch(() => feedStore.inquiries.map(post => post.id).join(','), loadInquiryTeamDetails)
watch(() => feedStore.target?.token, async () => {
  if (!homeTarget()) return
  if (tournament.value?.id) await loadTargetContext(tournament.value.id)
  await showTargetTab()
})
onUnmounted(() => {
  if (feedStore.target?.surface === 'home' && feedStore.target.kind === 'tournament') feedStore.clearTarget()
})
</script>
