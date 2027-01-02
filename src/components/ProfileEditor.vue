<template>
  <form class="card space-y-4" @submit.prevent="save">
    <div class="flex items-center gap-4">
      <UserAvatar :src="previewUrl || profileStore.profile?.avatar_url" :name="profileStore.displayName" size="lg" />
      <div>
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Your profile</h2>
        <p class="text-sm text-gray-600 dark:text-gray-300">People on TeamTango see your name and photo, not your email.</p>
      </div>
    </div>
    <div class="grid grid-cols-1 md:grid-cols-2 gap-3">
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">First name</label>
        <input v-model="firstName" type="text" maxlength="100" class="input-field" />
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Last name</label>
        <input v-model="lastName" type="text" maxlength="100" class="input-field" />
      </div>
    </div>
    <div>
      <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Profile picture</label>
      <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="block text-sm" @change="onFile" />
    </div>
    <div>
      <FormLabel html-for="profile-home-location">Home location</FormLabel>
      <LocationSearch
        id="profile-home-location"
        v-model="homeLocation"
        require-place
        placeholder="Search a city or address"
        @place="onHomePlace"
        @unavailable="onPlacesUnavailable"
      />
      <FormError :message="homeError" testid="profile-home-error" />
      <p class="text-xs text-gray-500 mt-1">Discover uses this to sort trainings by distance. A saved place is not an error. If place search is unavailable, typed text still saves.</p>
    </div>
    <button type="submit" class="btn btn-primary" :disabled="saving">
      {{ saving ? 'Saving...' : 'Save profile' }}
    </button>
  </form>
</template>

<script setup>
import { onMounted, ref, watch } from 'vue'
import UserAvatar from './UserAvatar.vue'
import LocationSearch from './LocationSearch.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import { useProfileStore } from '../stores/profile.js'
import { useTrainingStore } from '../stores/trainings.js'
import { supabase } from '../config/supabase.js'

const probePlaces = async (query) => {
  try {
    const { data } = await supabase.auth.getSession()
    const token = data.session?.access_token
    if (!token) return
    const response = await fetch('/api/places', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({ query: query || 'rink' })
    })
    if (response.status === 503) onPlacesUnavailable()
  } catch {
    onPlacesUnavailable()
  }
}

const profileStore = useProfileStore()
const trainingStore = useTrainingStore()
const firstName = ref('')
const lastName = ref('')
const homeLocation = ref('')
const homePlaceId = ref(null)
const homeError = ref('')
const placesReady = ref(true)
const photoFile = ref(null)
const previewUrl = ref('')
const saving = ref(false)

const fill = () => {
  firstName.value = profileStore.profile?.first_name || ''
  lastName.value = profileStore.profile?.last_name || ''
  homeLocation.value = profileStore.profile?.home_location_label || ''
  homePlaceId.value = profileStore.profile?.home_place_id || (profileStore.profile?.home_location_label ? 'existing' : null)
}

const onPlacesUnavailable = () => {
  placesReady.value = false
  if (homeLocation.value && !homePlaceId.value) homePlaceId.value = 'typed'
}

const onHomePlace = (place) => {
  homePlaceId.value = place?.placeId || (placesReady.value ? null : 'typed')
}

const onFile = (event) => {
  const file = event.target.files?.[0] || null
  photoFile.value = file
  previewUrl.value = file ? URL.createObjectURL(file) : ''
}

const save = async () => {
  homeError.value = ''
  if (homeLocation.value.trim() && !homePlaceId.value) await probePlaces(homeLocation.value)
  if (homeLocation.value.trim() && placesReady.value && !homePlaceId.value) {
    homeError.value = 'Choose a place from the list.'
    return
  }
  saving.value = true
  const nextHome = homeLocation.value
  const nextPlaceId = homePlaceId.value === 'existing' || homePlaceId.value === 'typed' ? null : homePlaceId.value
  await profileStore.saveOwnProfile({
    firstName: firstName.value,
    lastName: lastName.value,
    photoFile: photoFile.value
  })
  if (nextHome.trim()) {
    const coords = await trainingStore.resolveLocation(nextHome, nextPlaceId)
    await supabase.rpc('save_home_location', {
      p_label: coords.location,
      p_place_id: coords.placeId,
      p_latitude: coords.latitude,
      p_longitude: coords.longitude
    })
  } else {
    await supabase.rpc('save_home_location', {
      p_label: '',
      p_place_id: null,
      p_latitude: null,
      p_longitude: null
    })
  }
  await profileStore.loadProfile()
  saving.value = false
  photoFile.value = null
}

onMounted(async () => {
  if (!profileStore.profile) await profileStore.loadProfile()
  fill()
})

watch(() => profileStore.profile, fill)
</script>
