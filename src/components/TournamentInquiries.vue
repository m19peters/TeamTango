<template>
  <div ref="feedRoot" class="card space-y-3" data-testid="tournament-inquiries">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Inquiries</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300">Reply in the staff thread, then register the team into an age group.</p>
    </div>
    <input
      v-if="entries.length > SEARCH_AFTER || query"
      v-model="query"
      type="search"
      class="input-field text-sm"
      placeholder="Search teams"
      aria-label="Search inquiries"
      data-testid="tournament-inquiry-search"
    />
    <p v-if="!entries.length" class="text-sm text-gray-600 dark:text-gray-300">No inquiries yet.</p>
    <p v-else-if="!shownEntries.length" class="text-sm text-gray-600 dark:text-gray-300">No teams match.</p>

    <div
      v-for="entry in shownEntries"
      :key="entry.teamId"
      class="rounded-xl border border-gray-200 dark:border-slate-700"
      :data-testid="`tournament-inquiry-${entry.teamId}`"
    >
      <button
        type="button"
        class="w-full flex items-start gap-3 p-3 text-left"
        :aria-expanded="isOpen(entry.teamId)"
        data-testid="tournament-inquiry-toggle"
        @click="toggle(entry)"
      >
        <span class="min-w-0 flex-1">
          <span class="flex flex-wrap items-center gap-x-2">
            <span v-if="isUnread(entry)" class="w-2 h-2 rounded-full bg-primary-600" aria-label="Unread" data-testid="tournament-inquiry-unread"></span>
            <span class="font-medium text-gray-900 dark:text-gray-100">{{ entry.teamName }}</span>
            <span class="text-xs text-gray-500">{{ teamDetails(entry) }}</span>
          </span>
          <span v-if="!isOpen(entry.teamId)" class="block text-sm text-gray-600 dark:text-gray-300 truncate">{{ entry.preview }}</span>
          <span class="block text-xs text-gray-500">{{ entry.replies }} {{ entry.replies === 1 ? 'reply' : 'replies' }} · {{ formatFeedTime(entry.latestAt) }}</span>
        </span>
        <span aria-hidden="true" class="text-gray-500 transition-transform" :class="isOpen(entry.teamId) ? 'rotate-180' : ''">▾</span>
      </button>

      <div v-if="isOpen(entry.teamId)" class="px-3 pb-3 space-y-3" data-testid="tournament-inquiry-thread">
        <FeedThread
          v-for="post in entry.posts"
          :key="post.id"
          :post="post"
          :title="post.author_name"
          :subtitle="isSent(post) ? `Sent to ${entry.teamName}` : `From ${entry.teamName}`"
          :badge="isSent(post) ? 'Sent message' : ''"
          :can-interact="true"
          :start-open="entry.posts.length === 1"
          :testid="`inquiry-post-${post.id}`"
          @changed="reloadPosts"
          @delete-reply="removeReply"
        />
        <div class="flex flex-col sm:flex-row sm:items-center gap-2 border-t border-gray-100 dark:border-slate-700 pt-3" data-testid="tournament-inquiry-register">
          <p v-if="registrationGenderMismatch(tournamentGender, entry.gender)" class="text-xs text-amber-700 dark:text-amber-300 sm:mr-auto">Gender does not match this tournament.</p>
          <select v-model="registerAge[entry.teamId]" class="input-field sm:w-40 sm:ml-auto" aria-label="Age group" data-testid="tournament-inquiry-age">
            <option value="">Age group</option>
            <option v-for="age in ageChoices(entry)" :key="age" :value="age">{{ age }}</option>
          </select>
          <button
            type="button"
            class="btn btn-primary text-sm"
            :disabled="!registerAge[entry.teamId] || registering === entry.teamId"
            data-testid="tournament-inquiry-register-button"
            @click="register(entry)"
          >Register</button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useFeedTarget } from '../composables/useFeedTarget.js'
import { useAuthStore } from '../stores/auth.js'
import { useFeedStore } from '../stores/feeds.js'
import { useTournamentManageStore } from '../stores/tournamentManage.js'
import { supabase } from '../config/supabase.js'
import { getSportAgeGroups } from '../data/sportOptions.js'
import { genderLabel, registrationGenderMismatch } from '../data/teamGender.js'
import { feedBodyPlain } from '../utils/feedBody.js'
import { formatFeedTime } from '../utils/feedTime.js'
import FeedThread from './FeedThread.vue'

const props = defineProps({
  tournamentId: { type: String, required: true },
  sportName: { type: String, default: '' },
  ageGroups: { type: Array, default: () => [] },
  tournamentGender: { type: String, default: '' }
})

const EXPAND_UP_TO = 3
const SEARCH_AFTER = 8

const authStore = useAuthStore()
const feedStore = useFeedStore()
const manage = useTournamentManageStore()
const feedRoot = ref(null)
const openIds = ref(new Set())
const details = ref({})
const unreadIds = ref(new Set())
const registerAge = reactive({})
const registering = ref(null)
const query = ref('')

const teamIdOf = (post) => (post.from_kind === 'team' ? post.from_id : (post.owner_kind === 'team' ? post.owner_id : null))
const isSent = (post) => post.from_kind === 'tournament' && post.from_id === props.tournamentId

const descendants = (rootId) => {
  const rows = []
  const walk = (id) => {
    for (const reply of feedStore.repliesFor(id)) {
      rows.push(reply)
      walk(reply.id)
    }
  }
  walk(rootId)
  return rows
}

