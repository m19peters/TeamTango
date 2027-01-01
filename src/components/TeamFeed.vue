<template>
  <div ref="feedRoot" class="card space-y-3 md:space-y-4 max-md:!p-4" data-testid="team-feed">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Team feed</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Text posts for the audiences you choose.</p>
    </div>

    <form class="space-y-2 md:space-y-3" data-testid="team-feed-composer" @submit.prevent="submit">
      <textarea
        v-model="draft"
        class="input-field max-md:h-16"
        rows="3"
        maxlength="2000"
        placeholder="Write a post"
        data-testid="team-feed-body"
      ></textarea>
      <div class="flex flex-wrap gap-3 text-sm">
        <label v-if="role === 'player' || role === 'staff'" class="inline-flex items-center gap-2">
          <input v-model="audience.players" type="checkbox" data-testid="audience-players" />
          Players
        </label>
        <label v-if="role === 'player' || role === 'guardian' || role === 'staff'" class="inline-flex items-center gap-2">
          <input v-model="audience.guardians" type="checkbox" data-testid="audience-parents" />
          Parents
        </label>
        <label v-if="role === 'player' || role === 'guardian'" class="inline-flex items-center gap-2">
          <input v-model="audience.staff" type="checkbox" data-testid="audience-staff" />
          Staff
        </label>
        <label v-if="role === 'staff' && canPublish" class="inline-flex items-center gap-2">
          <input v-model="audience.public" type="checkbox" data-testid="audience-public" />
          Public
        </label>
      </div>
      <p v-if="role === 'guardian'" class="text-xs text-gray-500">Guardian posts never include players.</p>
      <p v-if="role === 'staff'" class="text-xs text-gray-500">Leave players and parents off to post to staff only.</p>
      <FormError :message="postError" testid="team-feed-error" />
      <button type="submit" class="btn btn-primary text-sm" :disabled="saving" data-testid="team-feed-submit">
        {{ saving ? 'Posting...' : 'Post' }}
      </button>
    </form>

    <HomeFeedControls
      :has-older="feedStore.teamFeedHasOlder"
      :has-newer="feedStore.teamFeedHasNewer"
      :has-posts="feedStore.teamPosts.length > 0"
      :loading-older="feedStore.teamFeedLoadingOlder"
      :refreshing="feedStore.teamFeedRefreshing"
      @refresh="refreshNewer"
      @load-older="loadOlder"
    >
    <p v-if="!feedStore.teamPosts.length" class="text-sm text-gray-600 dark:text-gray-300">No posts yet.</p>
    <FeedThread
      v-for="post in feedStore.teamPosts"
      :key="post.id"
      :post="post"
      :title="outcomePostTitle(post, post.author_name)"
      :subtitle="outcomePostSubtitle(post, audienceLabel(post))"
      :created-at="post.created_at"
      :show-avatar="Boolean(post.author_id)"
      :avatar-src="post.author_avatar_url || ''"
      :avatar-name="post.author_id ? post.author_name : ''"
      :can-interact="true"
      :editing="editingId === post.id"
      :can-manage-comments="isStaff"
      :testid="`team-feed-post-${post.id}`"
      @changed="reloadPosts"
      @delete-reply="remove"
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
      <template v-if="hasMenu(post)" #menu>
        <button
          v-if="post.author_id === authStore.user?.id && editingId !== post.id"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          data-testid="feed-edit-post"
          @click="startEdit(post)"
        >
          Edit
        </button>
        <button
          v-if="canPromote(post)"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          data-testid="promote-post"
          @click="feedStore.requestPromotion(post.id, teamId)"
        >
          Promote to public
        </button>
        <button
          v-if="isStaff && post.promotion_status === 'pending'"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          @click="feedStore.reviewPromotion(post.id, teamId, true)"
        >
          Approve public
        </button>
        <button
          v-if="isStaff && post.promotion_status === 'pending'"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          @click="feedStore.reviewPromotion(post.id, teamId, false)"
        >
          Decline
        </button>
        <button
          v-if="isStaff && post.is_public"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          data-testid="feed-unpublish-post"
          @click="feedStore.unpublishPost(post.id, teamId)"
        >
          Unpublish
        </button>
        <button
          v-if="canDelete(post)"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
          data-testid="feed-delete-post"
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
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import FeedThread from './FeedThread.vue'
import HomeFeedControls from './HomeFeedControls.vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { isOutcomePost, outcomePostSubtitle, outcomePostTitle } from '../utils/feedOutcome.js'
import { feedBodyPlain } from '../utils/feedBody.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import FormError from './FormError.vue'

const props = defineProps({
  teamId: { type: String, required: true },
  official: { type: Boolean, default: true }
})

