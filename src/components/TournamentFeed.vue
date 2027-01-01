<template>
  <div ref="feedRoot" class="card space-y-4" data-testid="tournament-feed">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ feedTitle }}</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">{{ feedIntro }}</p>
    </div>
    <form v-if="canPost || myTeams.length" ref="composer" class="space-y-3" data-testid="tournament-feed-composer" @submit.prevent="submit">
      <div v-if="canPost && teamMessaging" class="inline-flex rounded-lg border border-gray-200 dark:border-slate-600 p-0.5 text-sm" role="radiogroup" aria-label="Post audience">
        <button
          v-for="option in audienceModes"
          :key="option.id"
          type="button"
          role="radio"
          :aria-checked="mode === option.id"
          class="px-3 py-1.5 rounded-md font-medium"
          :class="mode === option.id ? 'bg-primary-600 text-white' : 'text-gray-600 dark:text-gray-300'"
          :data-testid="`tournament-audience-${option.id}`"
          @click="mode = option.id"
        >
          {{ option.label }}
        </button>
      </div>
      <template v-if="canPost && teamMessaging && mode === 'private'">
        <TournamentAudiencePicker
          v-if="registeredTeams.length"
          v-model="selectedTeams"
          :registrations="registeredTeams"
          :divisions="manage.divisions"
          :sport-name="sportName"
        />
        <p v-else class="text-sm text-gray-600 dark:text-gray-300">Register a team to send private posts.</p>
        <p v-if="selectedTeams.length > 1" class="text-xs text-gray-500" data-testid="tournament-multi-team-note">Posts to several teams do not take replies. Each team can answer with its own private post.</p>
      </template>
      <div v-if="!canPost" class="space-y-2">
        <p class="text-xs text-gray-500">Private message between {{ myTeamName }} staff and tournament staff.</p>
        <select v-if="myTeams.length > 1" v-model="asTeamId" class="input-field text-sm" aria-label="Post as team" data-testid="tournament-post-as-team">
          <option v-for="row in myTeams" :key="row.team_id" :value="row.team_id">{{ row.teams?.name || 'Team' }} · {{ registrationTeamLabel(row) }}</option>
        </select>
      </div>
      <textarea ref="draftInput" v-model="draft" class="input-field" rows="3" maxlength="2000" :placeholder="placeholder" data-testid="tournament-feed-body"></textarea>
      <button type="submit" class="btn btn-primary text-sm" :disabled="saving" data-testid="tournament-feed-submit">{{ saving ? 'Posting...' : submitLabel }}</button>
      <FormError :message="postError" testid="tournament-feed-error" />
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
    <template v-if="canFilter" #filter>
      <select
        class="input-field text-sm min-w-0 flex-1 sm:max-w-xs sm:mr-auto"
        aria-label="Filter posts"
        :value="filterValue"
        data-testid="tournament-feed-filter"
        @change="changeFilter($event.target.value)"
      >
        <option value="all">All posts</option>
        <option value="public">Public</option>
        <option value="private">Private</option>
        <template v-if="canPost || myTeams.length > 1">
          <optgroup v-for="group in filterGroups" :key="group.key" :label="group.label">
            <option v-for="row in group.teams" :key="row.team_id" :value="`team:${row.team_id}`">
              {{ row.teams?.name || 'Team' }}{{ row.tournament_divisions ? ` · ${row.tournament_divisions.division_name}` : '' }}{{ row.status === 'withdrawn' ? ' (withdrawn)' : '' }}
            </option>
          </optgroup>
        </template>
      </select>
    </template>
    <p v-if="!visiblePosts.length" class="text-sm text-gray-600 dark:text-gray-300">No posts yet.</p>
    <FeedThread
      v-for="post in visiblePosts"
      :key="post.id"
      :post="post"
      :title="post.author_name"
      :subtitle="post.is_public ? 'Public' : 'Private'"
      :avatar-src="post.author_avatar_url || ''"
      :avatar-name="post.author_name"
      :can-interact="true"
      :can-manage-comments="canPost && post.post_kind !== 'inquiry'"
      :allow-comments="!post.multi_team"
      :editing="editingId === post.id"
      @delete-reply="remove"
      testid="tournament-feed-post"
      @changed="reloadPosts"
    >
      <template v-if="!post.is_public" #audience>
        <div class="text-xs text-gray-600 dark:text-gray-300 space-y-1" data-testid="tournament-post-audience">
          <p v-if="post.origin_team_id">
            From <TeamNameLink :team-id="post.origin_team_id" :name="teamName(post, post.origin_team_id)" /> to tournament staff
          </p>
          <p v-else-if="!canPost && audienceOf(post).length">
            <template v-for="(team, index) in audienceOf(post)" :key="team.id">
              <span v-if="index">, </span><TeamNameLink :team-id="team.id" :name="team.name" />
            </template>
            and tournament staff
          </p>
          <button
            v-else-if="canPost && audienceOf(post).length"
            type="button"
            class="underline"
            data-testid="tournament-post-audience-link"
            @click="teamsModalPostId = post.id"
          >{{ audienceOf(post).length }} {{ audienceOf(post).length === 1 ? 'team' : 'teams' }}</button>
        </div>
      </template>
      <template v-if="post.multi_team && canRespond(post)" #action>
        <button
          type="button"
          class="inline-flex items-center px-2 py-1 rounded-lg text-sm text-gray-600 dark:text-gray-300 hover:bg-black/5 dark:hover:bg-white/10"
          data-testid="tournament-post-respond"
          @click="respond(post)"
        >
          {{ canPost ? 'Message a team' : 'Respond privately' }}
        </button>
      </template>
      <template #editor>
        <form v-if="editingId === post.id" class="w-full space-y-2" @submit.prevent="saveEdit(post)">
          <textarea v-model="editDraft" class="input-field" rows="3" maxlength="2000"></textarea>
          <div class="flex gap-2">
            <button type="button" class="btn btn-secondary text-sm" @click="editingId = null">Cancel</button>
            <button type="submit" class="btn btn-primary text-sm">Save</button>
          </div>
        </form>
      </template>
      <template v-if="post.author_id === authStore.user?.id || canDelete(post)" #menu>
        <button
          v-if="post.author_id === authStore.user?.id && editingId !== post.id"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm hover:bg-gray-50 dark:hover:bg-slate-700"
          @click="startEdit(post)"
        >
          Edit
        </button>
        <button
          v-if="canDelete(post)"
          type="button"
          class="block w-full text-left px-3 py-2 text-sm text-red-700 hover:bg-red-50 dark:hover:bg-red-950/30"
          @click="remove(post)"
        >
          Delete
        </button>
      </template>
    </FeedThread>
    </HomeFeedControls>
    <TournamentTeamsModal
      v-if="teamsModalPost"
      :teams="modalTeams(teamsModalPost)"
      :can-message="canPost"
      @close="teamsModalPostId = null"
      @message="teamId => { teamsModalPostId = null; messageTeam(teamId) }"
    />
  </div>
