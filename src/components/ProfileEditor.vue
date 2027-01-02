<template>
  <form class="card space-y-4" novalidate @submit.prevent="save">
    <div class="flex items-center gap-4">
      <UserAvatar :src="previewUrl || profileStore.profile?.avatar_url" :name="profileStore.displayName" size="lg" />
      <div>
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Your profile</h2>
        <p class="text-sm text-gray-600 dark:text-gray-300">People on TeamTango see your name and photo, not your email.</p>
      </div>
    </div>
    <div class="grid grid-cols-1 md:grid-cols-2 gap-3">
      <div>
        <FormLabel html-for="profile-first-name" required>First name</FormLabel>
        <input id="profile-first-name" v-model="firstName" type="text" maxlength="100" class="input-field" />
        <FormError :message="errors.firstName" />
      </div>
      <div>
        <FormLabel html-for="profile-last-name" required>Last name</FormLabel>
        <input id="profile-last-name" v-model="lastName" type="text" maxlength="100" class="input-field" />
        <FormError :message="errors.lastName" />
      </div>
    </div>
    <div>
      <FormLabel html-for="profile-picture">Profile picture</FormLabel>
      <input id="profile-picture" type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="block w-full text-sm text-gray-700 dark:text-gray-200 file:mr-3 file:rounded-md file:border-0 file:bg-gray-100 file:px-3 file:py-1.5 file:text-sm file:font-medium file:text-gray-800 dark:file:bg-slate-700 dark:file:text-gray-100" @change="onFile" />
      <FormError :message="errors.photo" />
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
      <p class="text-xs text-gray-500 mt-1">Training Discover uses this to sort by distance. Choose a place from the list. If place search is unavailable, typed text still saves.</p>
    </div>
    <FormError :message="summary" testid="profile-save-error" />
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
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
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
const { errors, summary, clearErrors, setError, finish } = useFormErrors()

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
  clearErrors()
  homeError.value = ''
  const firstError = requiredText(firstName.value, 'First name')
  if (firstError) setError('firstName', firstError)
  const lastError = requiredText(lastName.value, 'Last name')
  if (lastError) setError('lastName', lastError)
  if (photoFile.value) {
    const allowed = ['image/jpeg', 'image/png', 'image/gif', 'image/webp']
    if (!allowed.includes(photoFile.value.type)) setError('photo', 'Use a JPEG, PNG, GIF, or WebP image.')
    else if (photoFile.value.size > 5 * 1024 * 1024) setError('photo', 'The picture must be smaller than 5 MB.')
  }
  if (homeLocation.value.trim() && !homePlaceId.value) await probePlaces(homeLocation.value)
  if (homeLocation.value.trim() && placesReady.value && !homePlaceId.value) {
    homeError.value = 'Choose a place from the list.'
  }
  if (!finish() || homeError.value) {
    if (homeError.value && !summary.value) summary.value = homeError.value
    return
  }
  saving.value = true
  const nextHome = homeLocation.value
  const nextPlaceId = homePlaceId.value === 'existing' || homePlaceId.value === 'typed' ? null : homePlaceId.value
  const saved = await profileStore.saveOwnProfile({
    firstName: firstName.value,
    lastName: lastName.value,
    photoFile: photoFile.value
  })
  if (saved.error) {
    saving.value = false
    summary.value = saved.error.message || 'Could not save the profile.'
    return
  }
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
