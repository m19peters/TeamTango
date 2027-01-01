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
            <button
              v-if="membership.isHeadTrainer"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="training-payments-open"
              @click="router.push('/training/payments')"
            >
              Payments
            </button>
            <button
              v-if="membership.isHeadTrainer"
              type="button"
              class="btn btn-secondary text-sm"
              data-testid="training-stripe-connect"
              :disabled="connectBusy"
              @click="openConnectStripe"
            >
              {{ connectLabel }}
            </button>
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
              @click="unfollow"
            >
              Unfollow
            </button>
          </div>
          <p v-else class="text-xs text-gray-400">Training ID {{ training.join_code }}</p>
        </div>

        <div
          ref="tabList"
          class="flex flex-nowrap gap-1 overflow-x-auto overscroll-x-contain border-b border-gray-200 dark:border-slate-700 -mx-1 px-1"
          data-testid="training-home-tabs"
          role="tablist"
        >
          <button
            v-for="tab in tabs"
            :key="tab.id"
            type="button"
            role="tab"
            class="shrink-0 px-3 py-2 text-sm font-medium border-b-2 -mb-px whitespace-nowrap"
            :class="homeTab === tab.id ? 'border-primary-600 text-primary-700 dark:text-primary-300' : 'border-transparent text-gray-600 dark:text-gray-300'"
            :aria-selected="homeTab === tab.id"
            :data-testid="`training-home-tab-${tab.id}`"
            @click="homeTab = tab.id"
          >
            {{ tab.label }}
          </button>
        </div>

        <TrainingFeed v-if="homeTab === 'feed'" :training-id="training.id" />

        <div v-if="homeTab === 'waitlist' && membership.isStaff" class="space-y-3" data-testid="training-waitlist">
          <div v-if="staffPayLink" class="card space-y-2">
            <p class="text-xs break-all" data-testid="training-staff-pay-link">Pay link: {{ staffPayLink }}</p>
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
          <div v-for="row in myRegistrations" :key="row.id" class="card space-y-1">
            <p class="font-medium">{{ playerDisplayName(row.player) }}</p>
            <p class="text-sm">{{ row.event?.event_date }} {{ formatTrainingTime(row.event?.event_time) }}</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.event?.location }}</p>
            <p class="text-sm">{{ statusLabel(row.status) }}</p>
            <p class="text-sm" data-testid="training-registration-cost">Cost: {{ costLabel(row.event?.cost) }}</p>
            <p v-if="paymentStatusLabel(row)" class="text-sm" data-testid="training-registration-paid">{{ paymentStatusLabel(row) }}</p>
            <p v-if="row.status === 'waitlisted'" class="text-xs text-gray-500">A wait-list signup is not charged.</p>
            <p v-if="familyPayLink(row)" class="text-xs break-all" :data-testid="`training-family-pay-link-${row.id}`">Pay link: {{ familyPayLink(row) }}</p>
            <div class="flex flex-wrap gap-2">
              <button
                v-if="canPay(row)"
                type="button"
                class="btn btn-primary text-xs"
                :data-testid="`training-pay-${row.id}`"
                @click="paySignup(row)"
              >
                Pay
              </button>
              <button
                v-if="row.status === 'registered' || row.status === 'waitlisted'"
                type="button"
                class="btn btn-secondary text-xs"
                @click="cancelSignup(row)"
              >
                Cancel signup
              </button>
            </div>
          </div>
          <p v-if="!myRegistrations.length" class="text-sm text-gray-600 dark:text-gray-300">No registrations yet.</p>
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
            <button v-if="membership.isHeadTrainer && person.user_id !== authStore.user?.id" type="button" class="btn text-sm bg-red-100 text-red-700" @click="membership.removeStaff(person)">Remove</button>
          </div>
          <form v-if="membership.isHeadTrainer" class="space-y-3 pt-2" @submit.prevent="inviteStaff">
            <input v-model="staffInvite.email" type="email" required class="input-field" placeholder="Staff email" data-testid="training-staff-email" />
            <select v-model="staffInvite.role" class="input-field">
              <option value="head_trainer">Head trainer</option>
              <option value="trainer">Trainer</option>
            </select>
            <button type="submit" class="btn btn-primary">Invite staff</button>
            <p v-if="staffInviteLink" class="text-xs break-all">{{ staffInviteLink }}</p>
          </form>
        </div>
      </template>
    </div>

    <TrainingEditorModal v-if="editOpen && training" :training="training" :back-label="training.name" @close="editOpen = false" @saved="reload" />
    <TrainingStripeCountryModal
      v-if="connectCountryOpen && training"
      :back-label="training.name"
      :busy="connectBusy"
      @close="connectCountryOpen = false"
      @confirm="connectStripe"
    />
    <FollowerSummaryModal
      v-if="selectedFollower"
      :user-id="selectedFollower.user_id"
      :name="selectedFollower.display_name"
      back-label="Followers"
      :ancestors="[{ label: assignmentLabel, onClick: () => { selectedFollower = null } }]"
      @close="selectedFollower = null"
    />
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
import FollowCount from '../components/FollowCount.vue'
import TrainingFeed from '../components/TrainingFeed.vue'
import TrainingEditorModal from '../components/TrainingEditorModal.vue'
import TrainingStripeCountryModal from '../components/TrainingStripeCountryModal.vue'
import UserAvatar from '../components/UserAvatar.vue'
import FollowerSummaryModal from '../components/FollowerSummaryModal.vue'
import { costLabel, formatTrainingTime, paymentStatusLabel, playerDisplayName, statusLabel } from '../utils/trainingFormat.js'
import { loadCheckoutStatus, payLinkFor, refreshConnect, startCheckout, startConnect } from '../services/trainingPayments.js'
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
const tabList = ref(null)
const checkoutReady = ref(false)
const connectBusy = ref(false)
const connectCountryOpen = ref(false)
const stripeConfigured = ref(true)
const staffPayLink = ref('')
const connectLabel = computed(() => {
  if (!stripeConfigured.value) return 'Stripe not configured'
  if (checkoutReady.value) return 'Stripe connected'
  return 'Connect Stripe'
})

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
        label: `${row.event?.event_date || ''} ${formatTrainingTime(row.event?.event_time)} ${row.event?.location || ''}`.trim(),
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
const familyPayLink = (row) => {
  if (!canPay(row) || !row.pay_token) return ''
  return `${window.location.origin}/training/pay/${row.pay_token}`
}