</template>

<script setup>
import { computed, nextTick, onMounted, onUnmounted, provide, reactive, ref, watch } from 'vue'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import FeedThread from './FeedThread.vue'
import HomeFeedControls from './HomeFeedControls.vue'
import TeamNameLink from './TeamNameLink.vue'
import TournamentAudiencePicker from './TournamentAudiencePicker.vue'
import TournamentTeamsModal from './TournamentTeamsModal.vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { feedBodyPlain } from '../utils/feedBody.js'
import FormError from './FormError.vue'
import { groupRegistrations, registrationTeamLabel } from '../utils/tournamentAudience.js'

const props = defineProps({
  tournamentId: { type: String, required: true },
  canPost: { type: Boolean, default: false },
  eventKind: { type: String, default: 'tournament' },
  sportName: { type: String, default: '' }
})
const kindNoun = computed(() => (props.eventKind === 'training' ? 'training' : 'tournament'))
const feedTitle = computed(() => (props.eventKind === 'training' ? 'Training feed' : 'Tournament feed'))
const teamMessaging = computed(() => props.eventKind !== 'training')

const authStore = useAuthStore()
const feedStore = useFeedStore()
const teamMembership = useTeamMembershipStore()
const manage = useTournamentManageStore()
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
const mode = ref('private')
const selectedTeams = ref([])
const asTeamId = ref('')
const teamsModalPostId = ref(null)
const composer = ref(null)
const draftInput = ref(null)
const audienceModes = [{ id: 'private', label: 'Private teams' }, { id: 'public', label: 'Public' }]

