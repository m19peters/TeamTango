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
    <button type="submit" class="btn btn-primary" :disabled="saving">
      {{ saving ? 'Saving...' : 'Save profile' }}
    </button>
  </form>
</template>

<script setup>
import { onMounted, ref, watch } from 'vue'
import UserAvatar from './UserAvatar.vue'
import { useProfileStore } from '../stores/profile.js'

const profileStore = useProfileStore()
const firstName = ref('')
const lastName = ref('')
const photoFile = ref(null)
const previewUrl = ref('')
const saving = ref(false)

const fill = () => {
  firstName.value = profileStore.profile?.first_name || ''
  lastName.value = profileStore.profile?.last_name || ''
}

const onFile = (event) => {
  const file = event.target.files?.[0] || null
  photoFile.value = file
  previewUrl.value = file ? URL.createObjectURL(file) : ''
}

const save = async () => {
  saving.value = true
  await profileStore.saveOwnProfile({
    firstName: firstName.value,
    lastName: lastName.value,
    photoFile: photoFile.value
  })
  saving.value = false
  photoFile.value = null
}

onMounted(async () => {
  if (!profileStore.profile) await profileStore.loadProfile()
  fill()
})

watch(() => profileStore.profile, fill)
</script>
