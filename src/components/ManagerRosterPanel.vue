<template>
  <div class="space-y-6">
    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-2">Add a player</h2>
      <p class="text-sm text-gray-600 dark:text-gray-300 mb-4">
        A player email is optional. Enter the parent or guardian email if that person will be the one who signs in. At least one of those emails is required.
      </p>
      <form class="grid grid-cols-1 md:grid-cols-2 gap-4" novalidate @submit.prevent="submitAddPlayer">
        <div class="md:col-span-2" v-if="availableExistingPlayers.length">
          <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Existing player</label>
          <select v-model="addForm.existingPlayerId" class="input-field">
            <option value="">Create a new player</option>
            <option v-for="player in availableExistingPlayers" :key="player.id" :value="player.id">
              {{ rosterStore.playerName(player) }}
            </option>
          </select>
        </div>
        <div v-if="!addForm.existingPlayerId">
          <FormLabel required>First name</FormLabel>
          <input v-model="addForm.firstName" type="text" maxlength="100" class="input-field" />
          <FormError :message="addErrors.firstName" />
        </div>
        <div v-if="!addForm.existingPlayerId">
          <FormLabel required>Last name</FormLabel>
          <input v-model="addForm.lastName" type="text" maxlength="100" class="input-field" />
          <FormError :message="addErrors.lastName" />
        </div>
        <div>
          <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Player number</label>
          <input v-model="addForm.jerseyNumber" type="text" maxlength="10" class="input-field" placeholder="Optional" />
        </div>
        <div v-if="!addForm.existingPlayerId">
          <FormLabel>Player email</FormLabel>
          <input v-model="addForm.email" type="email" maxlength="255" class="input-field" placeholder="Optional if a guardian email is entered" />
        </div>
        <div v-if="!addForm.existingPlayerId" class="md:col-span-2">
          <FormLabel>Parent or guardian email</FormLabel>
          <input v-model="addForm.guardianEmail" type="email" maxlength="255" class="input-field" placeholder="The person who will sign in" />
          <FormError :message="addErrors.email" />
        </div>
        <div class="md:col-span-2">
          <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Player picture</label>
          <div class="flex items-center gap-3">
            <UserAvatar :src="addPhotoPreview || existingAddPlayerAvatar" :name="addPlayerPreviewName" />
            <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="block text-sm max-w-full" @change="onAddPhoto" />
          </div>
        </div>
        <div class="md:col-span-2 space-y-2">
          <FormError :message="addSummary" testid="roster-add-error" />
          <button type="submit" class="btn btn-primary" :disabled="savingPlayer">
            {{ savingPlayer ? 'Saving...' : 'Add to roster' }}
          </button>
        </div>
      </form>
    </div>

    <div>
      <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100 mb-4">Players</h2>
      <div v-if="rosterStore.loading" class="text-sm text-gray-500">Loading roster...</div>
      <div v-else-if="rosterStore.teamRoster.length === 0" class="text-sm text-gray-600 dark:text-gray-300">
        No players on this roster yet.
      </div>
      <div v-else class="space-y-3">
        <article
          v-for="row in rosterStore.teamRoster"
          :id="`roster-player-${row.player_id}`"
          :key="row.id"
          class="border border-gray-200 dark:border-slate-600 rounded-lg overflow-hidden"
        >
          <button
            type="button"
            class="w-full flex items-center justify-between gap-3 px-4 py-3 text-left hover:bg-gray-50 dark:hover:bg-slate-700"
            @click="togglePlayer(row.player_id)"
          >
            <div class="flex items-center gap-3 min-w-0">
              <UserAvatar :src="row.player?.avatar_url" :name="rosterStore.playerName(row.player)" />
              <div class="min-w-0">
                <p class="font-medium text-gray-900 dark:text-gray-100 truncate">
                  {{ rosterStore.playerName(row.player) }}
                  <span v-if="row.jersey_number" class="text-sm text-gray-500">#{{ row.jersey_number }}</span>
                </p>
                <p class="text-sm text-gray-600 dark:text-gray-300 truncate">
                  {{ row.linkedUsers?.length ? `${row.linkedUsers.length} linked ${row.linkedUsers.length === 1 ? 'person' : 'people'}` : 'No linked accounts yet' }}
                </p>
              </div>
            </div>
            <svg
              class="w-5 h-5 text-gray-400 shrink-0 transition-transform"
              :class="{ 'rotate-180': expandedPlayerId === row.player_id }"
              fill="none"
              viewBox="0 0 24 24"
              stroke="currentColor"
            >
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" />
            </svg>
          </button>

          <div v-if="expandedPlayerId === row.player_id" class="border-t border-gray-200 dark:border-slate-600 px-4 py-4 space-y-4 bg-gray-50 dark:bg-slate-900/40">
            <form class="grid grid-cols-1 md:grid-cols-2 gap-3" @submit.prevent="savePlayer(row)">
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">First name</label>
                <input v-model="editForm.firstName" type="text" required maxlength="100" class="input-field" />
              </div>
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Last name</label>
                <input v-model="editForm.lastName" type="text" required maxlength="100" class="input-field" />
              </div>
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Player number</label>
                <input v-model="editForm.jerseyNumber" type="text" maxlength="10" class="input-field" />
              </div>
              <div>
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Player email</label>
                <input v-model="editForm.email" type="email" maxlength="255" class="input-field" />
              </div>
              <div class="md:col-span-2">
                <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Player picture</label>
                <div class="flex items-center gap-3">
                  <UserAvatar :src="editPhotoPreview || currentEditPlayer?.avatar_url" :name="rosterStore.playerName(currentEditPlayer)" />
                  <input type="file" accept="image/jpeg,image/png,image/gif,image/webp" class="block text-sm max-w-full" @change="onEditPhoto" />
                </div>
              </div>
              <div class="md:col-span-2 flex flex-wrap gap-2">
                <button type="submit" class="btn btn-primary text-sm" :disabled="savingEdit">
                  {{ savingEdit ? 'Saving...' : 'Save player' }}
                </button>
                <button type="button" class="btn text-sm bg-red-100 text-red-700" @click="playerToRemove = row">
                  Remove from roster
                </button>
              </div>
            </form>

            <div>
              <h3 class="text-sm font-semibold text-gray-900 dark:text-gray-100 mb-2">Link user</h3>
              <p class="text-sm text-gray-600 dark:text-gray-300 mb-3">
                Enter a player, parent, or guardian email. If that person already has an account, they are linked now. If not, they can sign in with that email and will see this team.
              </p>
              <form class="space-y-2" novalidate @submit.prevent="linkUser(row)">
                <FormLabel :html-for="`link-email-${row.player_id}`" required>Email</FormLabel>
                <div class="flex flex-col sm:flex-row gap-2">
                  <input
                    :id="`link-email-${row.player_id}`"
                    v-model="linkEmails[row.player_id]"
                    type="email"
                    class="input-field"
                    placeholder="parent@example.com"
                    :disabled="linkingPlayerId === row.player_id"
                  />
                  <button type="submit" class="btn btn-secondary shrink-0" :disabled="linkingPlayerId === row.player_id">
                    {{ linkingPlayerId === row.player_id ? 'Linking...' : 'Link user' }}
                  </button>
                </div>
                <FormError :message="linkErrors[row.player_id]" :testid="`roster-link-error-${row.player_id}`" />
              </form>
              <div v-if="inviteLinks[row.player_id]" class="mt-3 p-3 rounded-lg bg-white dark:bg-slate-800 border border-gray-200 dark:border-slate-600">
                <p class="text-sm font-medium text-gray-900 dark:text-gray-100 mb-1">Send this invite link</p>
                <p class="text-xs text-gray-600 dark:text-gray-300 mb-1">They open the link, choose a password, and join. They should ignore older confirmation emails.</p>
                <p class="text-xs break-all text-gray-700 dark:text-gray-200">{{ inviteLinks[row.player_id] }}</p>
                <button type="button" class="btn btn-secondary text-sm mt-2" @click="copyInvite(row.player_id)">Copy link</button>
              </div>
            </div>

            <div>
              <h3 class="text-sm font-semibold text-gray-900 dark:text-gray-100 mb-2">Linked users and invites</h3>
              <p v-if="!row.linkedUsers?.length && !row.pendingInvites?.length" class="text-sm text-gray-600 dark:text-gray-300">
                No linked users or invited emails yet.
              </p>
              <ul class="space-y-2">
                <li
                  v-for="user in row.linkedUsers"
                  :key="user.user_id"
                  class="flex items-center justify-between gap-3 text-sm bg-white dark:bg-slate-800 rounded-md px-3 py-2 border border-gray-200 dark:border-slate-600"
                >
                  <span class="flex items-center gap-2 min-w-0 text-gray-800 dark:text-gray-100">
                    <UserAvatar :src="user.avatar_url" :name="user.display_name" size="sm" />
                    <span class="truncate">{{ user.display_name }}, {{ user.relationship }}</span>
                  </span>
                  <div class="flex gap-2 shrink-0">
                    <button type="button" class="btn text-sm px-3 py-1 bg-red-100 text-red-700" @click="linkToRemove = { row, user }">
                      Delete
                    </button>
                  </div>
                </li>
                <li
                  v-for="invite in row.pendingInvites"
                  :key="invite.id"
                  class="flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-sm bg-white dark:bg-slate-800 rounded-md px-3 py-2 border border-gray-200 dark:border-slate-600"
                >
                  <span class="text-gray-800 dark:text-gray-100 break-all">{{ invite.email }}, invited</span>
                  <div class="flex gap-2">
                    <button type="button" class="btn btn-secondary text-sm px-3 py-1" @click="copySpecificInvite(invite.token)">
                      Copy link
                    </button>
                    <button type="button" class="btn text-sm px-3 py-1 bg-red-100 text-red-700" @click="inviteToRemove = { row, invite }">
                      Delete
                    </button>
                  </div>
                </li>
              </ul>
            </div>
          </div>
        </article>
      </div>
    </div>
    <ConfirmDialog
      v-if="playerToRemove"
      title="Remove from roster?"
      :message="`${rosterStore.playerName(playerToRemove.player)} will leave this roster.`"
      :parents="[{ label: 'Roster', onClick: () => { playerToRemove = null } }]"
      current="Remove from roster"
      confirm-label="Remove"
      danger
      :busy="removingPlayer"
      confirm-testid="confirm-remove-player"
      @cancel="playerToRemove = null"
      @confirm="confirmRemovePlayer"
    />
    <ConfirmDialog
      v-if="linkToRemove"
      title="Delete linked user?"
      :message="`${linkToRemove.user.display_name} will no longer be linked to ${rosterStore.playerName(linkToRemove.row.player)}.`"
      :parents="[{ label: 'Roster', onClick: () => { linkToRemove = null } }]"
      current="Delete linked user"
      confirm-label="Delete"
      danger
      :busy="removingLink"
      confirm-testid="confirm-unlink-player"
      @cancel="linkToRemove = null"
      @confirm="confirmUnlinkPlayer"
    />
    <ConfirmDialog
      v-if="inviteToRemove"
      title="Delete invite?"
      :message="`${inviteToRemove.invite.email} will no longer be invited.`"
      :parents="[{ label: 'Roster', onClick: () => { inviteToRemove = null } }]"
      current="Delete invite"
      confirm-label="Delete"
      danger
      :busy="removingInvite"
      confirm-testid="confirm-remove-invite"
      @cancel="inviteToRemove = null"
      @confirm="confirmRemoveInvite"
    />
  </div>
