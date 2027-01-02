<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-2 space-y-2 md:py-6 md:space-y-6 overflow-x-hidden">
      <Breadcrumbs class="md:-mb-3" :parents="[trainingCrumb]" :current="assignmentLabel" />
      <template v-if="training">
        <div class="card space-y-3 max-md:!p-4">
          <div class="flex items-start justify-between gap-3">
            <div>
              <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">{{ training.name }}</h1>
              <p class="text-sm text-gray-600 dark:text-gray-300">{{ training.sports?.name || 'Sport not set' }}</p>
              <p class="text-sm text-gray-600 dark:text-gray-300">Your role: {{ roleLabel }}</p>
            </div>
            <div class="flex flex-col items-end gap-2">
              <button v-if="membership.isHeadTrainer" type="button" class="btn btn-secondary text-sm" data-testid="edit-training" @click="editOpen = true">Edit</button>
            </div>
          </div>
          <button type="button" class="text-sm text-primary-700 dark:text-primary-300" data-testid="training-profile-toggle" @click="detailsOpen = !detailsOpen">
            {{ detailsOpen ? 'See less' : 'See all' }}
          </button>
          <div v-if="detailsOpen" class="space-y-2" data-testid="training-profile-details">
            <p v-if="training.description" class="text-sm">{{ training.description }}</p>
            <p class="text-xs text-gray-400">Training ID {{ training.join_code }}</p>
            <FollowCount kind="training" :target-id="training.id" />
            <button
              v-if="membership.isPlayerSide"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="training-unfollow"
              @click="askUnfollow = true"
            >
              Unfollow
            </button>
          </div>
          <p v-else class="text-xs text-gray-400">Training ID {{ training.join_code }}</p>
        </div>

        <HomeTabRow
          :tabs="tabs"
          :model-value="homeTab"
          label="Training home"
          testid="training-home-tabs"
          tab-prefix="training-home-tab"
          @update:model-value="homeTab = $event"
        />

        <TrainingFeed v-if="homeTab === 'feed'" :training-id="training.id" />

        <div v-if="homeTab === 'waitlist' && membership.isStaff" class="space-y-3" data-testid="training-waitlist">
          <p v-if="!registrationsReady" class="text-sm text-gray-600 dark:text-gray-300">Loading wait list...</p>
          <template v-else>
          <div v-if="staffPayLink" class="card space-y-2">
            <button type="button" class="btn btn-secondary text-xs" data-testid="training-copy-pay-link" @click="copyPayLink">Copy pay link</button>
          </div>
          <div v-for="group in waitGroups" :key="group.eventId" class="card space-y-2">
            <p class="font-medium">{{ group.label }}</p>
            <div v-for="row in group.rows" :key="row.id" class="flex items-center justify-between gap-2">
              <span class="text-sm">{{ playerDisplayName(row.player) }}</span>
              <button type="button" class="btn btn-primary text-xs" :data-testid="`training-waitlist-register-${row.player_id}`" @click="registerFromWaitlist(row)">Register</button>
            </div>
          </div>
          <p v-if="!waitGroups.length" class="text-sm text-gray-600 dark:text-gray-300">No one is on the wait list.</p>
          </template>
        </div>

        <div v-if="homeTab === 'followers' && membership.isStaff" class="card space-y-2" data-testid="training-followers">
          <button
            v-for="person in followers"
            :key="person.user_id"
            type="button"
            class="w-full flex items-center gap-3 text-left"
            @click="selectedFollower = person"
          >
            <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
            <span>{{ person.display_name }}</span>
          </button>
          <p v-if="!followers.length" class="text-sm text-gray-600 dark:text-gray-300">No followers yet.</p>
        </div>

        <div v-if="homeTab === 'registrations'" class="space-y-2" data-testid="training-registrations">
          <p v-if="!registrationsReady" class="text-sm text-gray-600 dark:text-gray-300">Loading registrations...</p>
          <template v-else>
          <div v-for="row in myRegistrations" :key="row.id" class="card space-y-1">
            <p class="font-medium">{{ playerDisplayName(row.player) }}</p>
            <p class="text-sm">{{ formatTrainingDate(row.event?.event_date) }} {{ formatTrainingTime(row.event?.event_time) }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.event?.location }}</p>
            <p class="text-sm">{{ statusLabel(row.status) }}</p>
            <p class="text-sm" data-testid="training-registration-cost">Cost: {{ costLabel(row.event?.cost) }}</p>
            <p v-if="row.status !== 'waitlisted' && paymentStatusLabel(row)" class="text-sm" data-testid="training-registration-paid">{{ paymentStatusLabel(row) }}</p>
            <p v-if="row.status === 'waitlisted'" class="text-xs text-gray-500">A wait-list signup is not charged.</p>
            <div class="flex flex-wrap gap-2">
              <button
                v-if="canPay(row)"
                type="button"
                class="btn btn-primary text-xs inline-flex items-center justify-center"
                :data-testid="`training-pay-${row.id}`"
                :disabled="Boolean(payingId)"
                :aria-busy="payingId === row.id"
                @click="paySignup(row)"
              >
                <CheckoutOpeningLabel v-if="payingId === row.id" />
                <template v-else>Pay</template>
              </button>
              <button
                v-if="row.status === 'registered' || row.status === 'waitlisted'"
                type="button"
                class="btn btn-secondary text-xs"
                @click="signupToCancel = row"
              >
                Cancel signup
              </button>
            </div>
          </div>
          <p v-if="!myRegistrations.length" class="text-sm text-gray-600 dark:text-gray-300">No registrations yet.</p>
          </template>
        </div>

        <div v-if="homeTab === 'staff' && membership.isStaff" class="card space-y-4" data-testid="training-staff-panel">
          <h2 class="text-lg font-semibold">Staff</h2>
          <div v-for="person in membership.staff" :key="person.id" class="flex items-center justify-between gap-3">
            <div class="flex items-center gap-3 min-w-0">
              <UserAvatar :src="person.avatar_url" :name="person.display_name" size="sm" />
              <div>
                <p class="font-medium truncate">{{ person.display_name }}</p>
                <p class="text-xs text-gray-500">{{ person.role === 'head_trainer' ? 'Head trainer' : 'Trainer' }}</p>
              </div>
            </div>
            <button v-if="membership.isHeadTrainer && person.user_id !== authStore.user?.id" type="button" class="btn text-sm bg-red-100 text-red-700" @click="staffToRemove = person">Remove</button>
          </div>
          <form v-if="membership.isHeadTrainer" class="space-y-3 pt-2" novalidate @submit.prevent="inviteStaff">
            <FormLabel html-for="training-staff-email" required>Staff email</FormLabel>
            <input id="training-staff-email" v-model="staffInvite.email" type="email" class="input-field" data-testid="training-staff-email" />
            <FormError :message="staffInviteError" testid="training-staff-invite-error" />
            <FormLabel html-for="training-staff-role" required>Role</FormLabel>
            <select id="training-staff-role" v-model="staffInvite.role" class="input-field">
              <option value="head_trainer">Head trainer</option>
              <option value="trainer">Trainer</option>
            </select>
            <button type="submit" class="btn btn-primary">Invite staff</button>
            <p v-if="staffInviteLink" class="text-sm text-gray-600 dark:text-gray-300">They join by signing in with the invited email. TeamTango does not send that email.</p>
            <button v-if="staffInviteLink" type="button" class="btn btn-secondary text-sm" data-testid="training-copy-invite" @click="copyStaffInvite">Copy invite link</button>
          </form>
        </div>
      </template>
    </div>

    <TrainingEditorModal v-if="editOpen && training" :training="training" :back-label="training.name" @close="editOpen = false" @saved="reload" />
    <ConfirmDialog
      v-if="staffToRemove"
      title="Remove staff?"
      :message="`${staffToRemove.display_name} will leave this training.`"
      :parents="[{ label: 'Staff', onClick: () => { staffToRemove = null } }]"
      current="Remove staff"
      confirm-label="Remove"
      danger
      confirm-testid="confirm-remove-training-staff"
      @cancel="staffToRemove = null"
      @confirm="confirmRemoveStaff"
    />
    <ConfirmDialog
      v-if="signupToCancel"
      title="Cancel signup?"
      message="This cancels the registered or wait-listed spot for that event."
      :parents="[{ label: 'Registrations', onClick: () => { signupToCancel = null } }]"
      current="Cancel signup"
      confirm-label="Cancel signup"
      danger
      confirm-testid="confirm-cancel-training-signup"
      @cancel="signupToCancel = null"
      @confirm="confirmCancelSignup"
    />
    <ConfirmDialog
      v-if="askUnfollow"
      title="Unfollow this training?"
      message="Upcoming registered and wait-listed spots stay until each event signup is cancelled."
      :parents="[{ label: assignmentLabel, onClick: () => { askUnfollow = false } }]"
      current="Unfollow"
      confirm-label="Unfollow"
      danger
      confirm-testid="confirm-unfollow-training"
      @cancel="askUnfollow = false"
      @confirm="unfollow"
    />
    <FollowerSummaryModal
      v-if="selectedFollower"
      :user-id="selectedFollower.user_id"
      :name="selectedFollower.display_name"
      back-label="Followers"
      :ancestors="[{ label: assignmentLabel, onClick: () => { selectedFollower = null } }]"
      @close="selectedFollower = null"
    />
    <CheckoutOpeningOverlay :show="Boolean(payingId)" />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useFollowStore } from '../stores/follows.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import CheckoutOpeningLabel from '../components/CheckoutOpeningLabel.vue'
