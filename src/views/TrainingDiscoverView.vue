<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="crumbs" current="Discover" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Discover</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Find training sessions closest to you.</p>
        <p v-if="originLabel" class="text-xs text-gray-500">Searching from {{ originLabel }}</p>
        <input v-model="filters.name" class="input-field" placeholder="Trainer name" data-testid="training-discover-name" @change="load" />
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
          <input v-model="filters.age" class="input-field" placeholder="Age of any event" data-testid="training-discover-age" @change="load" />
          <select v-model="filters.gender" class="input-field" data-testid="training-discover-gender" @change="load">
            <option value="">All genders</option>
            <option value="boys">boys</option>
            <option value="girls">girls</option>
          </select>
        </div>
      </div>

      <div v-for="row in results" :key="row.id" class="card flex items-center gap-3" :data-testid="`training-discover-${row.id}`">
        <button type="button" class="min-w-0 flex-1 text-left flex items-center gap-3" @click="openCard(row)">
          <div class="w-12 h-12 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
            <img v-if="row.logo_url" :src="row.logo_url" alt="" class="w-full h-full object-cover" />
            <span v-else>{{ row.name.charAt(0) }}</span>
          </div>
          <div class="min-w-0">
            <p class="font-semibold truncate">{{ row.name }}</p>
            <p class="text-sm text-gray-500">{{ row.upcoming_count }} upcoming {{ row.upcoming_count === 1 ? 'event' : 'events' }}</p>
            <p v-if="row.distance_miles != null" class="text-xs text-gray-400">{{ Number(row.distance_miles).toFixed(1) }} miles</p>
          </div>
        </button>
        <FollowButton kind="training" :target-id="row.id" />
      </div>
      <p v-if="!loading && !results.length" class="card text-sm text-gray-600 dark:text-gray-300">No trainings match this search.</p>
    </div>

    <ModalShell
      v-if="askHome"
      title="Home location"
      :parents="[{ label: 'Discover', onClick: skipHome }]"
      current="Home location"
      @close="skipHome"
    >
      <form class="space-y-3" novalidate @submit.prevent="saveHome">
        <p class="text-sm text-gray-700 dark:text-gray-200">Choose a home location so Discover can sort trainings by distance.</p>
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

    <TrainingDiscoverCardModal
      v-if="selected"
      :training="selected"
      :back-label="backLabel"
      @close="selected = null"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useProfileStore } from '../stores/profile.js'
import { useTrainingStore } from '../stores/trainings.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import FollowButton from '../components/FollowButton.vue'
import LocationSearch from '../components/LocationSearch.vue'
import TrainingDiscoverCardModal from '../components/TrainingDiscoverCardModal.vue'
import ModalShell from '../components/ModalShell.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'

const route = useRoute()
const viewingAsTeamStore = useViewingAsTeamStore()
const profileStore = useProfileStore()
const trainingStore = useTrainingStore()
const { assignmentCrumbs, trainingCrumb } = usePageBreadcrumbs()

const results = ref([])
const loading = ref(false)
const selected = ref(null)
const origin = ref(null)
const askHome = ref(false)
const homeLabel = ref('')
const homePlaceId = ref(null)
const homeError = ref('')
const placesReady = ref(true)
const filters = reactive({ name: '', age: '', gender: '' })

const fromList = computed(() => route.path === '/training/discover')
const crumbs = computed(() => (fromList.value || viewingAsTeamStore.currentKind !== 'training' ? [trainingCrumb] : assignmentCrumbs.value))
const backLabel = computed(() => 'Discover')
const originLabel = computed(() => origin.value?.label || '')

const loadOrigin = async () => {
  await profileStore.loadProfile()
  const { data } = await supabase.rpc('training_discover_origin')
  origin.value = Array.isArray(data) ? data[0] : data
  if (!profileStore.profile?.home_location_label) askHome.value = true
}

const load = async () => {
  loading.value = true
  const { data, error } = await supabase.rpc('discover_trainings', {
    p_lat: origin.value?.latitude ?? null,
    p_lng: origin.value?.longitude ?? null,
    p_name: filters.name || null,
    p_age: filters.age || null,
    p_gender: filters.gender || null
  })
  loading.value = false
  results.value = error ? [] : (data || [])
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
  await load()
}

const skipHome = async () => {
  askHome.value = false
  await load()
}

const openCard = (row) => {
  selected.value = row
}

onMounted(async () => {
  await loadOrigin()
  if (!askHome.value) await load()
})
</script>