const registrations = computed(() => (teamMessaging.value
  ? manage.registrations.filter(row => row.tournament_id === props.tournamentId)
  : []))
const registeredTeams = computed(() => registrations.value.filter(row => row.status === 'registered'))
const myTeams = computed(() => (props.canPost ? [] : registeredTeams.value.filter(row => {
  const role = teamMembership.roleFor(row.team_id)
  return role === 'director' || role === 'manager' || role === 'coach'
})))
const myTeamName = computed(() => myTeams.value.find(row => row.team_id === asTeamId.value)?.teams?.name || 'your team')
const canFilter = computed(() => teamMessaging.value && (props.canPost || myTeams.value.length > 0))
const feedIntro = computed(() => (canFilter.value
  ? 'Public posts and private posts between tournament staff and team staff.'
  : `Public posts from ${kindNoun.value} staff.`))

const visiblePosts = computed(() => {
  if (canFilter.value) return feedStore.tournamentHomePosts
  return feedStore.tournamentHomePosts.filter(post => post.is_public === true)
})

watch(myTeams, (teams) => {
  if (!teams.some(row => row.team_id === asTeamId.value)) asTeamId.value = teams[0]?.team_id || ''
}, { immediate: true })
watch(registeredTeams, (teams) => {
  const ids = new Set(teams.map(row => row.team_id))
  if (selectedTeams.value.some(id => !ids.has(id))) selectedTeams.value = selectedTeams.value.filter(id => ids.has(id))
})

const postingPublic = computed(() => props.canPost && (!teamMessaging.value || mode.value === 'public'))
const placeholder = computed(() => {
  if (postingPublic.value) return 'Write a public post'
  return props.canPost ? 'Write a private post' : 'Write to tournament staff'
})
const canSubmit = computed(() => {
  if (!draft.value.trim()) return false
  if (postingPublic.value) return true
  return props.canPost ? selectedTeams.value.length > 0 : Boolean(asTeamId.value)
})
const submitLabel = computed(() => {
  if (!teamMessaging.value) return 'Post'
  if (postingPublic.value) return 'Post publicly'
  if (!props.canPost) return 'Send to tournament staff'
  const count = selectedTeams.value.length
  if (!count) return 'Choose teams'
  return `Post to ${count} ${count === 1 ? 'team' : 'teams'}`
})

const filterGroups = computed(() => groupRegistrations(props.canPost ? registrations.value : myTeams.value, manage.divisions, props.sportName))
const filterValue = computed(() => {
  const { scope, teamId } = feedStore.tournamentHomeFilter
  return teamId ? `team:${teamId}` : scope
})

const changeFilter = async (value) => {
  const teamId = value.startsWith('team:') ? value.slice(5) : null
  if (teamId && props.canPost && registeredTeams.value.some(row => row.team_id === teamId)) {
    mode.value = 'private'
    selectedTeams.value = [teamId]
  }
  if (teamId && !props.canPost) asTeamId.value = teamId
  await feedStore.setTournamentHomeFilter(props.tournamentId, teamId ? { scope: 'private', teamId } : { scope: value })
  await markVisibleRead()
}

const audienceOf = (post) => post.audience_teams || []
const teamName = (post, teamId) => audienceOf(post).find(team => team.id === teamId)?.name || 'Team'
const canRespond = (post) => (props.canPost ? audienceOf(post).some(team => !team.withdrawn) : myTeams.value.length > 0)
const canDelete = (post) => post.author_id === authStore.user?.id || (props.canPost && post.post_kind !== 'inquiry')

