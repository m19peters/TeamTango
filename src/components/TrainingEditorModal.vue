<template>
  <ModalShell :title="heading" :parents="[{ label: backLabel }]" :current="heading" @close="$emit('close')">
    <form class="space-y-4" novalidate @submit.prevent="save">
      <div>
        <FormLabel html-for="training-name" required>Training name</FormLabel>
        <input id="training-name" v-model="form.name" class="input-field" maxlength="120" data-testid="training-name" />
        <FormError :message="errors.name" />
      </div>
      <div>
        <FormLabel html-for="training-sport" required>Sport</FormLabel>
        <select id="training-sport" v-model="form.sportId" class="input-field" data-testid="training-sport">
          <option value="">Choose a sport</option>
          <option v-for="sport in teamStore.sports" :key="sport.id" :value="sport.id">{{ sport.name }}</option>
        </select>
        <FormError :message="errors.sport" />
      </div>
      <div>
        <FormLabel html-for="training-description">Description</FormLabel>
        <textarea id="training-description" v-model="form.description" class="input-field" rows="3" data-testid="training-description"></textarea>
      </div>
      <FormError :message="summary" testid="training-editor-error" />
      <div class="flex gap-3">
        <button type="button" class="btn btn-secondary flex-1" @click="$emit('close')">Cancel</button>
        <button type="submit" class="btn btn-primary flex-1" :disabled="saving" data-testid="training-save">{{ saving ? 'Saving...' : 'Save training' }}</button>
      </div>
    </form>
  </ModalShell>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useTeamStore } from '../stores/teams.js'
import { useTrainingStore } from '../stores/trainings.js'
import { requiredText, useFormErrors } from '../composables/useFormErrors.js'
import ModalShell from './ModalShell.vue'
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'

const props = defineProps({
  training: { type: Object, default: null },
  backLabel: { type: String, default: 'Training' }
})
const emit = defineEmits(['close', 'saved'])
const teamStore = useTeamStore()
const trainingStore = useTrainingStore()
const saving = ref(false)
const heading = computed(() => (props.training ? 'Edit training' : 'Create training'))
const { errors, summary, clearErrors, setError, finish } = useFormErrors()
const form = reactive({
  name: props.training?.name || '',
  sportId: props.training?.sport_id || '',
  description: props.training?.description || ''
})

onMounted(() => {
  if (!teamStore.sports.length) teamStore.loadSports()
})

const save = async () => {
  clearErrors()
  const nameError = requiredText(form.name, 'Training name')
  if (nameError) setError('name', nameError)
  const sportError = requiredText(form.sportId, 'Sport')
  if (sportError) setError('sport', sportError)
  if (!finish()) return
  saving.value = true
  const result = await trainingStore.saveTraining(form, props.training?.id || null)
  saving.value = false
  if (result.error) {
    setError('save', result.error.message || 'Could not save the training.')
    finish()
    return
  }
  emit('saved', result.data)
}
</script>
