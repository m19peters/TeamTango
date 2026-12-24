<script setup>
import { computed } from 'vue'
import { useThemeStore } from '../stores/theme.js'
import markLight from '../assets/team_tango_mark_light.png'
import markDark from '../assets/team_tango_mark_dark.png'
import lockupLight from '../assets/team_tango_logo_light.png'
import lockupDark from '../assets/team_tango_logo_dark.png'

const props = defineProps({
  variant: {
    type: String,
    default: 'mark'
  },
  surface: {
    type: String,
    default: 'auto'
  }
})

const themeStore = useThemeStore()

const src = computed(() => {
  const dark = props.surface === 'light' ? false : themeStore.isDark
  if (props.variant === 'lockup') return dark ? lockupDark : lockupLight
  return dark ? markDark : markLight
})
</script>

<template>
  <img :src="src" alt="TeamTango" class="object-contain" />
</template>