</template>

<script setup>
import { computed, nextTick, onMounted, reactive, ref, watch } from 'vue'
import { useRosterStore } from '../stores/roster.js'
import { useNotificationStore } from '../stores/notifications.js'
import UserAvatar from './UserAvatar.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'
import ConfirmDialog from './ConfirmDialog.vue'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'

const props = defineProps({
  teamId: {
    type: String,
    required: true
  }
})

const rosterStore = useRosterStore()
const notificationStore = useNotificationStore()

const playerToRemove = ref(null)
const linkToRemove = ref(null)
const inviteToRemove = ref(null)
const removingPlayer = ref(false)
const removingLink = ref(false)
const removingInvite = ref(false)
const savingPlayer = ref(false)
const savingEdit = ref(false)
const linkingPlayerId = ref('')
const expandedPlayerId = ref('')
const managedPlayers = ref([])
const linkEmails = reactive({})
const linkErrors = reactive({})
const inviteLinks = reactive({})

const addForm = reactive({
  existingPlayerId: '',
  firstName: '',
  lastName: '',
  jerseyNumber: '',
  email: '',
  guardianEmail: ''
})
const addPhotoFile = ref(null)
const addPhotoPreview = ref('')
const { errors: addErrors, summary: addSummary, clearErrors: clearAddErrors, setError: setAddError, finish: finishAdd } = useFormErrors()
const editPhotoFile = ref(null)
const editPhotoPreview = ref('')

