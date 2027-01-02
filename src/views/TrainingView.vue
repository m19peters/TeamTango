<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div class="flex items-start justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Training</h1>
          <p class="text-sm text-gray-600 dark:text-gray-300">Search for a trainer, follow one, or create a training you will head.</p>
        </div>
        <button type="button" class="btn btn-primary text-sm whitespace-nowrap shrink-0" data-testid="training-create" @click="openCreate = true">Create</button>
      </div>

      <p v-if="membership.loading" class="text-gray-600 dark:text-gray-300">Loading trainings...</p>

      <section v-if="ownHeadTrainings.length" class="space-y-3" data-testid="training-own-cards">
        <h2 class="text-sm font-semibold text-gray-700 dark:text-gray-200">Your trainings</h2>
        <MembershipRow
          v-for="item in ownHeadTrainings"
          :key="item.id"
          kind="training"
          :item="item"
          :hidden="membership.isHidden(item.id)"
          :menu-open="openMenuId === item.id"
          @open="openTraining"
          @toggle-menu="toggleRowMenu"
          @toggle-hide="toggleHide"
          @close-menu="openMenuId = null"
        >
          <template #actions>
            <button
              v-if="item.canDelete"
              type="button"
              class="w-full text-left px-3 py-2 text-sm text-red-700 dark:text-red-300 hover:bg-gray-50 dark:hover:bg-slate-700"
              role="menuitem"
              data-testid="training-delete"
              @click="askDelete(item)"
            >
              Delete
            </button>
          </template>
        </MembershipRow>
      </section>

      <section v-if="followedTrainers.length" class="space-y-3" data-testid="training-followed-trainers">
        <h2 class="text-sm font-semibold text-gray-700 dark:text-gray-200">Trainers you follow</h2>
        <article
          v-for="trainer in followedTrainers"
          :key="trainer.trainer_id"
          class="card flex items-center gap-3"
          :data-testid="`training-followed-${trainer.trainer_id}`"
        >
          <button type="button" class="min-w-0 flex-1 text-left flex items-center gap-3" @click="openTrainer(trainer)">
            <UserAvatar :src="trainer.avatar_url || ''" :name="trainer.display_name" size="lg" />
            <div class="min-w-0">
              <p class="font-semibold truncate">{{ trainer.display_name }}</p>
              <p class="text-sm text-gray-500">{{ trainerSummary(trainer) }}</p>
              <p v-if="trainer.distance_miles != null" class="text-xs text-gray-400">{{ Number(trainer.distance_miles).toFixed(1) }} miles</p>
            </div>
          </button>
          <FollowButton kind="trainer" :target-id="trainer.trainer_id" testid="training-follow-trainer" @changed="reloadFollowed" />
        </article>
      </section>

      <section v-if="otherTrainings.length" class="space-y-3" data-testid="training-other-cards">
        <h2 class="text-sm font-semibold text-gray-700 dark:text-gray-200">Trainings you are on</h2>
        <MembershipRow
          v-for="item in otherTrainings"
          :key="item.id"
          kind="training"
          :item="item"
          :hidden="membership.isHidden(item.id)"
          :menu-open="openMenuId === item.id"
          @open="openTraining"
          @toggle-menu="toggleRowMenu"
          @toggle-hide="toggleHide"
          @close-menu="openMenuId = null"
        />
      </section>

      <button
        v-if="hiddenMembershipCount"
        type="button"
        class="text-sm text-primary-700 dark:text-primary-300"
        data-testid="training-show-hidden"
        @click="showHidden = !showHidden"
      >
        {{ showHidden ? 'Hide hidden trainings' : `Show hidden trainings (${hiddenMembershipCount})` }}
      </button>

      <section class="card space-y-3" data-testid="training-search-panel">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Search</h2>
        <p class="text-sm text-gray-600 dark:text-gray-300">Find a trainer to follow, or a training to attend.</p>
        <p v-if="originLabel" class="text-xs text-gray-500">Searching from {{ originLabel }}</p>
        <form class="flex flex-wrap items-start gap-2" @submit.prevent="runSearch">
          <label class="sr-only" for="training-search">Search trainers</label>
          <input
            id="training-search"
            v-model="searchName"
            type="search"
            class="input-field flex-1 min-w-[12rem]"
            placeholder="Trainer or training name"
            data-testid="training-search"
          />
          <button type="submit" class="btn btn-primary text-sm" data-testid="training-search-submit">Search</button>
          <button
            type="button"
            class="btn btn-secondary text-sm"
            data-testid="training-show-all"
            @click="toggleShowAll"
          >
            {{ showAll ? 'Show current' : 'Show all' }}
          </button>
        </form>
      </section>

      <p v-if="searching" class="text-sm text-gray-600 dark:text-gray-300">Searching trainers...</p>
      <p v-if="showResults && searchResults.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="training-search-limit">
        Showing {{ searchResults.length === 1 ? '1 trainer' : `${searchResults.length} trainers` }}{{ showAll && !searchName.trim() ? ', closest first, then most follows' : '' }}. At most 100 trainers are listed.
      </p>
      <article
        v-for="trainer in searchResults"
        :key="`search-${trainer.trainer_id}`"
        class="card flex items-center gap-3"
        :data-testid="`training-trainer-${trainer.trainer_id}`"
      >
        <button type="button" class="min-w-0 flex-1 text-left flex items-center gap-3" @click="openTrainer(trainer)">
          <UserAvatar :src="trainer.avatar_url || ''" :name="trainer.display_name" size="lg" />
          <div class="min-w-0">
            <p class="font-semibold truncate">{{ trainer.display_name }}</p>
            <p class="text-sm text-gray-500">{{ trainerSummary(trainer) }}</p>
            <p v-if="trainer.follower_count != null" class="text-xs text-gray-400">{{ trainer.follower_count === 1 ? '1 follower' : `${trainer.follower_count} followers` }}</p>
            <p v-if="trainer.distance_miles != null" class="text-xs text-gray-400">{{ Number(trainer.distance_miles).toFixed(1) }} miles</p>
          </div>
        </button>
        <FollowButton kind="trainer" :target-id="trainer.trainer_id" testid="training-follow-trainer" @changed="reloadFollowed" />
      </article>
      <p v-if="showResults && !searching && !searchResults.length" class="card text-sm text-gray-600 dark:text-gray-300" data-testid="training-search-empty">
        No trainers match this search.
      </p>

      <div v-if="!membership.loading && !ownHeadTrainings.length && !otherTrainings.length && !followedTrainers.length && !showResults" class="text-center py-6">
        <p class="text-gray-700 dark:text-gray-200 font-medium">No trainings or followed trainers yet</p>
        <p class="text-sm text-gray-600 dark:text-gray-300 mt-2">Search for a trainer, or choose Create to start a training you will head.</p>
      </div>
    </div>

    <ModalShell
      v-if="askHome"
      title="Home location"
      :parents="[{ label: 'Training', onClick: skipHome }]"
      current="Home location"
      @close="skipHome"
    >
      <form class="space-y-3" novalidate @submit.prevent="saveHome">
        <p class="text-sm text-gray-700 dark:text-gray-200">Choose a home location so search can sort trainers by distance.</p>
        <FormLabel html-for="training-home-location" required>Home location</FormLabel>
        <LocationSearch
          id="training-home-location"
          v-model="homeLabel"
          require-place
          placeholder="Search a city or address"
          @place="onHomePlace"
          @unavailable="onPlacesUnavailable"
        />
        <FormError :message="homeError" testid="training-home-error" />
        <div class="flex gap-2">
          <button type="button" class="btn btn-secondary flex-1" @click="skipHome">Use a linked team for now</button>
          <button type="submit" class="btn btn-primary flex-1" data-testid="training-home-save">Save</button>
        </div>
      </form>
    </ModalShell>

    <ModalShell
      v-if="selectedTrainer"
      :title="selectedTrainer.display_name"
      :parents="[{ label: 'Training', onClick: () => { selectedTrainer = null } }]"
      :current="selectedTrainer.display_name"
      wide
      @close="selectedTrainer = null"
    >
      <div class="space-y-3" data-testid="training-trainer-modal">
        <div class="flex items-start justify-between gap-3">
          <div class="flex items-center gap-3 min-w-0">
            <UserAvatar :src="selectedTrainer.avatar_url || ''" :name="selectedTrainer.display_name" size="lg" />
            <div class="min-w-0">
              <p class="font-semibold truncate">{{ selectedTrainer.display_name }}</p>
              <p class="text-sm text-gray-500">{{ trainerSummary(selectedTrainer) }}</p>
            </div>
          </div>
          <FollowButton kind="trainer" :target-id="selectedTrainer.trainer_id" testid="training-follow-trainer" @changed="reloadFollowed" />
        </div>
        <p class="text-sm text-gray-600 dark:text-gray-300">Open a training to attend. A player does not need to be on a team to register.</p>
        <button
          v-for="training in trainerTrainings"
          :key="training.id"
          type="button"
          class="w-full text-left card flex items-center gap-3"
          :data-testid="`training-trainer-session-${training.id}`"
          @click="openTrainerTraining(training)"
        >
          <div class="w-12 h-12 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
            <img v-if="training.logo_url" :src="training.logo_url" alt="" class="w-full h-full object-cover" />
            <span v-else>{{ training.name.charAt(0) }}</span>
          </div>
          <div class="min-w-0">
            <p class="font-semibold truncate">{{ training.name }}</p>
            <p class="text-sm text-gray-500">{{ training.sport_name || 'Sport not set' }}</p>
            <p class="text-xs text-gray-400">{{ training.upcoming_count }} upcoming {{ training.upcoming_count === 1 ? 'event' : 'events' }}</p>
          </div>
        </button>
        <p v-if="!trainerTrainings.length" class="text-sm text-gray-500">This trainer has no trainings yet.</p>
      </div>
    </ModalShell>

    <TrainingDiscoverCardModal
      v-if="selectedTraining"
      :training="selectedTraining"
      back-label="Training"
      @close="selectedTraining = null"
    />

    <ConfirmDialog
      v-if="itemToDelete"
      title="Delete training?"
      :message="`${itemToDelete.name} will be removed. This cannot be undone.`"
      :parents="[{ label: 'Training', onClick: () => { itemToDelete = null } }]"
      current="Delete training"
      confirm-label="Delete"
      busy-label="Deleting..."
      :busy="savingDelete"
      danger
      confirm-testid="confirm-delete-training"
      @cancel="itemToDelete = null"
      @confirm="confirmDelete"
    />

    <TrainingEditorModal v-if="openCreate" back-label="Training" @close="openCreate = false" @saved="onCreated" />
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useTrainingStore } from '../stores/trainings.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useFeedStore } from '../stores/feeds.js'
import { useFollowStore } from '../stores/follows.js'
import { useProfileStore } from '../stores/profile.js'
import TrainingEditorModal from '../components/TrainingEditorModal.vue'
import MembershipRow from '../components/MembershipRow.vue'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import FollowButton from '../components/FollowButton.vue'
import UserAvatar from '../components/UserAvatar.vue'
import LocationSearch from '../components/LocationSearch.vue'
import TrainingDiscoverCardModal from '../components/TrainingDiscoverCardModal.vue'
import ModalShell from '../components/ModalShell.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'