const teamMembership = useTeamMembershipStore()
const authStore = useAuthStore()
const feedStore = useFeedStore()
const { assignmentCrumbs, teamsCrumb } = usePageBreadcrumbs()
provide('feedTeamLinkContext', reactive({
  get pageTeamId() { return props.teamId },
  get backLabel() { return assignmentCrumbs.value[1]?.label || 'Team' },
  ancestors: [teamsCrumb]
}))

const draft = ref('')
const postError = ref('')
const saving = ref(false)
const editingId = ref(null)
const editDraft = ref('')
const audience = reactive({ players: true, guardians: true, staff: true, public: false })

const role = computed(() => {
  const current = teamMembership.roleFor(props.teamId)
  if (current === 'director' || current === 'manager' || current === 'coach') return 'staff'
  if (current === 'guardian') return 'guardian'
  if (current === 'player') return 'player'
  return null
})
const isStaff = computed(() => role.value === 'staff')
const canPublish = computed(() => props.official)

const resetAudience = () => {
  audience.public = false
  if (role.value === 'guardian') {
    audience.players = false
    audience.guardians = true
    audience.staff = true
    return
  }
  audience.players = true
  audience.guardians = true
  audience.staff = true
}

const audienceLabel = (post) => {
  if (post.is_public) return 'Public'
  const parts = []
  if (post.audience_players) parts.push('Players')
  if (post.audience_guardians) parts.push('Parents')
  if (post.audience_staff) parts.push('Staff')
  if (post.promotion_status === 'pending') parts.push('Promotion pending')
  return parts.join(', ') || 'Staff'
}

const canPromote = (post) => {
  if (isOutcomePost(post) || !props.official || post.is_public || post.promotion_status === 'pending') return false
  return role.value === 'player' || role.value === 'guardian'
}

const canDelete = (post) => !isOutcomePost(post) && (isStaff.value || post.author_id === authStore.user?.id)

const hasMenu = (post) => {
  if (isOutcomePost(post)) return false
  return post.author_id === authStore.user?.id
    || canPromote(post)
    || (isStaff.value && (post.promotion_status === 'pending' || post.is_public || canDelete(post)))
}

const submit = async () => {
  postError.value = ''
  if (!String(draft.value || '').trim()) {
    postError.value = 'Write a post before submitting.'
    return
  }
  saving.value = true
  const result = await feedStore.createTeamPost(props.teamId, {
    body: draft.value,
    players: role.value === 'guardian' ? false : audience.players,
    guardians: audience.guardians,
    staff: role.value === 'staff' ? true : audience.staff,
    public: role.value === 'staff' ? audience.public : false
  })
  saving.value = false
  if (result.error) {
    postError.value = result.error.message || 'Could not post.'
    return
  }
  draft.value = ''
  resetAudience()
}

const startEdit = (post) => {
  editingId.value = post.id
  editDraft.value = feedBodyPlain(post.body)
}

const saveEdit = async (post) => {
  const result = await feedStore.updatePost(post.id, {
    body: editDraft.value,
    players: post.audience_players,
    guardians: post.audience_guardians,
    staff: post.audience_staff
  }, () => feedStore.syncTeamFeed(props.teamId))
  if (!result.error) editingId.value = null
}

const remove = async (post) => {
  await feedStore.deletePost(post.id, () => feedStore.syncTeamFeed(props.teamId))
}

const reloadPosts = async () => {
  await feedStore.syncTeamFeed(props.teamId)
}

const refreshNewer = async () => {
  await feedStore.refreshNewerTeamFeed(props.teamId)
}

const loadOlder = async () => {
  await feedStore.loadOlderTeamFeed(props.teamId)
}

const feedRoot = ref(null)
const { settle } = useFeedTarget({
  root: feedRoot,
  matches: target => target.surface === 'home' && target.section === 'feed' && target.kind === 'team' && target.ownerId === props.teamId,
  reload: reloadPosts,
  hasPost: async (target) => {
    if (feedStore.teamPosts.some(post => post.id === target.postId)) return true
    return feedStore.ensureTeamHomePost(props.teamId, target.postId)
  }
})

const reload = async () => {
  resetAudience()
  const token = feedStore.target?.token
  await feedStore.loadTeamFeed(props.teamId)
  await settle(token)
  const ids = feedStore.teamPosts.map(post => post.id)
  await feedStore.markRead('post', [...ids, ...feedStore.descendantIds(ids)])
}

onMounted(reload)
watch(() => props.teamId, async (teamId, previousId) => {
  if (previousId && teamId !== previousId) feedStore.clearTeamHomeFeed()
  await reload()
})
watch(role, resetAudience)
onUnmounted(() => {
  feedStore.clearTeamHomeFeed()
})
</script>