const editForm = reactive({
  firstName: '',
  lastName: '',
  jerseyNumber: '',
  email: ''
})

const availableExistingPlayers = computed(() => {
  const onRoster = new Set(rosterStore.teamRoster.map(row => row.player_id))
  return managedPlayers.value.filter(player => !onRoster.has(player.id))
})

const existingAddPlayer = computed(() => {
  return managedPlayers.value.find(player => player.id === addForm.existingPlayerId) || null
})

const addPlayerPreviewName = computed(() => {
  if (existingAddPlayer.value) return rosterStore.playerName(existingAddPlayer.value)
  return `${addForm.firstName} ${addForm.lastName}`.trim()
})

const existingAddPlayerAvatar = computed(() => existingAddPlayer.value?.avatar_url || '')

const currentEditPlayer = computed(() => {
  return rosterStore.teamRoster.find(row => row.player_id === expandedPlayerId.value)?.player || null
})

const previewFile = (file) => (file ? URL.createObjectURL(file) : '')

const onAddPhoto = (event) => {
  addPhotoFile.value = event.target.files?.[0] || null
  addPhotoPreview.value = previewFile(addPhotoFile.value)
}

const onEditPhoto = (event) => {
  editPhotoFile.value = event.target.files?.[0] || null
  editPhotoPreview.value = previewFile(editPhotoFile.value)
}

