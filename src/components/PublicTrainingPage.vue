<template>
  <div class="space-y-4" data-testid="public-training-page">
    <div v-if="loading" class="py-8 text-center text-sm text-gray-600 dark:text-gray-300">Loading training...</div>
    <div v-else-if="errorMessage" class="py-8 text-center text-sm text-red-600">{{ errorMessage }}</div>
    <template v-else-if="training">
      <div class="card space-y-3">
        <div class="flex items-start gap-3 sm:gap-4">
          <div class="w-16 h-16 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold shrink-0">
            <img v-if="training.logo_url" :src="training.logo_url" :alt="`${training.name} logo`" class="w-full h-full object-cover" />
            <span v-else>{{ training.name.charAt(0) }}</span>
          </div>
          <div class="min-w-0 flex-1 space-y-2">
            <div class="flex flex-col items-start gap-2 sm:flex-row sm:items-start sm:justify-between sm:gap-3">
              <h1 class="min-w-0 text-2xl font-bold text-gray-900 dark:text-gray-100 break-words">{{ training.name }}</h1>
              <div class="shrink-0" data-testid="public-training-page-follow">
                <FollowButton kind="training" :target-id="training.id" />
              </div>
            </div>
            <p class="text-sm text-gray-600 dark:text-gray-300">Training</p>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ training.sports?.name || 'Sport not set' }}</p>
          </div>
        </div>
        <p v-if="training.description" class="text-sm">{{ training.description }}</p>
        <p v-if="followerLabel" class="text-sm text-gray-700 dark:text-gray-200" data-testid="public-training-page-followers">{{ followerLabel }}</p>
        <p v-if="training.join_code" class="text-xs text-gray-400" data-testid="public-training-page-id">Training ID {{ training.join_code }}</p>
      </div>

      <div class="card space-y-3" data-testid="public-training-page-posts">
        <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Public posts</h2>
        <p v-if="!publicPosts.length" class="text-sm text-gray-600 dark:text-gray-300">No public posts yet.</p>
        <FeedThread
          v-for="post in publicPosts"
          :key="post.id"
          :post="post"
          :title="post.author_name"
          subtitle="Public"
          :can-interact="authStore.isAuthenticated"
          testid="public-training-post"
          @changed="feedStore.loadPublicTrainingPosts(training.id)"
        />
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, provide, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { useFeedStore } from '../stores/feeds.js'
import { useTrainingStore } from '../stores/trainings.js'
import FollowButton from './FollowButton.vue'
import FeedThread from './FeedThread.vue'

const props = defineProps({
  trainingId: { type: String, required: true }
})

const authStore = useAuthStore()
const followStore = useFollowStore()
const feedStore = useFeedStore()
const trainingStore = useTrainingStore()
provide('feedTeamLinkContext', {
  pageTeamId: null,
  backLabel: 'Training',
  ancestors: []
})

const loading = ref(true)
const errorMessage = ref('')
const training = ref(null)
const publicPosts = computed(() => feedStore.trainingPublicPosts.filter(post =>
  post.owner_id === props.trainingId && post.is_public === true
))

const followerLabel = computed(() => {
  const count = followStore.followerCount('training', props.trainingId)
  if (count == null) return ''
  return count === 1 ? '1 follower' : `${count} followers`
})

const loadTrainingPage = async (trainingId) => {
  loading.value = true
  errorMessage.value = ''
  training.value = null
  try {
    if (authStore.isAuthenticated) await followStore.loadFollows()
    const [{ data, error }] = await Promise.all([
      trainingStore.loadTraining(trainingId),
      followStore.loadFollowCounts('training', [trainingId]),
      authStore.isAuthenticated ? feedStore.loadPublicTrainingPosts(trainingId) : Promise.resolve()
    ])
    if (trainingId !== props.trainingId) return
    if (error) throw error
    if (!data) {
      errorMessage.value = 'Training not found.'
      return
    }
    training.value = data
  } catch (error) {
    console.error('Error loading public training page:', error)
    errorMessage.value = 'Could not load this training.'
  } finally {
    if (trainingId === props.trainingId) loading.value = false
  }
}

watch(() => props.trainingId, loadTrainingPage, { immediate: true })
</script>
