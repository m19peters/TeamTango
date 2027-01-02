<template>
  <div v-if="team" class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4" @click.self="$emit('close')">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-3xl w-full max-h-[90vh] overflow-y-auto shadow-2xl">
      <div class="p-6">
        <Breadcrumbs class="mb-3" :parents="[{ label: 'Teams', onClick: () => $emit('close') }]" :current="`${team.name} roster`" testid="modal-breadcrumbs" />
        <div class="flex items-start justify-between gap-4 mb-6">
          <div>
            <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100">{{ team.name }} roster</h3>
            <p class="text-sm text-gray-600 dark:text-gray-300 mt-1">
              Add players with a name, number, and picture. Expand a player to link or remove a user.
            </p>
          </div>
          <button type="button" class="text-gray-400 hover:text-gray-600 dark:hover:text-gray-300" @click="$emit('close')">
            <svg class="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
            </svg>
          </button>
        </div>
        <ManagerRosterPanel :team-id="team.id" />
      </div>
    </div>
  </div>
</template>

<script setup>
import Breadcrumbs from './Breadcrumbs.vue'
import ManagerRosterPanel from './ManagerRosterPanel.vue'

defineProps({
  team: {
    type: Object,
    default: null
  }
})

defineEmits(['close'])
</script>
