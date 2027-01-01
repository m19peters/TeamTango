<template>
  <article
    :class="[
      compact
        ? 'rounded-lg px-3 py-2 space-y-1.5 bg-black/[0.03] dark:bg-white/[0.04]'
        : ['rounded-xl border border-gray-200 dark:border-slate-700 p-4 space-y-3', shadeClass],
      'transition-shadow duration-500',
      highlighted ? 'ring-2 ring-primary-500 dark:ring-primary-400' : ''
    ]"
    :data-testid="testid"
    :data-feed-id="post?.id"
    :data-feed-highlighted="highlighted ? 'true' : undefined"
    :data-audience-shade="compact ? undefined : shade"
  >
    <div class="flex items-start justify-between gap-3">
      <div class="flex items-start gap-2 min-w-0">
        <router-link
          v-if="avatarTo"
          :to="avatarTo"
          class="shrink-0"
          data-testid="feed-post-tournament-avatar"
          :aria-label="`Open ${avatarName || title}`"
          @click.stop
        >
          <UserAvatar :src="avatarSrc" :name="avatarName || title" :size="compact ? 'sm' : 'md'" />
        </router-link>
        <UserAvatar
          v-else-if="showAvatar"
          :src="avatarSrc"
          :name="avatarName || title"
          :size="compact ? 'sm' : 'md'"
          data-testid="feed-post-user-avatar"
        />
        <div class="min-w-0">
          <p class="font-medium text-gray-900 dark:text-gray-100 truncate" :class="compact ? 'text-xs' : 'text-sm'">{{ title }}</p>
          <p class="text-xs text-gray-500">{{ subtitle }}<span v-if="subtitle && timeLabel"> · </span>{{ timeLabel }}</p>
        </div>
      </div>
      <slot name="menu" />
    </div>
    <p v-if="badge" class="inline-flex text-xs font-medium px-2 py-0.5 rounded-full bg-amber-100 text-amber-900 dark:bg-amber-900/40 dark:text-amber-100" data-testid="feed-post-badge">
      {{ badge }}
    </p>
    <p class="text-gray-800 dark:text-gray-100 whitespace-pre-wrap" :class="compact ? 'text-sm' : 'text-sm'">
      <template v-for="(part, index) in bodyParts" :key="index">
        <router-link
          v-if="part.to"
          :to="part.to"
          class="text-primary-700 dark:text-primary-300 underline"
          data-testid="feed-post-link"
          @click.stop
        >{{ part.text }}</router-link>
        <TeamNameLink
          v-else-if="part.teamId"
          :team-id="part.teamId"
          :name="part.text"
        />
        <template v-else>{{ part.text }}</template>
      </template>
    </p>
    <slot name="audience" />
    <p v-if="meta" class="text-xs text-gray-500">{{ meta }}</p>
    <slot name="summary" />
    <slot name="actions" />
    <slot name="thread" />
  </article>
</template>

<script setup>
import { computed } from 'vue'
import { audienceShade, audienceShadeClass } from '../utils/feedAudience.js'
import { parseFeedBody } from '../utils/feedBody.js'
import TeamNameLink from './TeamNameLink.vue'
import UserAvatar from './UserAvatar.vue'

const props = defineProps({
  title: { type: String, default: '' },
  subtitle: { type: String, default: '' },
  body: { type: String, default: '' },
  meta: { type: String, default: '' },
  badge: { type: String, default: '' },
  createdAt: { type: String, default: '' },
  testid: { type: String, default: 'feed-post' },
  post: { type: Object, default: null },
  compact: { type: Boolean, default: false },
  highlighted: { type: Boolean, default: false },
  showAvatar: { type: Boolean, default: false },
  avatarSrc: { type: String, default: '' },
  avatarName: { type: String, default: '' },
  avatarTo: { type: String, default: '' }
})

const shade = computed(() => audienceShade(props.post))
const shadeClass = computed(() => (props.post ? audienceShadeClass(props.post) : 'bg-white dark:bg-slate-800'))
const bodyParts = computed(() => parseFeedBody(props.body))

const timeLabel = computed(() => {
  if (!props.createdAt) return ''
  return new Date(props.createdAt).toLocaleString('en-US', {
    month: 'numeric',
    day: 'numeric',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit'
  })
})
</script>
