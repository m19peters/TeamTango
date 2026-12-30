<template>
  <div ref="root" class="space-y-2" data-testid="tournament-audience-picker">
    <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
      <button
        type="button"
        class="input-field flex items-center justify-between gap-2 text-left text-sm"
        :aria-expanded="open === 'groups'"
        data-testid="audience-groups-toggle"
        @click="toggle('groups')"
      >
        <span class="truncate">Age and division</span>
        <span aria-hidden="true" class="text-gray-500">▾</span>
      </button>
      <button
        type="button"
        class="input-field flex items-center justify-between gap-2 text-left text-sm"
        :aria-expanded="open === 'teams'"
        data-testid="audience-teams-toggle"
        @click="toggle('teams')"
      >
        <span class="truncate">Teams</span>
        <span aria-hidden="true" class="text-gray-500">▾</span>
      </button>
    </div>

    <button
      v-if="modelValue.length"
      type="button"
      class="text-sm text-primary-700 dark:text-primary-300 underline"
      data-testid="audience-selected-link"
      @click="modalOpen = true"
    >{{ modelValue.length }} {{ modelValue.length === 1 ? 'team' : 'teams' }}</button>

    <TournamentTeamsModal v-if="modalOpen" :teams="selectedTeams" @close="modalOpen = false" />

    <div
      v-if="open === 'groups'"
      class="rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 p-2 max-h-72 overflow-y-auto text-sm"
      role="group"
      aria-label="Age and division"
      data-testid="audience-groups"
    >
      <label class="flex items-center gap-2 px-2 py-1.5 rounded hover:bg-gray-50 dark:hover:bg-slate-700 font-medium">
        <input
          type="checkbox"
          :checked="state(registrations) === 'all'"
          :indeterminate="state(registrations) === 'some'"
          data-testid="audience-group-all"
          @change="setGroup(registrations, $event.target.checked)"
        />
        All teams <span class="ml-auto text-xs text-gray-500">{{ registrations.length }}</span>
      </label>
      <div v-for="group in groups" :key="group.key" class="border-t border-gray-100 dark:border-slate-700">
        <label class="flex items-center gap-2 px-2 py-1.5 rounded hover:bg-gray-50 dark:hover:bg-slate-700">
          <input
            type="checkbox"
            :checked="state(group.teams) === 'all'"
            :indeterminate="state(group.teams) === 'some'"
            :data-testid="`audience-group-${group.label}`"
            @change="setGroup(group.teams, $event.target.checked)"
          />
          {{ group.label }} <span class="ml-auto text-xs text-gray-500">{{ group.teams.length }}</span>
        </label>
        <label
          v-for="child in group.children"
          :key="child.key"
          class="flex items-center gap-2 pl-8 pr-2 py-1.5 rounded hover:bg-gray-50 dark:hover:bg-slate-700"
        >
          <input
            type="checkbox"
            :checked="state(child.teams) === 'all'"
            :indeterminate="state(child.teams) === 'some'"
            :data-testid="`audience-group-${group.label}-${child.label}`"
            @change="setGroup(child.teams, $event.target.checked)"
          />
          {{ child.label }} <span class="ml-auto text-xs text-gray-500">{{ child.teams.length }}</span>
        </label>
      </div>
    </div>

    <div
      v-if="open === 'teams'"
      class="rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 p-2 space-y-2 text-sm"
      role="group"
      aria-label="Teams"
      data-testid="audience-teams"
    >
      <div class="flex gap-2">
        <input v-model="query" type="search" class="input-field text-sm" placeholder="Search teams" aria-label="Search teams" data-testid="audience-team-search" @keydown.enter.prevent />
        <button v-if="modelValue.length" type="button" class="btn btn-secondary text-sm shrink-0" data-testid="audience-clear" @click="emit('update:modelValue', [])">Clear</button>
      </div>
      <div class="max-h-64 overflow-y-auto">
        <div v-for="group in filteredGroups" :key="group.key">
          <p class="px-2 pt-1 text-xs font-medium uppercase tracking-wide text-gray-500">{{ group.label }}</p>
          <label
            v-for="row in group.teams"
            :key="row.team_id"
            class="flex items-center gap-2 px-2 py-1.5 rounded hover:bg-gray-50 dark:hover:bg-slate-700"
          >
            <input
              type="checkbox"
              :checked="selected.has(row.team_id)"
              :data-testid="`audience-team-${row.team_id}`"
              @change="setGroup([row], $event.target.checked)"
            />
            <span class="min-w-0 truncate">{{ row.teams?.name || 'Team' }}</span>
            <span class="ml-auto shrink-0 text-xs text-gray-500">{{ registrationTeamLabel(row) }}</span>
          </label>
        </div>
        <p v-if="!filteredGroups.length" class="px-2 py-1 text-gray-500">No teams match.</p>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { groupRegistrations, registrationTeamLabel } from '../utils/tournamentAudience.js'
import TournamentTeamsModal from './TournamentTeamsModal.vue'

const props = defineProps({
  modelValue: { type: Array, default: () => [] },
  registrations: { type: Array, default: () => [] },
  divisions: { type: Array, default: () => [] },
  sportName: { type: String, default: '' }
})
const emit = defineEmits(['update:modelValue'])

const root = ref(null)
const open = ref('')
const query = ref('')
const modalOpen = ref(false)
const selectedTeams = computed(() => props.registrations
  .filter(row => selected.value.has(row.team_id))
  .map(row => ({ id: row.team_id, name: row.teams?.name || 'Team', detail: registrationTeamLabel(row) }))
  .sort((a, b) => a.name.localeCompare(b.name)))
watch(() => props.modelValue.length, (count) => {
  if (!count) modalOpen.value = false
})

const selected = computed(() => new Set(props.modelValue))
const groups = computed(() => groupRegistrations(props.registrations, props.divisions, props.sportName))
const filteredGroups = computed(() => {
  const term = query.value.trim().toLowerCase()
  if (!term) return groups.value
  return groups.value
    .map(group => ({
      ...group,
      teams: group.teams.filter(row => `${row.teams?.name || ''} ${registrationTeamLabel(row)}`.toLowerCase().includes(term))
    }))
    .filter(group => group.teams.length)
})

const state = (rows) => {
  const count = rows.filter(row => selected.value.has(row.team_id)).length
  if (!count) return 'none'
  return count === rows.length ? 'all' : 'some'
}

const setGroup = (rows, checked) => {
  const next = new Set(props.modelValue)
  for (const row of rows) {
    if (checked) next.add(row.team_id)
    else next.delete(row.team_id)
  }
  emit('update:modelValue', [...next])
}

const toggle = (panel) => {
  open.value = open.value === panel ? '' : panel
}

const closeOutside = (event) => {
  if (open.value && root.value && !event.composedPath().includes(root.value)) open.value = ''
}
const closeOnEscape = (event) => {
  if (event.key === 'Escape') open.value = ''
}
onMounted(() => {
  document.addEventListener('click', closeOutside)
  document.addEventListener('keydown', closeOnEscape)
})
onUnmounted(() => {
  document.removeEventListener('click', closeOutside)
  document.removeEventListener('keydown', closeOnEscape)
})
</script>
