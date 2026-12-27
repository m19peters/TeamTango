<template>
  <div class="card space-y-4" data-testid="inquiry-list">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Inquiries</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Staff-only posts about games and {{ inquiryNoun }}.</p>
    </div>
    <p v-if="!feedStore.inquiries.length" class="text-sm text-gray-600 dark:text-gray-300">No inquiries yet.</p>
    <FeedThread
      v-for="post in feedStore.inquiries"
      :key="post.id"
      :post="post"
      :title="post.author_name"
      :subtitle="inquiryLabel(post)"
      :badge="sentBadge(post)"
      :can-interact="true"
      :testid="`inquiry-post-${post.id}`"
      @changed="reloadPosts"
      @delete-reply="removeReply"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, watch } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import FeedThread from './FeedThread.vue'

const props = defineProps({
  kind: { type: String, required: true },
  ownerId: { type: String, required: true },
  eventKind: { type: String, default: 'tournament' }
})

const feedStore = useFeedStore()
const inquiryNoun = computed(() => (props.eventKind === 'training' ? 'trainings' : 'tournaments'))

const isSent = (post) => post.from_kind === props.kind && post.from_id === props.ownerId

const inquiryLabel = (post) => {
  const fromName = post.from_name || 'Staff'
  const toName = post.owner_name || 'Staff'
  if (isSent(post)) return `Sent to ${toName}`
  return `From ${fromName}`
}

const sentBadge = (post) => (isSent(post) ? 'Sent message' : '')

const reloadPosts = async () => {
  await feedStore.loadInquiries(props.kind, props.ownerId)
}

const removeReply = async (reply) => {
  await feedStore.deletePost(reply.id, reloadPosts)
}

const reload = async () => {
  await feedStore.loadInquiries(props.kind, props.ownerId)
  const ids = feedStore.inquiries.map(post => post.id)
  await feedStore.markRead('inquiry', [...ids, ...feedStore.descendantIds(ids)])
}

onMounted(reload)
watch(() => [props.kind, props.ownerId], reload)
</script>
