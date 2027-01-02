<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-3xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Roster" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Roster</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Players on this training. A player does not need to be on a team.</p>
        <form v-if="membership.isStaff" class="space-y-3" novalidate data-testid="training-roster-add" @submit.prevent="addPlayer">
          <h2 class="text-lg font-semibold">Add a player</h2>
          <div>
            <FormLabel html-for="training-roster-first" required>First name</FormLabel>
            <input id="training-roster-first" v-model="addForm.firstName" class="input-field" data-testid="training-roster-first" />
            <FormError :message="addErrors.firstName" />
          </div>
          <div>
            <FormLabel html-for="training-roster-last" required>Last name</FormLabel>
            <input id="training-roster-last" v-model="addForm.lastName" class="input-field" data-testid="training-roster-last" />
            <FormError :message="addErrors.lastName" />
          </div>
          <FormError :message="addSummary" testid="training-roster-add-error" />
          <button type="submit" class="btn btn-primary" :disabled="savingPlayer" data-testid="training-roster-add-submit">
            {{ savingPlayer ? 'Saving...' : 'Add to roster' }}
          </button>
        </form>
        <input v-model="search" class="input-field" placeholder="Filter by player name" data-testid="training-roster-search" />
      </div>
      <button
        v-for="row in visibleRoster"
        :key="row.id"
        type="button"
        class="card w-full text-left flex items-center gap-3"
        :data-testid="`training-roster-${row.player_id}`"
        @click="selected = row.player"
      >
        <UserAvatar :src="row.player?.avatar_url" :name="playerDisplayName(row.player)" />
        <span class="font-medium">{{ playerDisplayName(row.player) }}</span>
      </button>
      <p v-if="!visibleRoster.length" class="card text-sm text-gray-600 dark:text-gray-300">No players match this filter.</p>
    </div>
    <TrainingPlayerModal
      v-if="selected && training"
      :training-id="training.id"
      :player="selected"
      @close="selected = null"
      @changed="onChanged"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTrainingManageStore } from '../stores/trainingManage.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import UserAvatar from '../components/UserAvatar.vue'
import TrainingPlayerModal from '../components/TrainingPlayerModal.vue'
import FormLabel from '../components/FormLabel.vue'
import FormError from '../components/FormError.vue'
import { playerDisplayName } from '../utils/trainingFormat.js'

const viewingAsTeamStore = useViewingAsTeamStore()
const manage = useTrainingManageStore()
const membership = useTrainingMembershipStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const search = ref('')
const selected = ref(null)
const savingPlayer = ref(false)
const addForm = reactive({ firstName: '', lastName: '' })
const { errors: addErrors, summary: addSummary, clearErrors, setError, finish } = useFormErrors()
const training = computed(() => viewingAsTeamStore.selectedTraining)
const visibleRoster = computed(() => {
  const query = search.value.trim().toLowerCase()
  return manage.roster.filter(row => !query || playerDisplayName(row.player).toLowerCase().includes(query))
})

const reload = async () => {
  if (training.value?.id) await manage.loadRoster(training.value.id)
}

const addPlayer = async () => {
  clearErrors()
  const firstError = requiredText(addForm.firstName, 'First name')
  if (firstError) setError('firstName', firstError)
  const lastError = requiredText(addForm.lastName, 'Last name')
  if (lastError) setError('lastName', lastError)
  if (!finish()) return
  savingPlayer.value = true
  const result = await manage.addRosterPlayer(training.value.id, {
    firstName: addForm.firstName,
    lastName: addForm.lastName
  })
  savingPlayer.value = false
  if (result.error) {
    setError('save', result.error.message || 'Could not add the player.')
    finish()
    return
  }
  addForm.firstName = ''
  addForm.lastName = ''
  await reload()
}

const onChanged = async () => {
  selected.value = null
  await reload()
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTrainingId, reload)
</script>