const paySignup = async (row) => {
  try {
    const token = row.pay_token || await payLinkFor(row.id)
    const result = await startCheckout({ registrationId: row.id, token: row.pay_token })
    if (result.url) window.location.assign(result.url)
    else if (token) window.location.assign(token)
  } catch (error) {
    notificationStore.error('Could Not Start Checkout', error.message)
  }
}

const copyPayLink = async () => {
  if (!staffPayLink.value) return
  try {
    await navigator.clipboard.writeText(staffPayLink.value)
    notificationStore.success('Pay link copied', staffPayLink.value)
  } catch {
    notificationStore.success('Pay link', staffPayLink.value)
  }
}

const openConnectStripe = async () => {
  if (!training.value?.id) return
  if (checkoutReady.value) {
    connectBusy.value = true
    try {
      const status = await refreshConnect(training.value.id)
      checkoutReady.value = Boolean(status.chargesEnabled)
      stripeConfigured.value = status.configured !== false
    } catch (error) {
      stripeConfigured.value = error.status !== 503
      notificationStore.error('Could Not Connect Stripe', error.message)
    } finally {
      connectBusy.value = false
    }
    return
  }
  connectCountryOpen.value = true
}

const connectStripe = async (country) => {
  if (!training.value?.id) return
  connectBusy.value = true
  try {
    const result = await startConnect(training.value.id, country)
    if (result.url) window.location.assign(result.url)
  } catch (error) {
    stripeConfigured.value = error.status !== 503
    notificationStore.error('Could Not Connect Stripe', error.message)
  } finally {
    connectBusy.value = false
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

const cancelSignup = async (row) => {
  const result = await manage.cancelRegistration(row.event_id, row.player_id)
  if (!result.error) await manage.loadRegistrations(training.value.id)
}

const inviteStaff = async () => {
  const result = await membership.inviteStaff(training.value.id, staffInvite.email, staffInvite.role)
  if (!result.error && result.data?.token) {
    staffInviteLink.value = `${window.location.origin}/login?redirect=${encodeURIComponent('/training')}`
    staffInvite.email = ''
  }
}

const unfollow = async () => {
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
    const status = await loadCheckoutStatus(training.value.id)
    checkoutReady.value = status.chargesEnabled
    if (membership.isHeadTrainer) {
      try {
        const refreshed = await refreshConnect(training.value.id)
        checkoutReady.value = Boolean(refreshed.chargesEnabled)
        stripeConfigured.value = refreshed.configured !== false
      } catch (error) {
        if (error.status === 503) stripeConfigured.value = false
      }
    }
  }
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, (id) => {
  if (id) reload()
})
</script>
