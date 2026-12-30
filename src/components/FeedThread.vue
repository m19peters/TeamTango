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
    :compact="compact"
    :highlighted="highlighted"
    :show-avatar="showAvatar"
    :avatar-src="avatarTo ? avatarSrc : (avatarSrc || post.author_avatar_url || '')"
    :avatar-name="avatarName || post.author_name || title"
    :avatar-to="avatarTo"
  >
    <template #menu>
      <div v-if="hasMenu" class="relative shrink-0" data-testid="feed-post-menu" @click.stop>
        <button
          type="button"
          class="p-1 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
          aria-label="Post actions"
          data-testid="feed-post-menu-button"
          @click="toggleMenu"
        >
          <svg viewBox="0 0 24 24" class="w-5 h-5" fill="currentColor" aria-hidden="true">
            <circle cx="6" cy="12" r="1.6" />
            <circle cx="12" cy="12" r="1.6" />
            <circle cx="18" cy="12" r="1.6" />
          </svg>
        </button>
        <div
          v-if="menuOpen"
          class="absolute right-0 mt-1 w-44 rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg py-1 z-20"
          data-testid="feed-post-menu-panel"
          @click="menuOpen = false"
        >
          <slot name="menu" />
        </div>
      </div>
    </template>

    <template v-if="slots.audience" #audience>
      <slot name="audience" />
    </template>

    <template #actions>
      <slot name="editor" />
      <div v-if="reactionTotal || commentCount" class="flex items-center justify-between gap-3 text-xs text-gray-500">
        <div v-if="reactionTotal" class="flex items-center gap-1.5" data-testid="feed-reaction-summary">
          <span v-if="post.reaction_up" class="inline-flex items-center gap-0.5 text-sky-600" data-testid="feed-reaction-shown-up">
            <FeedReactionIcon emoji="up" :filled="myReaction === 'up'" />{{ post.reaction_up }}
          </span>
          <span v-if="post.reaction_down" class="inline-flex items-center gap-0.5 text-slate-500" data-testid="feed-reaction-shown-down">
            <FeedReactionIcon emoji="down" :filled="myReaction === 'down'" />{{ post.reaction_down }}
          </span>
          <span v-if="post.reaction_heart" class="inline-flex items-center gap-0.5 text-rose-500" data-testid="feed-reaction-shown-heart">
            <FeedReactionIcon emoji="heart" filled />{{ post.reaction_heart }}
          </span>
          <span v-if="myReaction" class="sr-only" data-testid="feed-my-reaction">{{ myReaction }}</span>
        </div>
        <button
          v-if="commentCount"
          type="button"
          class="ml-auto hover:underline"
          data-testid="feed-comment-count"
          @click="commentsOpen = true"
        >
          {{ commentCount }} {{ commentCount === 1 ? 'comment' : 'comments' }}
        </button>
      </div>

      <div class="flex items-center gap-1">
        <div v-if="canInteract" class="relative" data-testid="feed-reactions" @click.stop>
          <button
            type="button"
            class="inline-flex items-center justify-center p-1.5 rounded-full text-gray-500 hover:bg-black/5 dark:hover:bg-white/10"
            :class="myReactionClass"
            data-testid="feed-react-button"
            :aria-label="myReactionLabel"
            :aria-pressed="Boolean(myReaction)"
            @click="togglePicker"
          >
            <FeedReactionIcon :emoji="myReaction || 'react'" :filled="Boolean(myReaction)" />
          </button>
          <div
            v-if="pickerOpen"
            class="absolute left-0 bottom-full mb-1 flex items-center gap-1 rounded-full border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg px-2 py-1 z-20"
            data-testid="feed-react-picker"
          >
            <button type="button" class="p-1.5 rounded-full hover:bg-sky-50 text-sky-600" :class="myReaction === 'up' ? 'bg-sky-50' : ''" aria-label="Thumbs up" data-testid="feed-react-up" @click="react('up')">
              <FeedReactionIcon emoji="up" :filled="myReaction === 'up'" />
            </button>
            <button type="button" class="p-1.5 rounded-full hover:bg-slate-100 text-slate-600" :class="myReaction === 'down' ? 'bg-slate-100' : ''" aria-label="Thumbs down" data-testid="feed-react-down" @click="react('down')">
              <FeedReactionIcon emoji="down" :filled="myReaction === 'down'" />
            </button>
            <button type="button" class="p-1.5 rounded-full hover:bg-rose-50 text-rose-500" :class="myReaction === 'heart' ? 'bg-rose-50' : ''" aria-label="Heart" data-testid="feed-react-heart" @click="react('heart')">
              <FeedReactionIcon emoji="heart" :filled="myReaction === 'heart'" />
            </button>
          </div>
        </div>
        <button
          v-if="allowComments"
          type="button"
          class="inline-flex items-center px-2 py-1 rounded-lg text-sm text-gray-600 dark:text-gray-300 hover:bg-black/5 dark:hover:bg-white/10"
          data-testid="feed-comment-toggle"
          @click="commentsOpen = !commentsOpen"
        >
          Comment
        </button>
        <slot name="action" />
      </div>

      <div v-if="allowComments && commentsOpen" class="space-y-2" data-testid="feed-comments">
        <div v-if="replies.length" class="space-y-1 pl-2" data-testid="feed-replies">
          <FeedThread
            v-for="reply in replies"
            :key="reply.id"
            :post="reply"
            :subtitle="reply.author_role || ''"
            :can-interact="canInteract"
            :can-manage-comments="canManageComments"
            compact
            :testid="`feed-reply-${reply.id}`"
            @changed="$emit('changed')"
            @delete-reply="$emit('delete-reply', $event)"
          >
            <template v-if="canManageReply(reply)" #menu>
              <button
                type="button"
                class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
                data-testid="feed-delete-reply"
                @click="$emit('delete-reply', reply)"
              >
                Delete
              </button>
            </template>
          </FeedThread>
        </div>
        <form v-if="canInteract" class="space-y-2" data-testid="feed-reply-form" @submit.prevent="submitReply">
          <textarea
            v-model="draft"
            class="input-field"
            rows="2"
            maxlength="2000"
            placeholder="Write a comment"
            data-testid="feed-reply-body"
          ></textarea>
          <button type="submit" class="btn btn-primary text-sm" :disabled="saving" data-testid="feed-reply-submit">
            {{ saving ? 'Posting...' : 'Post comment' }}
          </button>
        </form>
      </div>
    </template>
  </FeedPostCard>