const refreshRoster = async () => {
  if (!props.teamId) return
  await rosterStore.loadManagerTeamRoster(props.teamId)
  managedPlayers.value = await rosterStore.loadManagedPlayers()
}

const fillEditForm = (row) => {
  editForm.firstName = row.player?.first_name || ''
  editForm.lastName = row.player?.last_name || ''
  editForm.jerseyNumber = row.jersey_number || ''
  editForm.email = row.player?.email || ''
}

const togglePlayer = async (playerId) => {
  if (expandedPlayerId.value === playerId) {
    expandedPlayerId.value = ''
    return
  }
  const row = rosterStore.teamRoster.find(item => item.player_id === playerId)
  if (row) fillEditForm(row)
  editPhotoFile.value = null
  editPhotoPreview.value = ''
  expandedPlayerId.value = playerId
  await nextTick()
  document.getElementById(`roster-player-${playerId}`)?.scrollIntoView({ block: 'nearest', behavior: 'smooth' })
}

const submitAddPlayer = async () => {
  clearAddErrors()
  if (!addForm.existingPlayerId) {
    const firstError = requiredText(addForm.firstName, 'First name')
    if (firstError) setAddError('firstName', firstError)
    const lastError = requiredText(addForm.lastName, 'Last name')
    if (lastError) setAddError('lastName', lastError)
    if (!String(addForm.email || '').trim() && !String(addForm.guardianEmail || '').trim()) {
      setAddError('email', 'Enter a player email, a parent or guardian email, or both.')
    }
  }
  if (!finishAdd()) return
  savingPlayer.value = true
  const result = await rosterStore.addPlayerToTeam({
    teamId: props.teamId,
    firstName: addForm.firstName,
    lastName: addForm.lastName,
    email: addForm.email,
    guardianEmail: addForm.guardianEmail,
    jerseyNumber: addForm.jerseyNumber,
    existingPlayerId: addForm.existingPlayerId || null,
    photoFile: addPhotoFile.value
  })
  savingPlayer.value = false
  if (result.error) {
    addSummary.value = result.error.message || 'Could not add this player.'
    return
  }
  addForm.existingPlayerId = ''
  addForm.firstName = ''
  addForm.lastName = ''
  addForm.jerseyNumber = ''
  addForm.email = ''
  addForm.guardianEmail = ''
  addPhotoFile.value = null
  addPhotoPreview.value = ''
  const invited = (result.links || []).find(link => link?.status === 'invited' && link?.token)
  if (invited) inviteLinks[result.playerId] = rosterStore.inviteLink(invited.token)
  await refreshRoster()
}

