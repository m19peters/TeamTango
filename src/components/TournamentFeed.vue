<template>
  <div ref="feedRoot" class="card space-y-4" data-testid="tournament-feed">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ feedTitle }}</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Public posts from {{ kindNoun }} staff.</p>
    </div>
    <form v-if="canPost" class="space-y-3" data-testid="tournament-feed-composer" @submit.prevent="submit">
      <textarea v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write a public post"></textarea>
      <button type="submit" class="btn btn-primary text-sm" :disabled="saving">{{ saving ? 'Posting...' : 'Post' }}</button>
    </form>
    <HomeFeedControls
      :has-older="feedStore.tournamentHomeHasOlder"
      :has-newer="feedStore.tournamentHomeHasNewer"
      :has-posts="visiblePosts.length > 0"
      :loading-older="feedStore.tournamentHomeLoadingOlder"
      :refreshing="feedStore.tournamentHomeRefreshing"
      @refresh="refreshNewer"
      @load-older="loadOlder"
    >
    <p v-if="!visiblePosts.length" class="text-sm text-gray-600 dark:text-gray-300">No posts yet.</p>
    <FeedThread
      v-for="post in visiblePosts"
      :key="post.id"
      :post="post"
      :title="post.author_name"
      subtitle="Public"
      :avatar-src="post.author_avatar_url || ''"
      :avatar-name="post.author_name"
      :can-interact="true"
      :can-manage-comments="canPost"
      :editing="editingId === post.id"
      @delete-reply="remove"
      testid="tournament-feed-post"
      @changed="reloadPosts"
    >
      <template #editor>
        <form v-if="editingId === post.id" class="w-full space-y-2" @submit.prevent="saveEdit(post)">
          <textarea v-model="editDraft" class="input-field" rows="3" maxlength="2000"></textarea>
          <div class="flex gap-2">
            <button type="button" class="btn btn-secondary text-sm" @click="editingId = null">Cancel</button>
            <button type="submit" class="btn btn-primary text-sm">Save</button>
          </div>
        </form>
      </template>
      <template v-if="post.author_id === authStore.user?.id || canPost" #menu>
        <button
          v-if="post.author_id === authStore.user?.id && editingId !== post.id"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          @click="startEdit(post)"
        >
          Edit
        </button>
        <button
          v-if="canPost || post.author_id === authStore.user?.id"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
          @click="remove(post)"
        >
          Delete
        </button>
      </template>
    </FeedThread>
    </HomeFeedControls>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, provide, reactive, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import FeedThread from './FeedThread.vue'
import HomeFeedControls from './HomeFeedControls.vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { feedBodyPlain } from '../utils/feedBody.js'

const props = defineProps({
  tournamentId: { type: String, required: true },
  canPost: { type: Boolean, default: false },
  eventKind: { type: String, default: 'tournament' }
})
const kindNoun = computed(() => (props.eventKind === 'training' ? 'training' : 'tournament'))
const feedTitle = computed(() => (props.eventKind === 'training' ? 'Training feed' : 'Tournament feed'))

const authStore = useAuthStore()
const feedStore = useFeedStore()
const { assignmentCrumbs, tournamentsCrumb } = usePageBreadcrumbs()
provide('feedTeamLinkContext', reactive({
  pageTeamId: null,
  get backLabel() { return assignmentCrumbs.value[1]?.label || 'Tournament' },
  ancestors: [tournamentsCrumb]
}))
const draft = ref('')
const saving = ref(false)
const editingId = ref(null)
const editDraft = ref('')
const visiblePosts = computed(() => {
  if (props.canPost) return feedStore.tournamentHomePosts
  return feedStore.tournamentHomePosts.filter(post => post.is_public === true)
})

const startEdit = (post) => {
  editingId.value = post.id
  editDraft.value = feedBodyPlain(post.body)
}

const saveEdit = async (post) => {
  const result = await feedStore.updatePost(post.id, { body: editDraft.value }, () => feedStore.syncTournamentHomeFeed(props.tournamentId))
  if (!result.error) editingId.value = null
}

const submit = async () => {
  saving.value = true
  const result = await feedStore.createTournamentPost(props.tournamentId, draft.value)
  saving.value = false
  if (!result.error) draft.value = ''
}

const remove = async (post) => {
  await feedStore.deletePost(post.id, () => feedStore.syncTournamentHomeFeed(props.tournamentId))
}

const reloadPosts = async () => {
  await feedStore.syncTournamentHomeFeed(props.tournamentId)
}

const refreshNewer = async () => {
  await feedStore.refreshNewerTournamentHomeFeed(props.tournamentId)
}

const loadOlder = async () => {
  await feedStore.loadOlderTournamentHomeFeed(props.tournamentId)
}

const feedRoot = ref(null)
const { settle } = useFeedTarget({
  root: feedRoot,
  matches: target => target.surface === 'home' && target.section === 'feed' && target.kind === 'tournament' && target.ownerId === props.tournamentId,
  reload: reloadPosts,
  hasPost: async (target) => {
    if (feedStore.tournamentHomePosts.some(post => post.id === target.postId)) return true
    return feedStore.ensureTournamentHomePost(props.tournamentId, target.postId)
  }
})

const reload = async () => {
  const token = feedStore.target?.token
  await feedStore.loadTournamentHomeFeed(props.tournamentId)
  await settle(token)
  const ids = feedStore.tournamentHomePosts.map(post => post.id)
  await feedStore.markRead('post', [...ids, ...feedStore.descendantIds(ids)])
}

onMounted(reload)
watch(() => props.tournamentId, async (tournamentId, previousId) => {
  if (previousId && tournamentId !== previousId) feedStore.clearTournamentHomeFeed()
  await reload()
})
onUnmounted(() => {
  feedStore.clearTournamentHomeFeed()
})
</script>
