<template>
  <div class="card space-y-4" data-testid="tournament-feed">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Tournament feed</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Public posts from tournament staff.</p>
    </div>
    <form v-if="canPost" class="space-y-3" data-testid="tournament-feed-composer" @submit.prevent="submit">
      <textarea v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write a public post"></textarea>
      <button type="submit" class="btn btn-primary text-sm" :disabled="saving">{{ saving ? 'Posting...' : 'Post' }}</button>
    </form>
    <p v-if="!feedStore.tournamentPosts.length" class="text-sm text-gray-600 dark:text-gray-300">No posts yet.</p>
    <FeedPostCard
      v-for="post in feedStore.tournamentPosts"
      :key="post.id"
      :title="post.author_name"
      subtitle="Public"
      :body="post.body"
      :created-at="post.created_at"
      testid="tournament-feed-post"
    >
      <template #actions>
        <button
          v-if="canPost || post.author_id === authStore.user?.id"
          type="button"
          class="btn text-sm bg-red-100 text-red-700"
          @click="remove(post)"
        >
          Delete
        </button>
      </template>
    </FeedPostCard>
  </div>
</template>

<script setup>
import { onMounted, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from './FeedPostCard.vue'

const props = defineProps({
  tournamentId: { type: String, required: true },
  canPost: { type: Boolean, default: false }
})

const authStore = useAuthStore()
const feedStore = useFeedStore()
const draft = ref('')
const saving = ref(false)

const submit = async () => {
  saving.value = true
  const result = await feedStore.createTournamentPost(props.tournamentId, draft.value)
  saving.value = false
  if (!result.error) draft.value = ''
}

const remove = async (post) => {
  await feedStore.deletePost(post.id, () => feedStore.loadTournamentFeed(props.tournamentId))
}

const reload = async () => {
  await feedStore.loadTournamentFeed(props.tournamentId)
  await feedStore.markRead('post', feedStore.tournamentPosts.map(post => post.id))
}

onMounted(reload)
watch(() => props.tournamentId, reload)
</script>