import CheckoutOpeningOverlay from '../components/CheckoutOpeningOverlay.vue'
import FollowCount from '../components/FollowCount.vue'
import TrainingFeed from '../components/TrainingFeed.vue'
import TrainingEditorModal from '../components/TrainingEditorModal.vue'
import UserAvatar from '../components/UserAvatar.vue'
import FollowerSummaryModal from '../components/FollowerSummaryModal.vue'
import HomeTabRow from '../components/HomeTabRow.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import { costLabel, formatTrainingDate, formatTrainingTime, paymentStatusLabel, playerDisplayName, statusLabel } from '../utils/trainingFormat.js'
import { payLinkFor, startCheckout } from '../services/trainingPayments.js'
import { leaveForCheckout } from '../utils/checkoutLeave.js'
import { useNotificationStore } from '../stores/notifications.js'

const router = useRouter()
const authStore = useAuthStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const trainingStore = useTrainingStore()
const membership = useTrainingMembershipStore()
const manage = useTrainingManageStore()
const followStore = useFollowStore()
const notificationStore = useNotificationStore()
const { trainingCrumb, assignmentLabel } = usePageBreadcrumbs()

const homeTab = ref('feed')
const detailsOpen = ref(false)
const editOpen = ref(false)
const followers = ref([])
const selectedFollower = ref(null)
const staffInvite = reactive({ email: '', role: 'trainer' })
const staffInviteLink = ref('')
const staffInviteError = ref('')
const staffToRemove = ref(null)
const signupToCancel = ref(null)
const askUnfollow = ref(false)
const tabList = ref(null)
const staffPayLink = ref('')
const payingId = ref('')
const registrationsReady = ref(false)

