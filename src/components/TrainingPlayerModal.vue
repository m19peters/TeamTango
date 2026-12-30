<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-2xl max-w-lg w-full max-h-[90vh] overflow-y-auto shadow-2xl p-6 space-y-4">
      <Breadcrumbs :parents="[{ label: backLabel, onClick: () => $emit('close') }]" :current="playerDisplayName(player)" testid="modal-breadcrumbs" />
      <div class="flex items-center gap-3">
        <UserAvatar :src="player?.avatar_url" :name="playerDisplayName(player)" size="lg" />
        <div>
          <h3 class="text-lg font-semibold text-gray-900 dark:text-gray-100">{{ playerDisplayName(player) }}</h3>
          <p class="text-sm text-gray-600 dark:text-gray-300">{{ linkedLabel }}</p>
        </div>
      </div>

      <div>
        <h4 class="text-sm font-medium mb-2">Registration history</h4>
        <p v-if="!history.length" class="text-sm text-gray-500">No signups yet.</p>
        <div v-for="row in history" :key="row.id" class="text-sm py-1">
          {{ row.event?.event_date }} {{ formatTrainingTime(row.event?.event_time) }} · {{ statusLabel(row.status) }}
        </div>
      </div>

      <form v-if="canPost" class="space-y-2" @submit.prevent="postPrivate">
        <label class="block text-sm font-medium">Private post</label>
        <textarea v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write a private post to this player or guardian" data-testid="training-player-post"></textarea>
        <button type="submit" class="btn btn-primary text-sm" :disabled="saving">{{ saving ? 'Posting...' : 'Post privately' }}</button>
      </form>

      <button v-if="canRemove" type="button" class="btn text-sm bg-red-100 text-red-700" data-testid="training-remove-player" @click="remove">
        Remove from roster
      </button>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import Breadcrumbs from './Breadcrumbs.vue'
import UserAvatar from './UserAvatar.vue'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { formatTrainingTime, playerDisplayName, statusLabel } from '../utils/trainingFormat.js'

const props = defineProps({
  trainingId: { type: String, required: true },
  player: { type: Object, required: true },
  backLabel: { type: String, default: 'Roster' }
})
const emit = defineEmits(['close', 'changed'])

const manage = useTrainingManageStore()
const membership = useTrainingMembershipStore()
const draft = ref('')
const saving = ref(false)
const links = ref([])

const history = computed(() => manage.registrations.filter(row => row.player_id === props.player.id))
const canPost = computed(() => membership.isStaff)
const canRemove = computed(() => membership.isStaff)
const linkedLabel = computed(() => links.value.map(row => `${row.display_name}, ${row.relationship}`).join(' · ') || 'No linked accounts yet')

const loadLinks = async () => {
  const { data } = await supabase
    .from('player_users')
    .select('user_id, relationship')
    .eq('player_id', props.player.id)
  const rows = []
  for (const row of data || []) {
    const [{ data: displayName }] = await Promise.all([
      supabase.rpc('user_display_name', { profile_id: row.user_id })
    ])
    rows.push({ ...row, display_name: displayName || 'Linked account' })
  }
  links.value = rows
}

const postPrivate = async () => {
  saving.value = true
  const { error } = await supabase.rpc('create_training_feed_post', {
    p_training_id: props.trainingId,
    p_body: draft.value,
    p_public: false,
    p_player_id: props.player.id
  })
  saving.value = false
  if (!error) {
    draft.value = ''
    emit('changed')
  }
}

const remove = async () => {
  const result = await manage.removeFromRoster(props.trainingId, props.player.id)
  if (!result.error) emit('changed')
}

onMounted(async () => {
  await manage.loadRegistrations(props.trainingId)
  await loadLinks()
})
</script>
