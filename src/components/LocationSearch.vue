<template>
  <div class="relative">
    <input
      :value="modelValue"
      type="text"
      maxlength="200"
      class="input-field"
      placeholder="Search a rink, field, or city"
      :disabled="disabled"
      autocomplete="off"
      @input="onInput"
      @focus="open = suggestions.length > 0"
    />
    <p v-if="status" class="mt-1 text-xs text-gray-500 dark:text-gray-400">{{ status }}</p>
    <ul v-if="open && suggestions.length" class="absolute z-20 mt-1 w-full rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg max-h-56 overflow-y-auto">
      <li v-for="suggestion in suggestions" :key="suggestion.placeId || suggestion.label">
        <button type="button" class="w-full text-left px-3 py-2 hover:bg-gray-50 dark:hover:bg-slate-700" @click="choose(suggestion)">
          <span class="block text-sm font-medium text-gray-900 dark:text-gray-100">{{ suggestion.name }}</span>
          <span v-if="suggestion.detail" class="block text-xs text-gray-500 dark:text-gray-400">{{ suggestion.detail }}</span>
        </button>
      </li>
    </ul>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import { supabase } from '../config/supabase.js'

const props = defineProps({
  modelValue: { type: String, default: '' },
  disabled: { type: Boolean, default: false }
})
const emit = defineEmits(['update:modelValue'])

const suggestions = ref([])
const open = ref(false)
const status = ref('')
let timer = null
let requestId = 0

const onInput = (event) => {
  const value = event.target.value
  emit('update:modelValue', value)
  status.value = ''
  clearTimeout(timer)
  if (value.trim().length < 2 || props.disabled) {
    suggestions.value = []
    open.value = false
    return
  }
  timer = setTimeout(() => search(value), 300)
}

const search = async (query) => {
  const current = ++requestId
  const { data } = await supabase.auth.getSession()
  const token = data.session?.access_token
  if (!token) return

  try {
    const response = await fetch('/api/places', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`
      },
      body: JSON.stringify({ query })
    })
    const payload = await response.json()
    if (current !== requestId) return
    if (!response.ok) {
      suggestions.value = []
      open.value = false
      status.value = payload.error || 'Place search is unavailable. You can still type a location.'
      return
    }
    suggestions.value = payload.suggestions || []
    open.value = suggestions.value.length > 0
  } catch (error) {
    if (current !== requestId) return
    suggestions.value = []
    open.value = false
    status.value = 'Place search is unavailable. You can still type a location.'
  }
}

const choose = (suggestion) => {
  emit('update:modelValue', suggestion.label.slice(0, 200))
  suggestions.value = []
  open.value = false
  status.value = ''
}
</script>