const entries = computed(() => {
  // Teams with any registration history continue in the Feed.
  const known = new Set(manage.registrations.filter(row => row.tournament_id === props.tournamentId).map(row => row.team_id))
  const byTeam = new Map()
  for (const post of feedStore.inquiries) {
    const belongs = (post.owner_kind === 'tournament' && post.owner_id === props.tournamentId)
      || (post.from_kind === 'tournament' && post.from_id === props.tournamentId)
    const teamId = teamIdOf(post)
    if (!belongs || !teamId || known.has(teamId)) continue
    if (!byTeam.has(teamId)) {
      const info = details.value[teamId] || {}
      byTeam.set(teamId, {
        teamId,
        teamName: (post.from_kind === 'team' ? post.from_name : post.owner_name) || 'Team',
        ageGroup: info.age_group || '',
        gender: info.gender || '',
        skillLevel: info.skill_level || '',
        posts: [],
        items: []
      })
    }
    const entry = byTeam.get(teamId)
    entry.posts.push(post)
    entry.items.push(post, ...descendants(post.id))
  }
  return [...byTeam.values()].map(entry => {
    const latest = entry.items.reduce((a, b) => (new Date(b.created_at) > new Date(a.created_at) ? b : a))
    return {
      ...entry,
      latestAt: latest.created_at,
      preview: feedBodyPlain(latest.body),
      replies: entry.items.length - entry.posts.length
    }
  }).sort((a, b) => new Date(b.latestAt) - new Date(a.latestAt))
})

const shownEntries = computed(() => {
  const term = query.value.trim().toLowerCase()
  return term ? entries.value.filter(entry => entry.teamName.toLowerCase().includes(term)) : entries.value
})

const teamDetails = (entry) => [entry.ageGroup, genderLabel(entry.gender), entry.skillLevel].filter(Boolean).join(' ')
const ageChoices = (entry) => [...new Set([entry.ageGroup, ...props.ageGroups, ...getSportAgeGroups(props.sportName)].filter(Boolean))]
const isOpen = (teamId) => openIds.value.has(teamId)
const isUnread = (entry) => entry.items.some(item => unreadIds.value.has(item.id))

const markEntryRead = async (entry) => {
  const ids = entry.items.map(item => item.id)
  const next = new Set(unreadIds.value)
  for (const id of ids) next.delete(id)
  unreadIds.value = next
  await feedStore.markRead('inquiry', ids)
}

const open = (entry) => {
  const next = entries.value.length > EXPAND_UP_TO ? new Set() : new Set(openIds.value)
  next.add(entry.teamId)
  openIds.value = next
  markEntryRead(entry)
}

const toggle = (entry) => {
  if (!isOpen(entry.teamId)) {
    open(entry)
    return
  }
  const next = new Set(openIds.value)
  next.delete(entry.teamId)
  openIds.value = next
}

const loadDetails = async () => {
  const ids = entries.value.map(entry => entry.teamId)
  if (!ids.length) return
  const { data, error } = await supabase.from('teams').select('id, age_group, gender, skill_level').in('id', ids)
  if (error) {
    console.error('Error loading inquiry teams:', error)
    return
  }
  const next = {}
  for (const row of data || []) {
    next[row.id] = row
    if (!registerAge[row.id]) registerAge[row.id] = row.age_group || ''
  }
  details.value = next
}

const loadUnread = async () => {
  const items = entries.value.flatMap(entry => entry.items).filter(item => item.author_id !== authStore.user?.id)
  if (!items.length) {
    unreadIds.value = new Set()
    return
  }
  const { data, error } = await supabase
    .from('feed_reads')
    .select('item_id')
    .eq('user_id', authStore.user.id)
    .eq('item_kind', 'inquiry')
    .in('item_id', items.map(item => item.id))
  if (error) {
    console.error('Error loading inquiry reads:', error)
    return
  }
  const read = new Set((data || []).map(row => row.item_id))
  unreadIds.value = new Set(items.filter(item => !read.has(item.id)).map(item => item.id))
}

const register = async (entry) => {
  registering.value = entry.teamId
  await manage.registerTeam(props.tournamentId, entry.teamId, registerAge[entry.teamId])
  registering.value = null
}

const reloadPosts = () => feedStore.loadInquiries('tournament', props.tournamentId)
const removeReply = (reply) => feedStore.deletePost(reply.id, reloadPosts)

const { settle } = useFeedTarget({
  root: feedRoot,
  matches: target => target.surface === 'home' && target.section === 'inquiries' && target.kind === 'tournament' && target.ownerId === props.tournamentId,
  reload: async () => {
    await reloadPosts()
    await loadDetails()
  },
  hasPost: (target) => {
    const entry = entries.value.find(item => item.posts.some(post => post.id === target.postId))
    if (!entry) return false
    query.value = ''
    open(entry)
    return true
  }
})

const reload = async () => {
  const token = feedStore.target?.token
  openIds.value = new Set()
  query.value = ''
  await Promise.all([reloadPosts(), manage.loadRegistrations(props.tournamentId)])
  await Promise.all([loadDetails(), loadUnread()])
  if (entries.value.length <= EXPAND_UP_TO) {
    for (const entry of entries.value) open(entry)
  }
  await settle(token)
}

onMounted(reload)
watch(() => props.tournamentId, reload)
</script>
