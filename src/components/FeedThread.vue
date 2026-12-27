<template>
  <FeedPostCard
    :title="title || post.author_name"
    :subtitle="subtitle"
    :body="editing ? '' : post.body"
    :meta="meta"
    :badge="badge"
    :created-at="post.created_at"
    :testid="testid"
    :post="post"
  >
    <template #actions>
      <slot name="actions" />
      <div v-if="canInteract" class="flex flex-wrap items-center gap-1 w-full" data-testid="feed-reactions">
        <button
          type="button"
          class="btn btn-secondary text-xs px-2 py-1"
          :class="post.my_reaction_up ? 'ring-2 ring-primary-500' : ''"
          data-testid="feed-react-up"
          @click="react('up')"
        >
          Thumbs up {{ post.reaction_up || 0 }}
        </button>
        <button
          type="button"
          class="btn btn-secondary text-xs px-2 py-1"
          :class="post.my_reaction_down ? 'ring-2 ring-primary-500' : ''"
          data-testid="feed-react-down"
          @click="react('down')"
        >
          Thumbs down {{ post.reaction_down || 0 }}
        </button>
        <button
          type="button"
          class="btn btn-secondary text-xs px-2 py-1"
          :class="post.my_reaction_heart ? 'ring-2 ring-primary-500' : ''"
          data-testid="feed-react-heart"
          @click="react('heart')"
        >
          Heart {{ post.reaction_heart || 0 }}
        </button>
        <button
          type="button"
          class="btn btn-secondary text-xs px-2 py-1"
          data-testid="feed-reply-toggle"
          @click="replyOpen = !replyOpen"
        >
          Reply
        </button>
      </div>
      <p v-else-if="hasCounts" class="text-xs text-gray-500 w-full">
        Thumbs up {{ post.reaction_up || 0 }} · Thumbs down {{ post.reaction_down || 0 }} · Heart {{ post.reaction_heart || 0 }}
      </p>
      <form v-if="canInteract && replyOpen" class="w-full space-y-2" data-testid="feed-reply-form" @submit.prevent="submitReply">
        <textarea
          v-model="draft"
          class="input-field"
          rows="2"
          maxlength="2000"
          placeholder="Write a reply"
          data-testid="feed-reply-body"
        ></textarea>
        <button type="submit" class="btn btn-primary text-sm" :disabled="saving" data-testid="feed-reply-submit">
          {{ saving ? 'Replying...' : 'Post reply' }}
        </button>
      </form>
    </template>
    <template #thread>
      <div v-if="replies.length" class="space-y-2 pl-3 border-l border-gray-200 dark:border-slate-600" data-testid="feed-replies">
        <FeedThread
          v-for="reply in replies"
          :key="reply.id"
          :post="reply"
          :subtitle="reply.author_role || ''"
          :can-interact="canInteract"
          :testid="`feed-reply-${reply.id}`"
          @changed="$emit('changed')"
        />
      </div>
    </template>
  </FeedPostCard>
</template>

<script setup>
import { computed, ref } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from './FeedPostCard.vue'

defineOptions({ name: 'FeedThread' })

const props = defineProps({
  post: { type: Object, required: true },
  title: { type: String, default: '' },
  subtitle: { type: String, default: '' },
  meta: { type: String, default: '' },
  badge: { type: String, default: '' },
  testid: { type: String, default: 'feed-post' },
  canInteract: { type: Boolean, default: false },
  editing: { type: Boolean, default: false }
})

const emit = defineEmits(['changed'])
const feedStore = useFeedStore()
const replyOpen = ref(false)
const draft = ref('')
const saving = ref(false)

const replies = computed(() => feedStore.repliesFor(props.post.id))
const hasCounts = computed(() => (props.post.reaction_up || props.post.reaction_down || props.post.reaction_heart))

const react = async (emoji) => {
  const result = await feedStore.toggleReaction(props.post.id, emoji)
  if (!result.error) emit('changed')
}

const submitReply = async () => {
  saving.value = true
  const result = await feedStore.createReply(props.post.id, draft.value)
  saving.value = false
  if (!result.error) {
    draft.value = ''
    replyOpen.value = false
    emit('changed')
  }
}
</script>
