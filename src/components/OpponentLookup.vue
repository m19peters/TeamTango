<template>
  <div class="space-y-2">
    <div class="flex items-end gap-3">
      <div class="min-w-0 flex-1">
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="opponent-lookup">Opponent</label>
        <input
          id="opponent-lookup"
          :value="query"
          type="text"
          maxlength="100"
          class="input-field"
          placeholder="Look up an opponent"
          :disabled="disabled"
          autocomplete="off"
          data-testid="opponent-lookup"
          @input="onInput"
          @focus="openList"
        />
      </div>
      <div class="flex flex-col gap-1 pb-2 shrink-0">
        <label class="flex items-center gap-2 text-sm text-gray-700 dark:text-gray-300">
          <input
            v-model="allAges"
            type="checkbox"
            :disabled="disabled"
            data-testid="opponent-all-ages"
            @change="search"
          />
          All ages
        </label>
        <label class="flex items-center gap-2 text-sm text-gray-700 dark:text-gray-300">
          <input
            v-model="allGenders"
            type="checkbox"
            :disabled="disabled"
            data-testid="opponent-all-genders"
            @change="search"
          />
          All genders
        </label>
      </div>
    </div>
    <p v-if="selectedLabel" class="text-xs text-gray-600 dark:text-gray-300" data-testid="opponent-selected">
      {{ selectedLabel }}
    </p>
    <ul
      v-if="open && !disabled"
      class="rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg max-h-56 overflow-y-auto"
      data-testid="opponent-suggestions"
    >
      <li v-for="team in suggestions" :key="team.id">
        <button
          type="button"
          class="w-full text-left px-3 py-2 hover:bg-gray-50 dark:hover:bg-slate-700"
          @click="choose(team)"
        >
          <span class="block text-sm font-medium text-gray-900 dark:text-gray-100">{{ team.name }}</span>
          <span class="block text-xs text-gray-500 dark:text-gray-400">{{ suggestionDetail(team) }}</span>
        </button>
      </li>
      <li>
        <button
          type="button"
          class="w-full text-left px-3 py-2 font-medium text-primary-700 dark:text-primary-300 hover:bg-gray-50 dark:hover:bg-slate-700"
          data-testid="opponent-create-team"
          @click="chooseCreate"
        >
          Create team
        </button>
      </li>
    </ul>
    <div v-if="creating" class="space-y-3 rounded-lg border border-gray-200 dark:border-slate-600 p-3">
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="unofficial-opponent-name">Opponent name</label>
        <input
          id="unofficial-opponent-name"
          :value="createName"
          type="text"
          required
          maxlength="100"
          class="input-field"
          data-testid="unofficial-opponent-name"
          @input="$emit('update:createName', $event.target.value)"
        />
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2" for="unofficial-opponent-email">Opponent contact</label>
        <input
          id="unofficial-opponent-email"
          :value="createEmail"
          type="email"
          maxlength="255"
          class="input-field"
          placeholder="Optional email"
          data-testid="unofficial-opponent-email"
          @input="$emit('update:createEmail', $event.target.value)"
        />
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { seasonLabel } from '../data/seasonOptions.js'
import { genderLabel } from '../data/teamGender.js'

const props = defineProps({
  teamId: { type: String, default: '' },
  query: { type: String, default: '' },
  selectedTeam: { type: Object, default: null },
  creating: { type: Boolean, default: false },
  createName: { type: String, default: '' },
  createEmail: { type: String, default: '' },
  disabled: { type: Boolean, default: false }
})

const emit = defineEmits([
  'update:query',
  'update:createName',
  'update:createEmail',
  'select',
  'create'
])

const suggestions = ref([])
const open = ref(false)
const allAges = ref(false)
const allGenders = ref(false)
let timer = null
let requestId = 0

const selectedLabel = computed(() => {
  if (props.creating) return 'Creating an unofficial opponent'
  if (!props.selectedTeam) return ''
  return suggestionDetail(props.selectedTeam)
})

const suggestionDetail = (team) => {
  return [
    team.age_group,
    genderLabel(team.gender),
    team.skill_level,
    seasonLabel(team),
    team.listing_status === 'unofficial' ? 'Unofficial' : 'Official'
  ].filter(Boolean).join(' · ')
}

const search = async () => {
  if (!props.teamId || props.disabled) {
    suggestions.value = []
    return
  }
  const current = ++requestId
  const { data, error } = await supabase.rpc('lookup_opponents', {
    p_team_id: props.teamId,
    p_query: props.query || '',
    p_all_ages: allAges.value,
    p_all_genders: allGenders.value
  })
  if (current !== requestId) return
  if (error) {
    suggestions.value = []
    return
  }
  suggestions.value = data || []
}

const openList = async () => {
  if (props.disabled) return
  open.value = true
  await search()
}

const onInput = (event) => {
  const value = event.target.value
  emit('update:query', value)
  emit('select', null)
  open.value = true
  clearTimeout(timer)
  timer = setTimeout(() => search(), 250)
}

const choose = (team) => {
  emit('select', team)
  emit('update:query', team.name)
  open.value = false
}

const chooseCreate = () => {
  emit('create')
  emit('update:createName', props.query || props.createName || '')
  open.value = false
}

watch(() => props.teamId, () => {
  allAges.value = false
  allGenders.value = false
  suggestions.value = []
})
</script>
