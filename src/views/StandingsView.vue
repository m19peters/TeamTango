<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-5xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Standings" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Standings</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Order is wins, then ties. Tournament staff can edit points by hand.</p>
        <div class="grid grid-cols-1 sm:grid-cols-3 gap-2">
          <select v-model="filters.age" class="input-field">
            <option value="">All ages</option>
            <option v-for="age in ages" :key="age" :value="age">{{ age }}</option>
          </select>
          <select v-model="filters.level" class="input-field">
            <option value="">All levels</option>
            <option v-for="level in levels" :key="level" :value="level">{{ level }}</option>
          </select>
          <select v-model="filters.division" class="input-field">
            <option value="">All divisions</option>
            <option v-for="name in divisionNames" :key="name" :value="name">{{ name }}</option>
          </select>
        </div>
      </div>

      <div v-for="group in grouped" :key="group.key" class="card space-y-3" data-testid="standings-division">
        <h2 class="font-semibold text-gray-900 dark:text-gray-100">{{ group.label }}</h2>
        <div class="hidden md:block overflow-x-auto">
          <table class="min-w-full text-sm">
            <thead>
              <tr class="text-left text-gray-500">
                <th class="py-2 pr-3">Team</th>
                <th class="py-2 pr-3">W</th>
                <th class="py-2 pr-3">L</th>
                <th class="py-2 pr-3">T</th>
                <th class="py-2 pr-3">GF</th>
                <th class="py-2 pr-3">GA</th>
                <th class="py-2 pr-3">Pts</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in group.rows" :key="row.registration_id" class="border-t border-gray-100 dark:border-slate-700">
                <td class="py-2 pr-3">
                  <button type="button" class="text-primary-700 dark:text-primary-300" @click="openTeam(row)">{{ row.team_name }}</button>
                </td>
                <td class="py-2 pr-3">{{ row.wins }}</td>
                <td class="py-2 pr-3">{{ row.losses }}</td>
                <td class="py-2 pr-3">{{ row.ties }}</td>
                <td class="py-2 pr-3">{{ row.goals_for }}</td>
                <td class="py-2 pr-3">{{ row.goals_against }}</td>
                <td class="py-2 pr-3">
                  <input
                    v-if="assignmentStore.isTournamentStaff"
                    class="input-field w-20"
                    type="number"
                    :value="row.points ?? ''"
                    @change="savePoints(row, $event.target.value)"
                  />
                  <span v-else>{{ row.points ?? '—' }}</span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <div class="md:hidden space-y-2">
          <div v-for="row in group.rows" :key="row.registration_id" class="rounded-lg bg-gray-50 dark:bg-slate-700 p-3">
            <button type="button" class="font-medium text-primary-700 dark:text-primary-300" @click="openTeam(row)">{{ row.team_name }}</button>
            <p class="text-sm text-gray-600 dark:text-gray-300">{{ row.wins }}-{{ row.losses }}-{{ row.ties }} · GF {{ row.goals_for }} · GA {{ row.goals_against }}</p>
            <label v-if="assignmentStore.isTournamentStaff" class="text-xs text-gray-500">Points
              <input class="input-field mt-1" type="number" :value="row.points ?? ''" @change="savePoints(row, $event.target.value)" />
            </label>
            <p v-else class="text-sm">Points {{ row.points ?? '—' }}</p>
          </div>
        </div>
      </div>
      <p v-if="!grouped.length" class="card text-sm text-gray-600 dark:text-gray-300">No registered teams in these filters.</p>
    </div>

    <PublicTeamPageModal
      v-if="openTeamId"
      :team-id="openTeamId"
      :team-name="openTeamName"
      back-label="Standings"
      @close="openTeamId = null; openTeamName = ''"
    />
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useAssignmentStore } from '../stores/assignments.js'
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentManageStore, divisionLabel } from '../stores/tournamentManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import PublicTeamPageModal from '../components/PublicTeamPageModal.vue'

const assignmentStore = useAssignmentStore()
const viewingAsTeamStore = useViewingAsTeamStore()
const manage = useTournamentManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const filters = reactive({ age: '', level: '', division: '' })
const openTeamId = ref(null)
const openTeamName = ref('')

const rows = computed(() => manage.standings.filter(row => row.status === 'registered'))
const ages = computed(() => [...new Set(rows.value.map(row => row.age_group))])
const levels = computed(() => [...new Set(rows.value.map(row => row.skill_level))])
const divisionNames = computed(() => [...new Set(rows.value.map(row => row.division_name).filter(Boolean))])

const filtered = computed(() => rows.value.filter(row => {
  if (filters.age && row.age_group !== filters.age) return false
  if (filters.level && row.skill_level !== filters.level) return false
  if (filters.division && row.division_name !== filters.division) return false
  return true
}))

const grouped = computed(() => {
  const groups = []
  for (const row of filtered.value) {
    const key = row.division_id
    let group = groups.find(item => item.key === key)
    if (!group) {
      group = {
        key,
        label: row.division_id ? divisionLabel(row) : `${row.age_group} · Not assigned`,
        rows: []
      }
      groups.push(group)
    }
    group.rows.push(row)
  }
  return groups
})

const reload = async () => {
  const id = viewingAsTeamStore.selectedTournamentId
  if (id) await manage.loadStandings(id)
}

const savePoints = async (row, value) => {
  const points = value === '' ? null : Number(value)
  await manage.updatePoints(viewingAsTeamStore.selectedTournamentId, row.registration_id, Number.isFinite(points) ? points : null)
}

const openTeam = (row) => {
  openTeamId.value = row.team_id
  openTeamName.value = row.team_name || ''
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTournamentId, reload)
</script>
