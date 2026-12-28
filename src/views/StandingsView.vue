<template>
  <div class="min-h-screen bg-gray-50 dark:bg-slate-900 pb-24 md:pb-8">
    <div class="max-w-5xl mx-auto px-4 py-4 space-y-4">
      <Breadcrumbs :parents="assignmentCrumbs" current="Standings" />
      <div class="card space-y-3">
        <h1 class="text-2xl font-bold text-gray-900 dark:text-gray-100">Standings</h1>
        <p class="text-sm text-gray-600 dark:text-gray-300">Wins, losses, and ties come from recorded outcomes. Points are assigned when the score is recorded.</p>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
          <select v-model="filters.age" class="input-field">
            <option value="">All ages</option>
            <option v-for="age in ages" :key="age" :value="age">{{ age }}</option>
          </select>
          <select v-model="filters.division" class="input-field">
            <option value="">All divisions</option>
            <option v-for="name in divisionNames" :key="name" :value="name">{{ name }}</option>
          </select>
        </div>
      </div>

      <div v-for="group in grouped" :key="group.key" class="card space-y-3" data-testid="standings-division">
        <h2 class="font-semibold text-gray-900 dark:text-gray-100">{{ group.label }}</h2>
        <div class="overflow-x-auto">
          <table class="min-w-full text-sm" data-testid="standings-table">
            <thead>
              <tr class="text-left text-xs uppercase tracking-wide text-gray-500">
                <th class="py-2 pr-3 font-medium">Team</th>
                <th class="py-2 px-2 font-medium text-right">W</th>
                <th class="py-2 px-2 font-medium text-right">L</th>
                <th class="py-2 px-2 font-medium text-right">T</th>
                <th class="py-2 px-2 font-medium text-right">PCT</th>
                <th class="py-2 px-2 font-medium text-right">Pts</th>
                <th class="py-2 px-2 font-medium text-right">PF</th>
                <th class="py-2 pl-2 font-medium text-right">PA</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in group.rows" :key="row.registration_id" class="border-t border-gray-100 dark:border-slate-700">
                <td class="py-2 pr-3">
                  <button type="button" class="text-left font-medium text-gray-900 dark:text-gray-100" @click="openTeam(row)">{{ row.team_name }}</button>
                </td>
                <td class="py-2 px-2 text-right tabular-nums">{{ row.wins }}</td>
                <td class="py-2 px-2 text-right tabular-nums">{{ row.losses }}</td>
                <td class="py-2 px-2 text-right tabular-nums">{{ row.ties }}</td>
                <td class="py-2 px-2 text-right tabular-nums">{{ pctLabel(row) }}</td>
                <td class="py-2 px-2 text-right tabular-nums">{{ row.points ?? 0 }}</td>
                <td class="py-2 px-2 text-right tabular-nums">{{ row.points_for }}</td>
                <td class="py-2 pl-2 text-right tabular-nums">{{ row.points_against }}</td>
              </tr>
            </tbody>
          </table>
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
import { useViewingAsTeamStore } from '../stores/viewingAsTeam.js'
import { useTournamentManageStore, divisionLabel } from '../stores/tournamentManage.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import Breadcrumbs from '../components/Breadcrumbs.vue'
import PublicTeamPageModal from '../components/PublicTeamPageModal.vue'

const viewingAsTeamStore = useViewingAsTeamStore()
const manage = useTournamentManageStore()
const { assignmentCrumbs } = usePageBreadcrumbs()
const filters = reactive({ age: '', division: '' })
const openTeamId = ref(null)
const openTeamName = ref('')

const rows = computed(() => manage.standings.filter(row => row.status === 'registered'))
const ages = computed(() => [...new Set(rows.value.map(row => row.age_group))])
const divisionNames = computed(() => [...new Set(rows.value.map(row => row.division_name).filter(Boolean))])

const filtered = computed(() => rows.value.filter(row => {
  if (filters.age && row.age_group !== filters.age) return false
  if (filters.division && row.division_name !== filters.division) return false
  return true
}))

const gamesPlayed = (row) => Number(row.wins || 0) + Number(row.losses || 0) + Number(row.ties || 0)

const pctValue = (row) => {
  const games = gamesPlayed(row)
  if (!games) return -1
  return (Number(row.wins || 0) + Number(row.ties || 0) * 0.5) / games
}

const pctLabel = (row) => {
  const value = pctValue(row)
  return value < 0 ? '—' : value.toFixed(3)
}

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
  for (const group of groups) {
    group.rows.sort((left, right) => {
      const pctDiff = pctValue(right) - pctValue(left)
      if (pctDiff) return pctDiff
      if (right.wins !== left.wins) return right.wins - left.wins
      const leftDiff = Number(left.points_for || 0) - Number(left.points_against || 0)
      const rightDiff = Number(right.points_for || 0) - Number(right.points_against || 0)
      if (rightDiff !== leftDiff) return rightDiff - leftDiff
      return String(left.team_name || '').localeCompare(String(right.team_name || ''))
    })
  }
  return groups
})

const reload = async () => {
  const id = viewingAsTeamStore.selectedTournamentId
  if (id) await manage.loadStandings(id)
}

const openTeam = (row) => {
  openTeamId.value = row.team_id
  openTeamName.value = row.team_name || ''
}

onMounted(reload)
watch(() => viewingAsTeamStore.selectedTournamentId, reload)
</script>
