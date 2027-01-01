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
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ formatTournamentDateRange(tournament.start_date, tournament.end_date) }}</p>
              <p v-if="tournament.published === false" class="text-sm font-medium text-amber-700 dark:text-amber-300" data-testid="tournament-unpublished">{{ membership.isTournamentStaff ? 'Unpublished. Edit to publish.' : 'Unpublished' }}</p>
            </div>
            <button v-if="membership.isTournamentStaff" type="button" class="btn btn-secondary text-sm" @click="editTournament = true">Edit</button>
          </div>
          <p v-if="tournament.venue || tournament.city" class="text-sm">{{ [tournament.venue, tournament.city, tournament.state].filter(Boolean).join(', ') }}</p>
          <p v-if="tournament.age_groups?.length" class="text-sm">Age groups: {{ tournament.age_groups.join(', ') }}</p>
          <p v-if="tournament.skill_levels?.length" class="text-sm">Skill levels: {{ tournament.skill_levels.join(', ') }}</p>
          <p v-if="tournament.registration" class="text-sm">Registration: {{ tournament.registration }}</p>
          <template v-if="tournament.event_kind !== 'training' && !membership.isPlayerSide && (tournament.full_amount || tournament.deposit_amount)">
            <p class="text-sm" data-testid="tournament-home-deposit">Deposit: {{ formatMoney(tournament.deposit_amount) }}</p>
            <p class="text-sm" data-testid="tournament-home-full">Full amount: {{ formatMoney(tournament.full_amount) }}</p>
            <p v-if="tournament.balance_due_date" class="text-sm" data-testid="tournament-home-due">Full amount due: {{ formatTournamentDate(tournament.balance_due_date) }}</p>
          </template>
          <p v-if="tournament.details" class="text-sm">{{ tournament.details }}</p>
          <p class="text-sm text-gray-500">{{ eventKindLabel(tournament) }} ID: {{ tournament.join_code }}</p>
          <FollowCount kind="tournament" :target-id="tournament.id" />
        </div>
        <TournamentFeed v-if="tournament.event_kind === 'training'" :tournament-id="tournament.id" :can-post="membership.isTournamentStaff" :event-kind="tournament.event_kind" />
        <InquiryList v-if="membership.isTournamentStaff && tournament.event_kind === 'training'" kind="tournament" :owner-id="tournament.id" :event-kind="tournament.event_kind" />

        <template v-if="tournament.event_kind !== 'training'">
          <HomeTabRow
            ref="homeTabRow"
            :tabs="homeTabs"
            :model-value="homeTab"
            label="Tournament home"
            testid="tournament-home-tabs"
            tab-prefix="tournament-home-tab"
            @update:model-value="selectHomeTab"
          />

          <div v-if="homeTab === 'feed'" data-testid="tournament-home-panel-feed">
            <TournamentFeed
              :tournament-id="tournament.id"
              :can-post="membership.isTournamentStaff"
              :event-kind="tournament.event_kind"
              :sport-name="tournament.sports?.name || ''"
            />
          </div>

          <TournamentInquiries
            v-if="homeTab === 'inquiries' && membership.isTournamentStaff"
            :tournament-id="tournament.id"
            :sport-name="tournament.sports?.name || ''"
            :age-groups="tournament.age_groups || []"
            :tournament-gender="tournament.gender || ''"
          />

          <TournamentHomePanel
            v-if="homeTab === 'teams'"
            :tournament-id="tournament.id"
            :tournament-name="tournament.name"
            :sport-name="tournament.sports?.name || ''"
            :age-groups="tournament.age_groups || []"
            :tournament-gender="tournament.gender || ''"
            :can-manage="membership.isTournamentStaff"
          />
        </template>
      </template>

      <div v-if="membership.isTournamentStaff && (tournament?.event_kind === 'training' || homeTab === 'staff')" class="card space-y-4" data-testid="tournament-staff-panel">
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
              @click="staffToRemove = person"
            >
              Remove
            </button>
          </div>
        </div>

        <form v-if="membership.isTournamentStaff" class="space-y-3 pt-2" novalidate @submit.prevent="inviteStaff">
          <FormLabel html-for="tournament-staff-email" required>Staff email</FormLabel>
          <input id="tournament-staff-email" v-model="staffInvite.email" type="email" class="input-field" />
          <FormError :message="staffInviteError" testid="tournament-staff-invite-error" />
          <FormLabel html-for="tournament-staff-role" required>Role</FormLabel>
          <select id="tournament-staff-role" v-model="staffInvite.role" class="input-field">
            <option v-for="role in staffRoleOptions" :key="role" :value="role">{{ role }}</option>
          </select>
          <button type="submit" class="btn btn-primary">Invite staff</button>
          <p v-if="staffInviteLink" class="text-sm text-gray-600 dark:text-gray-300">They join by signing in with the invited email. TeamTango does not send that email.</p>
          <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" @click="copyStaffInvite">Copy invite link</button>
        </form>
      </div>

    </div>

    <TournamentEditorModal v-if="editTournament && tournament" :tournament="tournament" :back-label="tournament.name" @close="editTournament = false" @saved="reload" />
    <ConfirmDialog
      v-if="staffToRemove"
      title="Remove staff?"
      :message="`${staffToRemove.display_name} will leave this tournament's staff.`"
      :parents="[{ label: 'Staff', onClick: () => { staffToRemove = null } }]"
      current="Remove staff"
      confirm-label="Remove"
      danger
      :busy="removingStaff"
      confirm-testid="confirm-remove-tournament-staff"
      @cancel="staffToRemove = null"
      @confirm="confirmRemoveStaff"
    />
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
import TournamentInquiries from '../components/TournamentInquiries.vue'
import InquiryList from '../components/InquiryList.vue'
import HomeTabRow from '../components/HomeTabRow.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import { genderLabel } from '../data/teamGender.js'
import { eventKindLabel } from '../utils/eventKind.js'
import { formatMoney } from '../services/assignmentPayments.js'
import { formatTournamentDate, formatTournamentDateRange } from '../utils/tournamentDates.js'

