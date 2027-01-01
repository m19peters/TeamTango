<template>
  <div v-if="staffTeams.length && tournamentId" class="card space-y-3" data-testid="tournament-inquire">
    <h2 class="text-lg font-semibold text-gray-900 dark:text-gray-100">Inquire</h2>
    <p class="text-sm text-gray-600 dark:text-gray-300">Start a private staff thread with this tournament.</p>
    <select v-if="staffTeams.length > 1" v-model="teamId" class="input-field">
      <option v-for="team in staffTeams" :key="team.id" :value="team.id">{{ team.name }}</option>
    </select>
    <textarea v-model="draft" class="input-field" rows="3" maxlength="2000" placeholder="Write an inquiry"></textarea>
    <button type="button" class="btn btn-primary text-sm" :disabled="saving || !draft.trim()" @click="send">Inquire</button>
  </div>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { useTeamMembershipStore } from '../stores/teamMembership.js'
import { useTeamStore } from '../stores/teams.js'
import { useFeedStore } from '../stores/feeds.js'

const props = defineProps({
  tournamentId: { type: String, required: true }
})

const teamMembership = useTeamMembershipStore()
const teamStore = useTeamStore()
const feedStore = useFeedStore()
const draft = ref('')
const saving = ref(false)
const teamId = ref('')

const staffTeams = computed(() => teamStore.userTeams.filter(team => {
  const role = teamMembership.roleFor(team.id)
  return role === 'director' || role === 'manager' || role === 'coach'
}))

watch(staffTeams, (teams) => {
  if (!teamId.value && teams[0]) teamId.value = teams[0].id
}, { immediate: true })

const send = async () => {
  if (!teamId.value) return
  saving.value = true
  const result = await feedStore.createInquiry({
    targetKind: 'tournament',
    targetId: props.tournamentId,
    fromKind: 'team',
    fromId: teamId.value,
    body: draft.value
  })
  saving.value = false
  if (!result.error) draft.value = ''
}
</script>