</template>

<script setup>
import { computed, inject, onMounted, onUnmounted, ref, useSlots, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import FeedPostCard from './FeedPostCard.vue'
import FeedReactionIcon from './FeedReactionIcon.vue'

defineOptions({ name: 'FeedThread' })

const props = defineProps({
  post: { type: Object, required: true },
  title: { type: String, default: '' },
  subtitle: { type: String, default: '' },
  meta: { type: String, default: '' },
  badge: { type: String, default: '' },
  testid: { type: String, default: 'feed-post' },
  canInteract: { type: Boolean, default: false },
  editing: { type: Boolean, default: false },
  canManageComments: { type: Boolean, default: false },
  allowComments: { type: Boolean, default: true },
  startOpen: { type: Boolean, default: false },
  compact: { type: Boolean, default: false },
  showAvatar: { type: Boolean, default: true },
  avatarSrc: { type: String, default: '' },
  avatarName: { type: String, default: '' },
  avatarTo: { type: String, default: '' }
})

const emit = defineEmits(['changed', 'delete-reply'])
const slots = useSlots()
const feedStore = useFeedStore()
const authStore = useAuthStore()
const commentsOpen = ref(props.startOpen)
const pickerOpen = ref(false)
const menuOpen = ref(false)
const draft = ref('')
const saving = ref(false)

const revealScope = inject('feedRevealScope', null)
const reveal = computed(() => (revealScope && feedStore.reveal?.scope === revealScope ? feedStore.reveal : null))
const highlighted = computed(() => Boolean(reveal.value?.highlighted
  && (reveal.value.postId === props.post.id || reveal.value.replyId === props.post.id)))

watch(() => reveal.value?.expandIds, (expandIds) => {
  if (expandIds?.includes(props.post.id)) commentsOpen.value = true
}, { immediate: true })

const replies = computed(() => feedStore.repliesFor(props.post.id))
const commentCount = computed(() => props.post.reply_count || replies.value.length || 0)
const reactionTotal = computed(() => (props.post.reaction_up || 0) + (props.post.reaction_down || 0) + (props.post.reaction_heart || 0))
const hasMenu = computed(() => Boolean(slots.menu))
const myReaction = computed(() => {
  if (props.post.my_reaction_heart) return 'heart'
  if (props.post.my_reaction_up) return 'up'
  if (props.post.my_reaction_down) return 'down'
  return ''
})
const myReactionLabel = computed(() => {
  if (myReaction.value === 'up') return 'Your reaction: thumbs up'
  if (myReaction.value === 'down') return 'Your reaction: thumbs down'
  if (myReaction.value === 'heart') return 'Your reaction: heart'
  return 'React'
})
const myReactionClass = computed(() => {
  if (myReaction.value === 'up') return 'text-sky-600'
  if (myReaction.value === 'down') return 'text-slate-700 dark:text-slate-200'
  if (myReaction.value === 'heart') return 'text-rose-500'
  return ''
})

const canManageReply = (reply) => props.canManageComments || reply.author_id === authStore.user?.id

const closePopovers = () => {
  pickerOpen.value = false
  menuOpen.value = false
}

const togglePicker = () => {
  menuOpen.value = false
  pickerOpen.value = !pickerOpen.value
}

const toggleMenu = () => {
  pickerOpen.value = false
  menuOpen.value = !menuOpen.value
}

const react = async (emoji) => {
  pickerOpen.value = false
  const result = await feedStore.toggleReaction(props.post.id, emoji)
  if (!result.error) emit('changed')
}

const submitReply = async () => {
  saving.value = true
  const result = await feedStore.createReply(props.post.id, draft.value)
  saving.value = false
  if (!result.error) {
    draft.value = ''
    commentsOpen.value = true
    emit('changed')
  }
}

watch(() => props.editing, (editing) => {
  if (editing) closePopovers()
})

onMounted(() => document.addEventListener('click', closePopovers))
onUnmounted(() => document.removeEventListener('click', closePopovers))
</script>
