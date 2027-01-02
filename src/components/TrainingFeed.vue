<template>
  <div class="card space-y-3" data-testid="training-feed">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Training feed</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">{{ intro }}</p>
    </div>

    <div v-if="isStaff" class="flex flex-wrap gap-2">
      <input v-model="playerSearch" class="input-field" placeholder="Search private posts by player name" data-testid="training-feed-player-search" @input="reload" />
    </div>

    <form v-if="canCompose" class="space-y-2" novalidate data-testid="training-feed-composer" @submit.prevent="submit">
      <textarea v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write a post" data-testid="training-feed-body"></textarea>
      <div v-if="isStaff" class="flex flex-wrap gap-3 text-sm">
        <label class="inline-flex items-center gap-2">
          <input v-model="audience" type="radio" value="private" data-testid="training-audience-private" />
          Private
        </label>
        <label class="inline-flex items-center gap-2">
          <input v-model="audience" type="radio" value="public" data-testid="training-audience-public" />
          Public
        </label>
      </div>
      <select v-if="isStaff && audience === 'private'" v-model="playerId" class="input-field" data-testid="training-feed-player">
        <option value="">Choose a player</option>
        <option v-for="row in roster" :key="row.player_id" :value="row.player_id">{{ playerName(row.player) }}</option>
      </select>
      <select v-else-if="!isStaff && players.length > 1" v-model="playerId" class="input-field" data-testid="training-feed-own-player">
        <option v-for="player in players" :key="player.id" :value="player.id">{{ playerName(player) }}</option>
      </select>
      <FormError :message="postError" testid="training-feed-error" />
      <button type="submit" class="btn btn-primary text-sm" :disabled="saving" data-testid="training-feed-submit">{{ saving ? 'Posting...' : 'Post' }}</button>
    </form>

    <p v-if="!posts.length" class="text-sm text-gray-600 dark:text-gray-300">No posts yet.</p>
    <FeedThread
      v-for="post in posts"
      :key="post.id"
      :post="post"
      :title="post.author_name"
      :subtitle="subtitle(post)"
      :created-at="post.created_at"
      :can-interact="true"
      :show-avatar="true"
      :avatar-src="post.author_avatar_url || ''"
      :badge="subtitle(post)"
      :testid="`training-post-${post.id}`"
      @changed="reload"
    >
      <template v-if="isStaff && !post.is_public" #menu>
        <button type="button" class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700" data-testid="training-promote" @click="promote(post)">
          Promote to public
        </button>
      </template>
    </FeedThread>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { useFeedStore } from '../stores/feeds.js'
import { useRosterStore } from '../stores/roster.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { useNotificationStore } from '../stores/notifications.js'
import FeedThread from './FeedThread.vue'
import FormError from './FormError.vue'

const props = defineProps({
  trainingId: { type: String, required: true }
})

const feedStore = useFeedStore()
const rosterStore = useRosterStore()
const manage = useTrainingManageStore()
const membership = useTrainingMembershipStore()
const notificationStore = useNotificationStore()

const posts = ref([])
const draft = ref('')
const saving = ref(false)
const audience = ref('private')
const playerId = ref('')
const playerSearch = ref('')
const postError = ref('')

const isStaff = computed(() => membership.isStaff)
const players = computed(() => rosterStore.myPlayers)
const roster = computed(() => manage.roster)
const canCompose = computed(() => isStaff.value || membership.isPlayerSide)
const intro = computed(() => (isStaff.value
  ? 'Public posts go to followers. Private posts stay with one player and their guardians.'
  : 'Your posts stay private between your family and training staff.'))

const playerName = (player) => `${player?.first_name || ''} ${player?.last_name || ''}`.trim()

const subtitle = (post) => {
  if (post.is_public) return 'Public'
  return post.training_player_name ? `Private · ${post.training_player_name}` : 'Private'
}

const reload = async () => {
  const { data, error } = await supabase.rpc('get_training_home_feed', {
    p_training_id: props.trainingId,
    p_limit: 50,
    p_player_name: isStaff.value ? playerSearch.value : null
  })
  if (error) {
    console.error('Error loading training feed:', error)
    posts.value = []
    return
  }
  posts.value = data || []
  await feedStore.loadDescendants(posts.value.map(post => post.id))
  await feedStore.markRead('post', posts.value.map(post => post.id))
}

const submit = async () => {
  postError.value = ''
  if (!draft.value.trim()) {
    postError.value = 'Write a post before submitting.'
    return
  }
  if (isStaff.value && audience.value === 'private' && !playerId.value) {
    postError.value = 'Choose a player for a private post.'
    return
  }
  saving.value = true
  const { error } = await supabase.rpc('create_training_feed_post', {
    p_training_id: props.trainingId,
    p_body: draft.value,
    p_public: isStaff.value && audience.value === 'public',
    p_player_id: audience.value === 'public' ? null : (playerId.value || players.value[0]?.id || null)
  })
  saving.value = false
  if (error) {
    postError.value = error.message || 'Could not post.'
    return
  }
  draft.value = ''
  await reload()
}

const promote = async (post) => {
  await supabase.rpc('promote_training_post', { p_post_id: post.id })
  await reload()
}

onMounted(async () => {
  if (!rosterStore.myPlayers.length) await rosterStore.loadRosterContext()
  await manage.loadRoster(props.trainingId)
  const trainingPlayer = players.value.find(player => roster.value.some(row => row.player_id === player.id)) || players.value[0]
  if (!playerId.value && trainingPlayer) playerId.value = trainingPlayer.id
  await reload()
})

watch(() => props.trainingId, reload)
</script>
