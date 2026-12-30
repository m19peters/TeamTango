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
      <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Home location</label>
      <LocationSearch v-model="homeLocation" @place="onHomePlace" />
      <p class="text-xs text-gray-500 mt-1">Discover uses this to sort trainings by distance.</p>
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
import { useProfileStore } from '../stores/profile.js'
import { useTrainingStore } from '../stores/trainings.js'
import { supabase } from '../config/supabase.js'

const profileStore = useProfileStore()
const trainingStore = useTrainingStore()
const firstName = ref('')
const lastName = ref('')
const homeLocation = ref('')
const homePlaceId = ref(null)
const photoFile = ref(null)
const previewUrl = ref('')
const saving = ref(false)

const fill = () => {
  firstName.value = profileStore.profile?.first_name || ''
  lastName.value = profileStore.profile?.last_name || ''
  homeLocation.value = profileStore.profile?.home_location_label || ''
  homePlaceId.value = profileStore.profile?.home_place_id || null
}

const onHomePlace = (place) => {
  homePlaceId.value = place.placeId
}

const onFile = (event) => {
  const file = event.target.files?.[0] || null
  photoFile.value = file
  previewUrl.value = file ? URL.createObjectURL(file) : ''
}

const save = async () => {
  saving.value = true
  const nextHome = homeLocation.value
  const nextPlaceId = homePlaceId.value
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
