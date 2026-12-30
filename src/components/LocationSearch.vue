<template>
  <div class="relative">
    <input
      ref="input"
      :value="modelValue"
      type="text"
      maxlength="200"
      class="input-field"
      placeholder="Search a rink, field, or city"
      :disabled="disabled"
      :required="required"
      autocomplete="off"
      @input="onInput"
      @focus="onFocus"
      @keydown.escape="closeList"
    />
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
import { nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from '../stores/auth.js'

const props = defineProps({
  modelValue: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  required: { type: Boolean, default: false }
})
const emit = defineEmits(['update:modelValue', 'place'])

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
let timer = null
let requestId = 0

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
  emit('update:modelValue', value)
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
  const label = suggestion.label.slice(0, 200)
  emit('update:modelValue', label)
  emit('place', { label, placeId: suggestion.placeId || null })
  suggestions.value = []
  open.value = false
  status.value = ''
  needsSignIn.value = false
}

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
