<template>
  <div class="relative">
    <input
      :id="id"
      ref="input"
      :value="modelValue"
      type="text"
      maxlength="200"
      class="input-field"
      :placeholder="placeholder"
      :disabled="disabled"
      :required="required"
      :aria-invalid="needsChoice ? 'true' : undefined"
      autocomplete="off"
      @input="onInput"
      @focus="onFocus"
      @keydown.escape="closeList"
    />
    <p v-if="needsChoice" class="mt-1 text-xs text-red-600 dark:text-red-400" role="alert">Choose a place from the list.</p>
    <p v-if="status" class="mt-1 text-xs text-gray-500 dark:text-gray-400">
      {{ status }}
      <button
        v-if="needsSignIn"
        type="button"
        class="ml-1 underline text-primary-700 dark:text-primary-300"
        @click="goToSignIn"
      >Sign in</button>
    </p>
    <Teleport to="body">
      <ul
        v-if="open && suggestions.length"
        ref="list"
        class="fixed z-[10050] rounded-lg border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg max-h-56 overflow-y-auto"
        :style="listStyle"
      >
        <li v-for="suggestion in suggestions" :key="suggestion.placeId || suggestion.label">
          <button type="button" class="w-full text-left px-3 py-2 hover:bg-gray-50 dark:hover:bg-slate-700" @mousedown.prevent="choose(suggestion)">
            <span class="block text-sm font-medium text-gray-900 dark:text-gray-100">{{ suggestion.name }}</span>
            <span v-if="suggestion.detail" class="block text-xs text-gray-500 dark:text-gray-400">{{ suggestion.detail }}</span>
          </button>
        </li>
      </ul>
    </Teleport>
  </div>
</template>

<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'

const props = defineProps({
  id: { type: String, default: undefined },
  modelValue: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  required: { type: Boolean, default: false },
  requirePlace: { type: Boolean, default: false },
  placeholder: { type: String, default: 'Search a rink, field, or city' }
})
const emit = defineEmits(['update:modelValue', 'place', 'unavailable'])

const authStore = useAuthStore()
const router = useRouter()
const route = useRoute()
const input = ref(null)
const list = ref(null)
const suggestions = ref([])
const open = ref(false)
const status = ref('')
const needsSignIn = ref(false)
const listStyle = ref({})
const chosenLabel = ref('')
const placesUnavailable = ref(false)
const userEdited = ref(false)
let timer = null
let requestId = 0

const currentValue = () => String(props.modelValue || '').trim()

const needsChoice = computed(() => (
  props.requirePlace
  && userEdited.value
  && currentValue()
  && chosenLabel.value !== currentValue()
  && !placesUnavailable.value
))

const closeList = () => {
  open.value = false
}

const updateListPosition = () => {
  const el = input.value
  if (!el) return
  const rect = el.getBoundingClientRect()
  const listHeight = list.value?.offsetHeight || 224
  const spaceBelow = window.innerHeight - rect.bottom
  const openUp = spaceBelow < listHeight + 8 && rect.top > spaceBelow
  listStyle.value = {
    top: openUp ? `${Math.round(rect.top - listHeight - 4)}px` : `${Math.round(rect.bottom + 4)}px`,
    left: `${Math.round(rect.left)}px`,
    width: `${Math.round(rect.width)}px`
  }
}

const onFocus = () => {
  if (!suggestions.value.length) return
  open.value = true
}

const onDocumentPointerDown = (event) => {
  if (!open.value) return
  if (input.value?.contains(event.target) || list.value?.contains(event.target)) return
  closeList()
}

const onInput = (event) => {
  const value = event.target.value
  userEdited.value = true
  emit('update:modelValue', value)
  if (value.trim() !== chosenLabel.value) emit('place', { label: value, placeId: null })
  status.value = ''
  needsSignIn.value = false
  clearTimeout(timer)
  if (value.trim().length < 2 || props.disabled) {
    suggestions.value = []
    open.value = false
    return
  }
  timer = setTimeout(() => search(value), 300)
}

const askToSignIn = () => {
  suggestions.value = []
  open.value = false
  needsSignIn.value = true
  status.value = 'Your session ended. Sign in to search places.'
}

const goToSignIn = async () => {
  await authStore.signOut()
  const redirect = route.fullPath && route.fullPath !== '/login' ? route.fullPath : '/teams'
  await router.push(`/login?redirect=${encodeURIComponent(redirect)}`)
}

const search = async (query) => {
  const current = ++requestId
  needsSignIn.value = false
  const { data, error: sessionError } = await supabase.auth.getSession()
  const token = data.session?.access_token
  if (sessionError || !token) {
    if (current !== requestId) return
    askToSignIn()
    return
  }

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
    if (response.status === 401) {
      askToSignIn()
      return
    }
    if (!response.ok) {
      suggestions.value = []
      open.value = false
      placesUnavailable.value = response.status === 503
      if (placesUnavailable.value) emit('unavailable')
      status.value = payload.error || 'Place search is unavailable. You can still type a location.'
      return
    }
    suggestions.value = payload.suggestions || []
    open.value = suggestions.value.length > 0
  } catch (error) {
    if (current !== requestId) return
    suggestions.value = []
    open.value = false
    placesUnavailable.value = true
    emit('unavailable')
    status.value = 'Place search is unavailable. You can still type a location.'
  }
}

const choose = async (suggestion) => {
  const label = suggestion.label.slice(0, 200)
  chosenLabel.value = label
  emit('update:modelValue', label)
  suggestions.value = []
  open.value = false
  status.value = ''
  needsSignIn.value = false
  userEdited.value = false
  let details = {
    label,
    placeId: suggestion.placeId || null,
    name: suggestion.name || '',
    detail: suggestion.detail || ''
  }
  if (suggestion.placeId) {
    try {
      const { data } = await supabase.auth.getSession()
      const token = data.session?.access_token
      if (token) {
        const response = await fetch('/api/places', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${token}`
          },
          body: JSON.stringify({ placeId: suggestion.placeId })
        })
        if (response.ok) details = { ...details, ...(await response.json()) }
      }
    } catch {
      // Keep the chosen label when details cannot load.
    }
  }
  emit('place', details)
}

onMounted(() => {
  const initial = currentValue()
  if (initial) chosenLabel.value = initial
})

watch(() => props.modelValue, (value) => {
  if (userEdited.value) return
  chosenLabel.value = String(value || '').trim()
})

const onViewportChange = () => {
  if (open.value) updateListPosition()
}

watch(open, async (isOpen) => {
  if (!isOpen) return
  await nextTick()
  updateListPosition()
})

window.addEventListener('resize', onViewportChange)
window.addEventListener('scroll', onViewportChange, true)
document.addEventListener('pointerdown', onDocumentPointerDown)

onBeforeUnmount(() => {
  clearTimeout(timer)
  window.removeEventListener('resize', onViewportChange)
  window.removeEventListener('scroll', onViewportChange, true)
  document.removeEventListener('pointerdown', onDocumentPointerDown)
})
</script>
