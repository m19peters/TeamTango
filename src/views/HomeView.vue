<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900">
    <header v-if="!authStore.isAuthenticated" class="bg-white dark:bg-slate-800 border-b border-gray-200 dark:border-slate-700">
      <div class="max-w-5xl mx-auto px-4 py-4 flex items-center justify-between gap-4">
        <div class="flex items-center gap-3">
          <img src="@/assets/team_tango_logo.png" alt="TeamTango" class="w-12 h-12 object-contain" />
          <div>
            <p class="font-semibold text-gray-900 dark:text-gray-100">TeamTango</p>
            <p class="text-sm text-gray-500">Rankings and team search</p>
          </div>
        </div>
        <router-link to="/login" class="btn btn-primary">Login</router-link>
      </div>
    </header>

    <main class="max-w-5xl mx-auto px-4 py-8 space-y-6">
      <div>
        <h1 class="text-3xl font-bold text-gray-900 dark:text-gray-100">Rankings</h1>
        <p class="text-gray-600 dark:text-gray-300 mt-2">Official rankings are still being built. Browse teams by level and search while that lands.</p>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-3 gap-3">
        <select v-model="sportFilter" class="input-field">
          <option value="">All sports</option>
          <option v-for="sport in sports" :key="sport" :value="sport">{{ sport }}</option>
        </select>
        <select v-model="levelFilter" class="input-field">
          <option value="">All levels</option>
          <option v-for="level in levels" :key="level" :value="level">{{ level }}</option>
        </select>
        <input v-model="search" class="input-field" placeholder="Search team, city, or age" />
      </div>

      <p v-if="loading" class="text-gray-600 dark:text-gray-300">Loading teams...</p>
      <p v-else-if="errorMessage" class="text-red-600">{{ errorMessage }}</p>
      <div v-else class="space-y-3">
        <article v-for="team in filteredTeams" :key="team.id" class="bg-white dark:bg-slate-800 rounded-2xl border border-gray-200 dark:border-slate-700 p-4 flex items-center gap-4">
          <div class="w-12 h-12 rounded-full overflow-hidden bg-primary-600 text-white flex items-center justify-center font-bold">
            <img v-if="team.logo_url" :src="team.logo_url" :alt="`${team.name} logo`" class="w-full h-full object-cover" />
            <span v-else>{{ team.name.charAt(0) }}</span>
          </div>
          <div class="flex-1 min-w-0">
            <h2 class="font-semibold text-gray-900 dark:text-gray-100">{{ team.name }}</h2>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ team.sport?.name }} · {{ team.age_group }} · {{ team.skill_level }} · {{ team.city }}, {{ team.state }}</p>
          </div>
          <div class="flex flex-col items-end gap-1">
            <FollowCount kind="team" :target-id="team.id" />
            <FollowButton kind="team" :target-id="team.id" />
          </div>
        </article>
        <p v-if="!filteredTeams.length" class="text-gray-600 dark:text-gray-300">No teams match that search.</p>
      </div>
    </main>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'
import { useAssignmentStore } from '../stores/assignments.js'
import { useFollowStore } from '../stores/follows.js'
import FollowButton from '../components/FollowButton.vue'
import FollowCount from '../components/FollowCount.vue'

const authStore = useAuthStore()
const assignmentStore = useAssignmentStore()
const followStore = useFollowStore()

const teams = ref([])
const loading = ref(true)
const errorMessage = ref('')
const sportFilter = ref('')
const levelFilter = ref('')
const search = ref('')

const sports = computed(() => [...new Set(teams.value.map(team => team.sport?.name).filter(Boolean))].sort())
const levels = computed(() => {
  const source = sportFilter.value ? teams.value.filter(team => team.sport?.name === sportFilter.value) : teams.value
  return [...new Set(source.map(team => team.skill_level).filter(Boolean))].sort()
})

const filteredTeams = computed(() => {
  const query = search.value.trim().toLowerCase()
  return teams.value.filter(team => {
    if (sportFilter.value && team.sport?.name !== sportFilter.value) return false
    if (levelFilter.value && team.skill_level !== levelFilter.value) return false
    if (!query) return true
    return [team.name, team.city, team.state, team.age_group, team.skill_level].join(' ').toLowerCase().includes(query)
  })
})

onMounted(async () => {
  if (authStore.isAuthenticated) {
    await assignmentStore.loadAll()
    await followStore.loadFollows()
  }
  const { data, error } = await supabase
    .from('teams')
    .select('id, name, age_group, skill_level, city, state, logo_url, sport:sports(name)')
    .eq('active', true)
    .order('name')
  loading.value = false
  if (error) {
    errorMessage.value = error.message
    return
  }
  teams.value = data || []
  await followStore.loadFollowCounts('team', teams.value.map(team => team.id))
})
</script>