const training = computed(() => viewingAsTeamStore.selectedTraining)
const roleLabel = computed(() => {
  if (membership.currentRole === 'head_trainer') return 'Head trainer'
  if (membership.currentRole === 'trainer') return 'Trainer'
  return membership.currentRole || ''
})
const tabs = computed(() => {
  if (membership.isStaff) {
    return [
      { id: 'feed', label: 'Feed' },
      { id: 'waitlist', label: 'Wait list' },
      { id: 'followers', label: 'Followers' },
      { id: 'staff', label: 'Staff' }
    ]
  }
  return [
    { id: 'feed', label: 'Feed' },
    { id: 'registrations', label: 'Registrations' }
  ]
})
const waitGroups = computed(() => {
  const groups = {}
  for (const row of manage.registrations.filter(item => item.status === 'waitlisted')) {
    const eventId = row.event_id
    if (!groups[eventId]) {
      groups[eventId] = {
        eventId,
        label: `${formatTrainingDate(row.event?.event_date)} ${formatTrainingTime(row.event?.event_time)} ${row.event?.location || ''}`.trim(),
        rows: []
      }
    }
    groups[eventId].rows.push(row)
  }
  return Object.values(groups)
})
const myRegistrations = computed(() => manage.registrations.filter(row => row.status !== 'cancelled'))

