<template>
  <div class="card space-y-2" :data-testid="testid">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <p class="font-medium text-gray-900 dark:text-gray-100">{{ formatTrainingDate(event.event_date) }} {{ formatTrainingTime(event.event_time) }}</p>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ event.location }}</p>
        <p class="text-sm text-gray-600 dark:text-gray-300">{{ eventCountLabel(event) }} registered</p>
        <p v-if="eventIsFull(event)" class="text-xs font-medium text-amber-700 dark:text-amber-300">Full</p>
        <p v-if="event.my_status" class="text-xs text-primary-700 dark:text-primary-300">{{ statusLabel(event.my_status) }}</p>
        <p v-if="showMeta" class="text-xs text-gray-500">{{ [eventAgeLabel(event), genderLabel(event.gender), (event.skill_levels || []).join(', '), costLabel(event.cost)].filter(Boolean).join(' · ') }}</p>
      </div>
      <slot name="actions" />
    </div>
    <p v-if="event.description" class="text-sm text-gray-700 dark:text-gray-200">{{ event.description }}</p>
    <slot />
  </div>
</template>

<script setup>
import { costLabel, eventAgeLabel, eventCountLabel, eventIsFull, formatTrainingDate, formatTrainingTime, statusLabel } from '../utils/trainingFormat.js'
import { genderLabel } from '../data/teamGender.js'

defineProps({
  event: { type: Object, required: true },
  showMeta: { type: Boolean, default: false },
  testid: { type: String, default: 'training-event-card' }
})
</script>
