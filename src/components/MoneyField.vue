<template>
  <div>
    <FormLabel :html-for="id" :required="required">{{ label }}</FormLabel>
    <input
      :id="id"
      :value="modelValue"
      class="input-field"
      type="text"
      inputmode="decimal"
      autocomplete="off"
      :placeholder="placeholder"
      :disabled="disabled"
      :data-testid="testid"
      @input="$emit('update:modelValue', $event.target.value)"
    />
    <FormError v-if="error" :message="error" :testid="testid ? `${testid}-error` : 'money-error'" />
  </div>
</template>

<script setup>
import FormLabel from './FormLabel.vue'
import FormError from './FormError.vue'

defineProps({
  id: { type: String, required: true },
  label: { type: String, default: 'Amount' },
  modelValue: { type: [String, Number], default: '' },
  required: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  placeholder: { type: String, default: '' },
  error: { type: String, default: '' },
  testid: { type: String, default: '' }
})
defineEmits(['update:modelValue'])
</script>