const loadFollowers = async () => {
  if (!training.value?.id || !membership.isStaff) {
    followers.value = []
    return
  }
  const { data } = await supabase.rpc('get_training_followers', { p_training_id: training.value.id })
  followers.value = data || []
}

const canPay = (row) => row.status === 'registered' && paymentStatusLabel(row) === 'Unpaid'

const paySignup = async (row) => {
  payingId.value = row.id
  let leaving = false
  try {
    const token = row.pay_token || await payLinkFor(row.id)
    const result = await startCheckout({ registrationId: row.id, token: row.pay_token })
    if (leaveForCheckout(result.url) || (!result.url && token && leaveForCheckout(token))) {
      leaving = true
      return
    }
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  } finally {
    if (!leaving) payingId.value = ''
  }
}

const copyPayLink = async () => {
  if (!staffPayLink.value) return
  try {
    await navigator.clipboard.writeText(staffPayLink.value)
    notificationStore.success('Pay link copied', 'The pay link is on the clipboard.')
  } catch {
    notificationStore.success('Pay link', staffPayLink.value)
  }
}

const registerFromWaitlist = async (row) => {
  const result = await manage.staffRegister(row.event_id, row.player_id)
  if (!result.error) {
    staffPayLink.value = result.payLink || ''
    if (result.payLink) notificationStore.success('Registered', 'Send the family this pay link.')
    await manage.loadRegistrations(training.value.id)
  }
}

const confirmCancelSignup = async () => {
  const row = signupToCancel.value
  signupToCancel.value = null
  if (!row) return
  const result = await manage.cancelRegistration(row.event_id, row.player_id)
  if (!result.error) await manage.loadRegistrations(training.value.id)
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
  const result = await membership.inviteStaff(training.value.id, staffInvite.email, staffInvite.role)
  if (result.error) {
    staffInviteError.value = result.error.message || 'Could not create the staff invite.'
    return
  }
  if (result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/training')}`
    staffInvite.email = ''
  }
}

const copyStaffInvite = async () => {
  if (!staffInviteLink.value) return
  await navigator.clipboard.writeText(staffInviteLink.value)
}

const confirmRemoveStaff = async () => {
  if (!staffToRemove.value) return
  await membership.removeStaff(staffToRemove.value)
  staffToRemove.value = null
}

const unfollow = async () => {
  askUnfollow.value = false
  const result = await followStore.unfollow('training', training.value.id)
  if (!result.error) {
    viewingAsTeamStore.setViewingAsTraining(null)
    await membership.load()
    router.push('/training')
  }
}

const reload = async () => {
  editOpen.value = false
  homeTab.value = 'feed'
  registrationsReady.value = false
  await membership.load()
  if (viewingAsTeamStore.selectedTrainingId) {
    await trainingStore.loadTraining(viewingAsTeamStore.selectedTrainingId)
  }
  if (training.value?.id) {
    await Promise.all([
      membership.loadStaff(training.value.id),
      manage.loadRegistrations(training.value.id),
      followStore.loadFollowCounts('training', [training.value.id]),
      loadFollowers()
    ])
  }
  registrationsReady.value = true
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, (id) => {
  if (id) reload()
})
watch(homeTab, async (tab) => {
  if ((tab === 'registrations' || tab === 'waitlist') && training.value?.id) {
    registrationsReady.value = false
    await manage.loadRegistrations(training.value.id)
    registrationsReady.value = true
  }
})
</script>
