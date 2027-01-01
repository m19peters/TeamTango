<template>
  <div v-if="player" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="$emit('close')">
    <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-lg w-full max-h-[90vh] overflow-y-auto shadow-2xl">
      <div class="p-6">
        <Breadcrumbs
          class="mb-3"
          :parents="[{ label: 'Roster', onClick: () => $emit('close') }]"
          :current="detailsName || 'Player'"
          testid="modal-breadcrumbs"
        />
        <div class="flex items-start justify-between gap-4 mb-4">
          <div class="flex items-center gap-3">
            <UserAvatar :src="details?.avatar_url || player.avatar_url" :name="detailsName" size="lg" />
            <div>
              <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">
                {{ detailsName }}
                <span v-if="details?.jersey_number" class="text-sm font-normal text-gray-500">#{{ details.jersey_number }}</span>
              </h3>
              <p class="text-sm text-gray-600 dark:text-gray-300 mt-1">Player information and contacts on this team.</p>
            </div>
          </div>
          <button type="button" class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300" @click="$emit('close')">
            <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
            </svg>
          </button>
        </div>

        <div v-if="loading" class="text-sm text-gray-500">Loading player details...</div>
        <div v-else-if="errorMessage" class="text-sm text-red-600">{{ errorMessage }}</div>
        <div v-else class="space-y-5">
          <dl class="grid grid-cols-1 gap-3 text-sm">
            <div>
              <dt class="text-gray-500 dark:text-gray-400">Name</dt>
              <dd class="text-gray-900 dark:text-gray-100">{{ detailsName }}</dd>
            </div>
            <div>
              <dt class="text-gray-500 dark:text-gray-400">Number</dt>
              <dd class="text-gray-900 dark:text-gray-100">{{ details?.jersey_number || 'Not assigned' }}</dd>
            </div>
            <div v-if="details?.player_email">
              <dt class="text-gray-500 dark:text-gray-400">Player email</dt>
              <dd class="text-gray-900 dark:text-gray-100 break-all">{{ details.player_email }}</dd>
            </div>
          </dl>

          <div v-if="canEditPhoto">
            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Player picture</label>
            <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="block text-sm" @change="savePhoto" />
          </div>

          <div>
            <h4 class="text-sm font-semibold text-gray-900 dark:text-gray-100 mb-2">Contact</h4>
            <p v-if="!linkedUsers.length" class="text-sm text-gray-600 dark:text-gray-300">
              No linked accounts yet. A manager or family member still needs to invite someone.
            </p>
            <ul v-else class="space-y-3">
              <li
                v-for="user in linkedUsers"
                :key="user.user_id"
                class="border border-gray-200 dark:border-slate-600 rounded-lg p-3"
              >
                <div class="flex items-center gap-3">
                  <UserAvatar :src="user.avatar_url" :name="user.display_name" />
                  <div>
                    <p class="text-sm font-medium text-gray-900 dark:text-gray-100">{{ user.display_name }}</p>
                    <p class="text-xs text-gray-500 dark:text-gray-400 capitalize">{{ user.relationship }}</p>
                  </div>
                </div>
                <p v-if="user.email" class="text-sm text-gray-700 dark:text-gray-200 mt-2 break-all">{{ user.email }}</p>
                <p v-if="user.phone" class="text-sm text-gray-700 dark:text-gray-200 mt-1">{{ user.phone }}</p>
                <p v-if="user.user_id === authStore.user?.id" class="text-xs text-gray-500 mt-2">This is your account.</p>
                <button
                  v-else-if="user.user_id"
                  type="button"
                  class="btn btn-secondary text-xs mt-2"
                  :data-testid="`roster-message-${user.user_id}`"
                  @click="messageUser(user)"
                >
                  Message
                </button>
              </li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useRosterStore } from '../stores/roster.js'
import { useProfileStore } from '../stores/profile.js'
import UserAvatar from './UserAvatar.vue'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  teamId: {
    type: String,
    default: ''
  },
  player: {
    type: Object,
    default: null
  }
})

defineEmits(['close', 'message'])

const router = useRouter()
const authStore = useAuthStore()
const rosterStore = useRosterStore()
const profileStore = useProfileStore()
const loading = ref(false)
const errorMessage = ref('')
const details = ref(null)

const detailsName = computed(() => {
  if (!details.value && !props.player) return ''
  const source = details.value || props.player
  return `${source.first_name || ''} ${source.last_name || ''}`.trim()
})

const linkedUsers = computed(() => {
  const users = details.value?.linked_users
  return Array.isArray(users) ? users : []
})

const canEditPhoto = computed(() => {
  return linkedUsers.value.some(user => user.user_id === authStore.user?.id)
})

const loadDetails = async () => {
  if (!props.teamId || !props.player?.id) {
    details.value = null
    return
  }
  loading.value = true
  errorMessage.value = ''
  const result = await rosterStore.loadPlayerDetails(props.teamId, props.player.id)
  loading.value = false
  if (result.error) {
    errorMessage.value = result.error.message
    details.value = null
    return
  }
  details.value = result.data
}

const savePhoto = async (event) => {
  const file = event.target.files?.[0]
  if (!file || !props.player?.id) return
  const result = await profileStore.savePlayerAvatar(props.player.id, file)
  if (!result.error) await loadDetails()
}

const messageUser = (user) => {
  if (!user?.user_id || user.user_id === authStore.user?.id) return
  router.push({ path: '/messages', query: { user: user.user_id, from: 'roster' } })
}

watch(() => [props.teamId, props.player?.id], loadDetails, { immediate: true })
</script>
