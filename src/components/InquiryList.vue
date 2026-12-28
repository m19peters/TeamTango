<template>
  <div ref="feedRoot" class="card space-y-4" data-testid="inquiry-list">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Inquiries</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Staff-only posts about games and {{ inquiryNoun }}.</p>
    </div>
    <p v-if="!visibleInquiries.length" class="text-sm text-gray-600 dark:text-gray-300">No inquiries yet.</p>
    <FeedThread
      v-for="post in visibleInquiries"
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
import { computed, onMounted, ref, watch } from 'vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { useFeedStore } from '../stores/feeds.js'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import FeedThread from './FeedThread.vue'

const props = defineProps({
  kind: { type: String, required: true },
  ownerId: { type: String, required: true },
  eventKind: { type: String, default: 'tournament' },
  preRegistrationOnly: { type: Boolean, default: false }
})

const feedStore = useFeedStore()
const manage = useTournamentManageStore()
const inquiryNoun = computed(() => (props.eventKind === 'training' ? 'trainings' : 'tournaments'))
const registeredTeamIds = computed(() => new Set(
  manage.registrations.filter(row => row.status === 'registered').map(row => row.team_id)
))
const inquiryTeamId = (post) => (post.from_kind === 'team' ? post.from_id : (post.owner_kind === 'team' ? post.owner_id : null))
const visibleInquiries = computed(() => {
  if (!props.preRegistrationOnly || props.kind !== 'tournament') return feedStore.inquiries
  return feedStore.inquiries.filter(post => {
    const teamId = inquiryTeamId(post)
    return teamId && !registeredTeamIds.value.has(teamId)
  })
})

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

const feedRoot = ref(null)
const { settle } = useFeedTarget({
  root: feedRoot,
  matches: target => target.surface === 'home' && target.section === 'inquiries' && target.kind === props.kind && target.ownerId === props.ownerId,
  reload: reloadPosts,
  hasPost: target => feedStore.inquiries.some(post => post.id === target.postId)
})

const reload = async () => {
  const token = feedStore.target?.token
  await feedStore.loadInquiries(props.kind, props.ownerId)
  if (props.preRegistrationOnly && props.kind === 'tournament') await manage.loadRegistrations(props.ownerId)
  await settle(token)
  const ids = visibleInquiries.value.map(post => post.id)
  await feedStore.markRead('inquiry', [...ids, ...feedStore.descendantIds(ids)])
}

onMounted(reload)
watch(() => [props.kind, props.ownerId], reload)
</script>
