<template>
  <div class="space-y-3" data-testid="tournament-team-threads">
    <div class="card">
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Team threads</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Private staff posts with each registered team. Players and guardians see public posts only.</p>
    </div>
    <p v-if="!visibleTeams.length" class="card text-sm text-gray-600 dark:text-gray-300">No registered teams yet.</p>
    <button
      v-for="row in visibleTeams"
      :key="row.team_id"
      type="button"
      class="card w-full text-left"
      :data-testid="`team-thread-${row.team_id}`"
      @click="openThread(row)"
    >
      <p class="font-medium text-gray-900 dark:text-gray-100">{{ row.teams?.name || 'Team' }}</p>
      <p class="text-sm text-gray-600 dark:text-gray-300">{{ preview(row) }}</p>
    </button>

    <div v-if="openTeam" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" data-testid="team-thread-modal">
      <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[90vh] overflow-y-auto p-6 space-y-3">
        <Breadcrumbs
          :parents="[{ label: 'Home', onClick: closeThread }]"
          :current="openTeam.teams?.name || 'Team thread'"
          testid="modal-breadcrumbs"
        />
        <p v-if="opening" class="text-sm text-gray-600 dark:text-gray-300">Opening thread...</p>
        <FeedThread
          v-else-if="openPost"
          :post="openPost"
          :title="openTeam.teams?.name || 'Team'"
          subtitle="Private staff thread"
          :can-interact="true"
          :can-manage-comments="true"
          testid="team-thread-post"
          @changed="reloadThread"
          @delete-reply="removeReply"
        />
        <p v-else class="text-sm text-gray-600 dark:text-gray-300">This thread is not available.</p>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTournamentMembershipStore } from '../stores/tournamentMembership.js'
import { useFeedStore } from '../stores/feeds.js'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import Breadcrumbs from './Breadcrumbs.vue'
import FeedThread from './FeedThread.vue'

const props = defineProps({
  tournamentId: { type: String, required: true }
})

const teamMembership = useTeamMembershipStore()
const tournamentMembership = useTournamentMembershipStore()
const feedStore = useFeedStore()
const manage = useTournamentManageStore()
const openTeam = ref(null)
const openPost = ref(null)
const opening = ref(false)

const STAFF = new Set(['manager', 'coach'])

const visibleTeams = computed(() => manage.registrations.filter(row => {
  if (row.status !== 'registered') return false
  if (tournamentMembership.isTournamentStaff) return true
  return STAFF.has(teamMembership.roleFor(row.team_id))
}))

const threadPost = (teamId) => feedStore.inquiries.find(post => (
  (post.from_kind === 'team' && post.from_id === teamId)
  || (post.owner_kind === 'team' && post.owner_id === teamId)
))

const preview = (row) => {
  const post = threadPost(row.team_id)
  if (!post) return 'Open the private staff thread.'
  const replies = post.reply_count || 0
  return replies ? `${replies} ${replies === 1 ? 'reply' : 'replies'}` : (post.body || 'Open the private staff thread.')
}

const reload = async () => {
  if (!props.tournamentId) return
  await Promise.all([
    manage.loadRegistrations(props.tournamentId),
    feedStore.loadInquiries('tournament', props.tournamentId)
  ])
}

const openThread = async (row) => {
  openTeam.value = row
  opening.value = true
  openPost.value = threadPost(row.team_id)
  if (!openPost.value) {
    const ensured = await manage.ensureTeamThread(props.tournamentId, row.team_id)
    if (!ensured.error) {
      await feedStore.loadInquiries('tournament', props.tournamentId)
      openPost.value = threadPost(row.team_id) || feedStore.inquiries.find(post => post.id === ensured.data) || null
    }
  }
  if (openPost.value) {
    await feedStore.loadDescendants([openPost.value.id])
    await feedStore.markRead('inquiry', [openPost.value.id, ...feedStore.descendantIds([openPost.value.id])])
  }
  opening.value = false
}

const closeThread = () => {
  openTeam.value = null
  openPost.value = null
}

const reloadThread = async () => {
  await feedStore.loadInquiries('tournament', props.tournamentId)
  if (openTeam.value) openPost.value = threadPost(openTeam.value.team_id)
}

const removeReply = async (reply) => {
  await feedStore.deletePost(reply.id, reloadThread)
}

const openTargetThread = async () => {
  const target = feedStore.target
  if (target?.surface !== 'home' || target.kind !== 'tournament' || target.ownerId !== props.tournamentId) return
  if (target.section !== 'inquiries' && target.section !== 'threads') return
  const post = feedStore.inquiries.find(item => item.id === target.postId)
    || feedStore.inquiries.find(item => feedStore.descendantIds([item.id]).includes(target.postId) || feedStore.descendantIds([item.id]).includes(target.replyId))
  const teamId = post?.from_kind === 'team' ? post.from_id : (post?.owner_kind === 'team' ? post.owner_id : null)
  const row = visibleTeams.value.find(item => item.team_id === teamId)
  if (row) await openThread(row)
}

onMounted(async () => {
  await reload()
  await openTargetThread()
})
watch(() => props.tournamentId, reload)
watch(() => feedStore.target?.token, openTargetThread)
</script>