const router = useRouter()
const membership = useTrainingMembershipStore()
const trainingStore = useTrainingStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const feedStore = useFeedStore()
const followStore = useFollowStore()
const profileStore = useProfileStore()

const showHidden = ref(false)
const openMenuId = ref(null)
const openCreate = ref(false)
const itemToDelete = ref(null)
const savingDelete = ref(false)
const searchName = ref('')
const showAll = ref(false)
const searching = ref(false)
const searchResults = ref([])
const followedTrainers = ref([])
const selectedTrainer = ref(null)
const trainerTrainings = ref([])
const selectedTraining = ref(null)
const origin = ref(null)
const askHome = ref(false)
const homeLabel = ref('')
const homePlaceId = ref(null)
const homeError = ref('')
const placesReady = ref(true)
const pendingSearch = ref(false)

const originLabel = computed(() => origin.value?.label || '')
const showResults = computed(() => showAll.value || Boolean(searchName.value.trim()) || searchResults.value.length > 0)

const toCard = (training) => {
  const role = membership.roleFor(training.id)
  return {
    id: training.id,
    name: training.name,
    logo: training.logo_url,
    code: training.join_code || training.id,
    canDelete: role === 'head_trainer',
    role,
    lines: [roleLabel(role), training.sports?.name].filter(Boolean)
  }
}

