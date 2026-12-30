<template>
  <div class="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-[10000] p-4">
    <div class="bg-white dark:bg-slate-800 rounded-lg max-w-lg w-full max-h-[85vh] overflow-y-auto shadow-2xl p-6">
      <Breadcrumbs
        class="mb-3"
        :parents="[{ label: backLabel, onClick: () => $emit('close') }]"
        :current="heading"
        testid="modal-breadcrumbs"
      />
      <h3 class="text-lg font-medium text-gray-900 dark:text-gray-100 mb-4">{{ heading }}</h3>
      <form class="space-y-4" @submit.prevent="save">
        <div>
          <label class="block text-sm font-medium mb-1" for="training-name">Training name</label>
          <input id="training-name" v-model="form.name" class="input-field" required maxlength="120" data-testid="training-name" />
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="training-sport">Sport</label>
          <select id="training-sport" v-model="form.sportId" class="input-field" required data-testid="training-sport">
            <option value="">Choose a sport</option>
            <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
          </select>
        </div>
        <div>
          <label class="block text-sm font-medium mb-1" for="training-description">Description</label>
          <textarea id="training-description" v-model="form.description" class="input-field" rows="3" data-testid="training-description"></textarea>
        </div>
        <div class="flex gap-3">
          <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
          <button type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="training-save">{{ saving ? 'Saving...' : 'Save training' }}</button>
        </div>
      </form>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTrainingStore } from '../stores/trainings.js'
import Breadcrumbs from './Breadcrumbs.vue'

const props = defineProps({
  training: { type: Object, default: null },
  backLabel: { type: String, default: 'Training' }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const trainingStore = useTrainingStore()
const saving = ref(false)
const heading = computed(() => (props.training ? 'Edit training' : 'Add training'))
const form = reactive({
  name: props.training?.name || '',
  sportId: props.training?.sport_id || '',
  description: props.training?.description || ''
})

onMounted(() => {
  if (!teamStore.sports.length) teamStore.loadSports()
})

const save = async () => {
  saving.value = true
  const result = await trainingStore.saveTraining(form, props.training?.id || null)
  saving.value = false
  if (!result.error) emit('saved', result.data)
}
</script>