const savePlayer = async (row) => {
  savingEdit.value = true
  const result = await rosterStore.updateRosterPlayer({
    teamId: props.teamId,
    playerId: row.player_id,
    firstName: editForm.firstName,
    lastName: editForm.lastName,
    email: editForm.email,
    jerseyNumber: editForm.jerseyNumber,
    photoFile: editPhotoFile.value
  })
  savingEdit.value = false
  if (!result.error) {
    editPhotoFile.value = null
    editPhotoPreview.value = ''
    await refreshRoster()
  }
}

const confirmRemovePlayer = async () => {
  const row = playerToRemove.value
  if (!row) return
  removingPlayer.value = true
  await rosterStore.removePlayerFromTeam(props.teamId, row.id)
  if (expandedPlayerId.value === row.player_id) expandedPlayerId.value = ''
  removingPlayer.value = false
  playerToRemove.value = null
  await refreshRoster()
}

const linkUser = async (row) => {
  linkErrors[row.player_id] = ''
  const email = String(linkEmails[row.player_id] || '').trim()
  if (!email) {
    linkErrors[row.player_id] = 'Email is required.'
    return
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    linkErrors[row.player_id] = 'Enter a valid email.'
    return
  }
  linkingPlayerId.value = row.player_id
  const result = await rosterStore.linkPlayerEmail({
    teamId: props.teamId,
    playerId: row.player_id,
    email
  })
  linkingPlayerId.value = ''
  if (result.error) {
    linkErrors[row.player_id] = result.error.message || 'Could not link that email.'
    return
  }
  linkEmails[row.player_id] = ''
  if (result.data?.status === 'invited' && result.data?.token) {
    inviteLinks[row.player_id] = rosterStore.inviteLink(result.data.token)
  } else {
    inviteLinks[row.player_id] = ''
  }
  await refreshRoster()
}

const confirmUnlinkPlayer = async () => {
  const pending = linkToRemove.value
  if (!pending) return
  removingLink.value = true
  await rosterStore.unlinkPlayerUser({
    teamId: props.teamId,
    playerId: pending.row.player_id,
    userId: pending.user.user_id
  })
  removingLink.value = false
  linkToRemove.value = null
  await refreshRoster()
}

const confirmRemoveInvite = async () => {
  const pending = inviteToRemove.value
  if (!pending) return
  removingInvite.value = true
  await rosterStore.removePlayerInvite({
    teamId: props.teamId,
    playerId: pending.row.player_id,
    inviteId: pending.invite.id
  })
  if (inviteLinks[pending.row.player_id]) inviteLinks[pending.row.player_id] = ''
  removingInvite.value = false
  inviteToRemove.value = null
  await refreshRoster()
}

const copyInvite = async (playerId) => {
  if (!inviteLinks[playerId]) return
  await navigator.clipboard.writeText(inviteLinks[playerId])
  notificationStore.success('Copied', 'Invite link copied.')
}

const copySpecificInvite = async (token) => {
  await navigator.clipboard.writeText(rosterStore.inviteLink(token))
  notificationStore.success('Copied', 'Invite link copied.')
}

onMounted(refreshRoster)
watch(() => props.teamId, () => {
  expandedPlayerId.value = ''
  refreshRoster()
})
</script>
