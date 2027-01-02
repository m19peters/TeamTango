<template>
  <ModalShell :title="playerDisplayName(player)" :parents="[{ label: backLabel }]" :current="playerDisplayName(player)" wide @close="$emit('close')">
    <div class="space-y-4">
      <div class="flex items-center gap-3">
        <UserAvatar :src="player?.avatar_url" :name="playerDisplayName(player)" size="lg" />
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ linkedLabel }}</p>
      </div>

      <div>
        <h4 class="text-sm font-medium mb-2">Registration history</h4>
        <p v-if="!history.length" class="text-sm text-gray-500">No signups yet.</p>
        <div v-for="row in history" :key="row.id" class="text-sm py-1">
          {{ formatTrainingDate(row.event?.event_date) }} {{ formatTrainingTime(row.event?.event_time) }} · {{ statusLabel(row.status) }}
        </div>
      </div>

      <form v-if="canPost" class="space-y-2" novalidate @submit.prevent="postPrivate">
        <FormLabel html-for="training-player-post">Private post</FormLabel>
        <textarea id="training-player-post" v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write a private post to this player or guardian" data-testid="training-player-post"></textarea>
        <FormError :message="postError" testid="training-player-post-error" />
        <button type="submit" class="btn btn-primary text-sm" :disabled="saving">{{ saving ? 'Posting...' : 'Post privately' }}</button>
      </form>

      <button v-if="canRemove" type="button" class="btn text-sm bg-red-100 text-red-700" data-testid="training-remove-player" @click="askRemove = true">
        Remove from roster
      </button>
    </div>
    <ConfirmDialog
      v-if="askRemove"
      title="Remove from roster?"
      message="Upcoming registered and wait-listed spots stay until each event signup is cancelled."
      :parents="[{ label: playerDisplayName(player), onClick: () => { askRemove = false } }]"
      current="Remove from roster"
      confirm-label="Remove"
      danger
      confirm-testid="confirm-remove-training-player"
      @cancel="askRemove = false"
      @confirm="remove"
    />
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import ConfirmDialog from './ConfirmDialog.vue'
import UserAvatar from './UserAvatar.vue'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { formatTrainingDate, formatTrainingTime, playerDisplayName, statusLabel } from '../utils/trainingFormat.js'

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
const postError = ref('')
const links = ref([])
const askRemove = ref(false)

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
  postError.value = ''
  if (!draft.value.trim()) {
    postError.value = 'Write a post before submitting.'
    return
  }
  saving.value = true
  const { error } = await supabase.rpc('create_training_feed_post', {
    p_training_id: props.trainingId,
    p_body: draft.value,
    p_public: false,
    p_player_id: props.player.id
  })
  saving.value = false
  if (error) {
    postError.value = error.message || 'Could not post.'
    return
  }
  draft.value = ''
  emit('changed')
}

const remove = async () => {
  const result = await manage.removeFromRoster(props.trainingId, props.player.id)
  askRemove.value = false
  if (!result.error) emit('changed')
}

onMounted(async () => {
  await manage.loadRegistrations(props.trainingId)
  await loadLinks()
})
</script>
