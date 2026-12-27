<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-6 space-y-4">
      <div>
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Feed</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Public posts, scores, and availability from teams and tournaments you follow.</p>
      </div>
      <p v-if="feedStore.loading" class="text-sm text-gray-600 dark:text-gray-300">Loading Feed...</p>
      <p v-else-if="!publicItems.length" class="text-sm text-gray-600 dark:text-gray-300" data-testid="feed-empty">Nothing new from the assignments you follow.</p>
      <FeedPostCard
        v-for="item in publicItems"
        :key="`${item.item_kind}-${item.item_id}`"
        :title="item.owner_name"
        :subtitle="itemLabel(item)"
        :body="item.body"
        :created-at="item.created_at"
        :testid="`for-you-${item.item_kind}`"
      />
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from '../components/FeedPostCard.vue'

const feedStore = useFeedStore()

const publicItems = computed(() => feedStore.forYou.filter((item) => {
  if (item.item_kind === 'score' || item.item_kind === 'availability') return true
  return item.item_kind === 'post' && item.payload?.is_public === true
}))

const itemLabel = (item) => {
  if (item.item_kind === 'score') return 'Score'
  if (item.item_kind === 'availability') return 'Availability'
  return `${item.author_name || 'TeamTango user'} · Public`
}

onMounted(async () => {
  await feedStore.loadForYou()
  const posts = publicItems.value.filter(item => item.item_kind === 'post').map(item => item.item_id)
  const scores = publicItems.value.filter(item => item.item_kind === 'score').map(item => item.item_id)
  const availability = publicItems.value.filter(item => item.item_kind === 'availability').map(item => item.item_id)
  await feedStore.markRead('post', posts)
  await feedStore.markRead('score', scores)
  await feedStore.markRead('availability', availability)
})
</script>