const trainings = computed(() => trainingStore.trainings.map(toCard))
const visibleCards = computed(() => trainings.value.filter(item => showHidden.value || !membership.isHidden(item.id)))
const ownHeadTrainings = computed(() => visibleCards.value.filter(item => item.role === 'head_trainer'))
const otherTrainings = computed(() => visibleCards.value.filter(item => item.role && item.role !== 'head_trainer'))
const hiddenMembershipCount = computed(() => trainings.value.filter(item => membership.isHidden(item.id)).length)

const roleLabel = (role) => {
  if (role === 'head_trainer') return 'Head trainer'
  if (role === 'trainer') return 'Trainer'
  if (role === 'guardian') return 'Guardian'
  if (role === 'player') return 'Player'
  return role || ''
}

const trainerSummary = (trainer) => {
  const trainingsLabel = trainer.training_count === 1 ? '1 training' : `${trainer.training_count || 0} trainings`
  const eventsLabel = trainer.upcoming_count === 1 ? '1 upcoming event' : `${trainer.upcoming_count || 0} upcoming events`
  return `${trainingsLabel} · ${eventsLabel}`
}

const openTraining = (item) => {
  viewingAsTeamStore.setViewingAsTraining(item.id)
  router.push('/home')
}

const toggleRowMenu = (item) => {
  openMenuId.value = openMenuId.value === item.id ? null : item.id
}

const onDocumentClick = (event) => {
  if (event.target.closest?.('.row-menu-root')) return
  openMenuId.value = null
}