const { tournamentsCrumb, assignmentLabel } = usePageBreadcrumbs()
const membership = useTournamentMembershipStore()
const followStore = useFollowStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const tournamentStore = useTournamentStore()
const feedStore = useFeedStore()
const manage = useTournamentManageStore()

const editTournament = ref(false)
const staffInvite = reactive({ email: '', role: 'staff' })
const staffInviteLink = ref('')
const staffInviteError = ref('')
const staffToRemove = ref(null)
const removingStaff = ref(false)
const staffReady = ref(false)
const homeTab = ref('feed')
const homeTabRow = ref(null)
const homeTabList = computed(() => homeTabRow.value?.list || null)

const tournament = computed(() => viewingAsTeamStore.selectedTournament)
const staffRoleOptions = ['director', 'staff']
const homeTabs = computed(() => {
  const tabs = [{ id: 'feed', label: 'Feed' }]
  if (membership.isTournamentStaff) tabs.push({ id: 'inquiries', label: 'Inquiries' })
  tabs.push({ id: 'teams', label: 'Teams' })
  if (membership.isTournamentStaff) tabs.push({ id: 'staff', label: 'Staff' })
  return tabs
})

const inquiryTeamId = (post) => (post?.from_kind === 'team' ? post.from_id : (post?.owner_kind === 'team' ? post.owner_id : null))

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
  if (target.section === 'inquiries') {
    const post = feedStore.inquiries.find(item => item.id === target.postId)
    const teamId = inquiryTeamId(post)
    const known = teamId && manage.registrations.some(row => row.tournament_id === target.ownerId && row.team_id === teamId)
    if (known || !membership.isTournamentStaff) {
      // Inquiries with registered teams live in the Feed.
      feedStore.setTarget({ kind: target.kind, ownerId: target.ownerId, postId: target.postId, replyId: target.replyId, surface: 'home', section: 'feed' })
      return 'feed'
    }
    return 'inquiries'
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

const canRemoveStaff = (person) => {
  if (!membership.isTournamentStaff) return false
  if (person.role === 'director') {
    const directors = membership.staff.filter(row => row.role === 'director')
    return directors.length > 1
  }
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
  const result = await membership.inviteStaff(tournament.value?.id, staffInvite.email, staffInvite.role)
  if (result.error) {
    staffInviteError.value = result.error.message || 'Could not create the staff invite.'
    return
  }
  if (result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/tournaments')}`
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

const loadTargetContext = (tournamentId) => Promise.all([
  manage.loadRegistrations(tournamentId),
  membership.isStaff ? feedStore.loadInquiries('tournament', tournamentId) : Promise.resolve()
])

const reload = async () => {
  editTournament.value = false
  homeTab.value = 'feed'
  staffReady.value = false
  await loadMemberships()
  if (viewingAsTeamStore.selectedTournamentId && !viewingAsTeamStore.selectedTournament) {
    await tournamentStore.loadTournament(viewingAsTeamStore.selectedTournamentId)
  }
  if (homeTarget() && homeTarget().section !== 'inquiries') await showTargetTab()
  if (tournament.value?.id) {
    const tournamentId = tournament.value.id
    const manageLoad = tournament.value.event_kind === 'training' ? Promise.resolve() : Promise.all([
      manage.loadDivisions(tournamentId),
      homeTarget() ? loadTargetContext(tournamentId) : manage.loadRegistrations(tournamentId)
    ])
    await membership.loadStaff(tournamentId)
    staffReady.value = true
    await Promise.all([followStore.loadFollowCounts('tournament', [tournamentId]), manageLoad])
    if (tournament.value?.event_kind !== 'training' && homeTarget()) await showTargetTab()
  }
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTournamentId, (tournamentId) => {
  if (tournamentId) reload()
})
watch(() => feedStore.target?.token, async () => {
  const target = homeTarget()
  if (!target) return
  if (tournament.value?.id && target.section === 'inquiries') await loadTargetContext(tournament.value.id)
  await showTargetTab()
})
onUnmounted(() => {
  if (feedStore.target?.surface === 'home' && feedStore.target.kind === 'tournament') feedStore.clearTarget()
})
</script>