const teamsModalPost = computed(() => feedStore.tournamentHomePosts.find(post => post.id === teamsModalPostId.value) || null)
const modalTeams = (post) => {
  const details = new Map(registrations.value.map(row => [row.team_id, registrationTeamLabel(row)]))
  return audienceOf(post).map(team => ({ ...team, detail: details.get(team.id) || '' }))
}

const focusComposer = async () => {
  await nextTick()
  composer.value?.scrollIntoView({ block: 'center' })
  draftInput.value?.focus({ preventScroll: true })
}

const messageTeam = async (teamId) => {
  if (props.canPost) {
    mode.value = 'private'
    selectedTeams.value = [teamId]
  } else {
    asTeamId.value = teamId
  }
  await focusComposer()
}

const respond = async (post) => {
  const teams = audienceOf(post).filter(team => !team.withdrawn)
  const filtered = feedStore.tournamentHomeFilter.teamId
  if (filtered && teams.some(team => team.id === filtered)) {
    await messageTeam(filtered)
    return
  }
  if (props.canPost && teams.length > 1) {
    teamsModalPostId.value = post.id
    return
  }
  if (teams[0]) await messageTeam(teams[0].id)
}

const startEdit = (post) => {
  editingId.value = post.id
  editDraft.value = feedBodyPlain(post.body)
}

const saveEdit = async (post) => {
  const result = await feedStore.updatePost(post.id, { body: editDraft.value }, () => feedStore.syncTournamentHomeFeed(props.tournamentId))
  if (!result.error) editingId.value = null
}

const postError = ref('')

const submit = async () => {
  postError.value = ''
  if (!draft.value.trim()) {
    postError.value = 'Write a post before submitting.'
    return
  }
  if (!canSubmit.value) {
    postError.value = props.canPost ? 'Choose at least one team for a private post.' : 'Choose a team to post as.'
    return
  }
  saving.value = true
  const body = draft.value
  let result
  if (postingPublic.value) result = await feedStore.createTournamentPost(props.tournamentId, body)
  else if (props.canPost) result = await feedStore.createTournamentPrivatePost(props.tournamentId, body, { teamIds: selectedTeams.value })
  else result = await feedStore.createTournamentPrivatePost(props.tournamentId, body, { asTeamId: asTeamId.value })
  saving.value = false
  if (result.error) return
  if (draft.value === body) draft.value = ''
  const filtered = feedStore.tournamentHomeFilter.teamId
  mode.value = 'private'
  selectedTeams.value = filtered && registeredTeams.value.some(row => row.team_id === filtered) ? [filtered] : []
  if (result.data?.id && !feedStore.tournamentHomePosts.some(post => post.id === result.data.id)) {
    await feedStore.setTournamentHomeFilter(props.tournamentId, { scope: 'all' })
  }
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

const markVisibleRead = async () => {
  const posts = feedStore.tournamentHomePosts
  const ids = (kind) => posts.filter(post => (post.post_kind === 'inquiry') === (kind === 'inquiry')).map(post => post.id)
  const feedIds = ids('post')
  const inquiryIds = ids('inquiry')
  await Promise.all([
    feedStore.markRead('post', [...feedIds, ...feedStore.descendantIds(feedIds)]),
    feedStore.markRead('inquiry', [...inquiryIds, ...feedStore.descendantIds(inquiryIds)])
  ])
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
  await Promise.all([
    feedStore.loadTournamentHomeFeed(props.tournamentId),
    teamMessaging.value ? manage.loadRegistrations(props.tournamentId) : Promise.resolve(),
    teamMessaging.value ? manage.loadDivisions(props.tournamentId) : Promise.resolve()
  ])
  await settle(token)
  await markVisibleRead()
}

onMounted(reload)
watch(() => props.tournamentId, async (tournamentId, previousId) => {
  if (previousId && tournamentId !== previousId) feedStore.clearTournamentHomeFeed()
  selectedTeams.value = []
  mode.value = 'private'
  await reload()
})
onUnmounted(() => {
  feedStore.clearTournamentHomeFeed()
})
</script>