const toggleHide = async (item) => {
  openMenuId.value = null
  await membership.setHidden(item.id, !membership.isHidden(item.id))
}

const askDelete = (item) => {
  openMenuId.value = null
  itemToDelete.value = item
}

const confirmDelete = async () => {
  if (!itemToDelete.value) return
  savingDelete.value = true
  const result = await trainingStore.deleteTraining(itemToDelete.value.id)
  savingDelete.value = false
  if (!result.error) {
    if (viewingAsTeamStore.selectedTrainingId === itemToDelete.value.id) {
      viewingAsTeamStore.setViewingAsTraining(null)
    }
    itemToDelete.value = null
    await membership.load()
  }
}

const onCreated = async () => {
  openCreate.value = false
  await membership.load()
}

const loadOrigin = async () => {
  await profileStore.loadProfile()
  const { data } = await supabase.rpc('training_discover_origin')
  origin.value = Array.isArray(data) ? data[0] : data
}

const needsHome = () => !profileStore.profile?.home_location_label

const reloadFollowed = async () => {
  await followStore.loadFollows()
  const { data, error } = await supabase.rpc('list_followed_trainers', {
    p_lat: origin.value?.latitude ?? null,
    p_lng: origin.value?.longitude ?? null
  })
  followedTrainers.value = error ? [] : (data || [])
}

const loadSearch = async () => {
  if (!showAll.value && !searchName.value.trim()) {
    searchResults.value = []
    return
  }
  searching.value = true
  const { data, error } = await supabase.rpc('search_trainers', {
    p_lat: origin.value?.latitude ?? null,
    p_lng: origin.value?.longitude ?? null,
    p_name: searchName.value.trim() || null,
    p_limit: 100
  })
  searching.value = false
  searchResults.value = error ? [] : (data || [])
}

const beginSearch = async () => {
  if (needsHome()) {
    pendingSearch.value = true
    askHome.value = true
    return
  }
  await loadSearch()
}

const runSearch = async () => {
  showAll.value = false
  await beginSearch()
}

const toggleShowAll = async () => {
  showAll.value = !showAll.value
  if (showAll.value) searchName.value = ''
  if (!showAll.value && !searchName.value.trim()) {
    searchResults.value = []
    return
  }
  await beginSearch()
}

const onPlacesUnavailable = () => {
  placesReady.value = false
  if (homeLabel.value && !homePlaceId.value) homePlaceId.value = 'typed'
}

const onHomePlace = (place) => {
  homePlaceId.value = place?.placeId || (placesReady.value ? null : 'typed')
}

const saveHome = async () => {
  homeError.value = ''
  if (!homeLabel.value.trim()) {
    homeError.value = 'Home location is required.'
    return
  }
  if (!homePlaceId.value) {
    try {
      const { data } = await supabase.auth.getSession()
      const token = data.session?.access_token
      if (token) {
        const response = await fetch('/api/places', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
          body: JSON.stringify({ query: homeLabel.value })
        })
        if (response.status === 503) onPlacesUnavailable()
      }
    } catch {
      onPlacesUnavailable()
    }
  }
  if (placesReady.value && !homePlaceId.value) {
    homeError.value = 'Choose a place from the list.'
    return
  }
  const coords = await trainingStore.resolveLocation(homeLabel.value, homePlaceId.value === 'typed' ? null : homePlaceId.value)
  const { error } = await supabase.rpc('save_home_location', {
    p_label: coords.location,
    p_place_id: coords.placeId,
    p_latitude: coords.latitude,
    p_longitude: coords.longitude
  })
  if (error) {
    homeError.value = error.message || 'Could not save the home location.'
    return
  }
  await profileStore.loadProfile()
  askHome.value = false
  await loadOrigin()
  await reloadFollowed()
  if (pendingSearch.value) {
    pendingSearch.value = false
    await loadSearch()
  }
}

const skipHome = async () => {
  askHome.value = false
  await loadOrigin()
  if (pendingSearch.value) {
    pendingSearch.value = false
    await loadSearch()
  }
}

const openTrainer = async (trainer) => {
  selectedTrainer.value = trainer
  const { data, error } = await supabase.rpc('list_trainer_trainings', { p_trainer_id: trainer.trainer_id })
  trainerTrainings.value = error ? [] : (data || [])
}

const openTrainerTraining = (training) => {
  if (membership.roleFor(training.id)) {
    selectedTrainer.value = null
    openTraining(training)
    return
  }
  selectedTraining.value = training
}

onMounted(async () => {
  document.addEventListener('click', onDocumentClick)
  await membership.load()
  await feedStore.loadUnread()
  await followStore.loadFollows()
  await loadOrigin()
  if (needsHome()) askHome.value = true
  await reloadFollowed()
})

onUnmounted(() => {
  document.removeEventListener('click', onDocumentClick)
})
</script>
