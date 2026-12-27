<template>
  <div class="card space-y-4" data-testid="inquiry-list">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Inquiries</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Staff-only posts about games and tournaments.</p>
    </div>
    <p v-if="!feedStore.inquiries.length" class="text-sm text-gray-600 dark:text-gray-300">No inquiries yet.</p>
    <FeedPostCard
      v-for="post in feedStore.inquiries"
      :key="post.id"
      :title="post.author_name"
      :subtitle="inquiryLabel(post)"
      :body="post.body"
      :created-at="post.created_at"
      testid="inquiry-post"
    />
  </div>
</template>

<script setup>
import { onMounted, watch } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from './FeedPostCard.vue'

const props = defineProps({
  kind: { type: String, required: true },
  ownerId: { type: String, required: true }
})

const feedStore = useFeedStore()

const inquiryLabel = (post) => {
  const fromName = post.from_name || 'Staff'
  const toName = post.owner_name || 'Staff'
  if (post.from_kind === props.kind && post.from_id === props.ownerId) return `Sent to ${toName}`
  return `From ${fromName}`
}

const reload = async () => {
  await feedStore.loadInquiries(props.kind, props.ownerId)
  await feedStore.markRead('inquiry', feedStore.inquiries.map(post => post.id))
}

onMounted(reload)
watch(() => [props.kind, props.ownerId], reload)
</script>
