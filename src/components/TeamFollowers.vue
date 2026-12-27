<template>
  <div class="card space-y-3" data-testid="team-followers">
    <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Followers</h2>
    <p v-if="loading" class="text-sm text-gray-600 dark:text-gray-300">Loading followers...</p>
    <p v-else-if="errorMessage" class="text-sm text-red-600" data-testid="team-followers-error">{{ errorMessage }}</p>
    <p v-else-if="!followers.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="team-followers-empty">No followers yet.</p>
    <ul v-else class="divide-y divide-gray-100 dark:divide-slate-700">
      <li v-for="follower in followers" :key="follower.user_id">
        <button
          type="button"
          class="w-full flex items-center gap-3 py-3 text-left rounded-lg hover:bg-gray-50 dark:hover:bg-slate-700"
          data-testid="team-follower"
          @click="selected = follower"
        >
          <UserAvatar :src="follower.avatar_url" :name="follower.display_name" />
          <span class="min-w-0 font-medium text-gray-900 dark:text-gray-100 truncate">{{ follower.display_name }}</span>
        </button>
      </li>
    </ul>

    <FollowerSummaryModal
      v-if="selected"
      :user-id="selected.user_id"
      :name="selected.display_name"
      back-label="Followers"
      @close="selected = null"
    />
  </div>
</template>

<script setup>
import { ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import UserAvatar from './UserAvatar.vue'
import FollowerSummaryModal from './FollowerSummaryModal.vue'

const props = defineProps({
  teamId: { type: String, required: true }
})

const followers = ref([])
const loading = ref(false)
const errorMessage = ref('')
const selected = ref(null)

const load = async (teamId) => {
  followers.value = []
  selected.value = null
  errorMessage.value = ''
  loading.value = true
  const { data, error } = await supabase.rpc('get_team_followers', { p_team_id: teamId })
  if (teamId !== props.teamId) return
  loading.value = false
  if (error) {
    console.error('Error loading team followers:', error)
    errorMessage.value = 'Could not load followers.'
    return
  }
  followers.value = data || []
}

watch(() => props.teamId, load, { immediate: true })
</script>
