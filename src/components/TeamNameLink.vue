<template>
  <span v-if="plain" class="font-medium">{{ displayName }}</span>
  <span v-else class="relative inline" data-testid="team-name-link-wrap">
    <button
      type="button"
      class="font-medium text-primary-700 dark:text-primary-300 underline decoration-primary-700/40 underline-offset-2"
      data-testid="team-name-link"
      :aria-expanded="open"
      @click.stop="toggle"
    >{{ displayName }}</button>
    <span
      v-if="open"
      ref="popoutEl"
      class="absolute top-full z-30 mt-1 w-64 max-w-[calc(100vw-2rem)] rounded-xl border border-gray-200 dark:border-slate-600 bg-white dark:bg-slate-800 shadow-lg p-3 text-left"
      :style="popoutStyle"
      data-testid="team-name-popout"
      @click.stop
    >
      <span class="flex items-start gap-2">
        <UserAvatar :src="team?.logo_url || ''" :name="displayName" />
        <span class="min-w-0">
          <span class="block text-sm font-medium text-gray-900 dark:text-gray-100 break-words">{{ displayName }}</span>
          <span class="block text-xs text-gray-500" data-testid="team-name-popout-followers">{{ followerLabel }}</span>
          <span v-if="ratingLabel" class="block text-xs text-gray-500" data-testid="team-name-popout-mhr">{{ ratingLabel }}</span>
        </span>
      </span>
      <button
        type="button"
        class="mt-2 text-sm text-primary-700 dark:text-primary-300 underline"
        data-testid="team-name-popout-view"
        @click="openTeam"
      >View</button>
    </span>
  </span>
  <PublicTeamPageModal
    v-if="modalOpen"
    :team-id="teamId"
    :team-name="displayName"
    :back-label="backLabel"
    :ancestors="ancestors"
    @close="modalOpen = false"
  />
</template>

<script setup>
import { computed, inject, nextTick, onMounted, onUnmounted, ref, watch } from 'vue'
import { supabase } from '../config/supabase.js'
import { usePageBreadcrumbs } from '../composables/usePageBreadcrumbs.js'
import { sportDetailSummary } from '../data/sportDetailFields.js'
import PublicTeamPageModal from './PublicTeamPageModal.vue'
import UserAvatar from './UserAvatar.vue'

const props = defineProps({
  teamId: { type: String, required: true },
  name: { type: String, default: '' }
})

const context = inject('feedTeamLinkContext', null)
const { currentPageLabel } = usePageBreadcrumbs()
const open = ref(false)
const modalOpen = ref(false)
const team = ref(null)
const loaded = ref(false)
const popoutEl = ref(null)
const popoutStyle = ref({ left: '0px' })

const plain = computed(() => Boolean(context?.pageTeamId && context.pageTeamId === props.teamId))
const displayName = computed(() => team.value?.name || props.name || 'Team')
const backLabel = computed(() => context?.backLabel || currentPageLabel.value || 'Feed')
const ancestors = computed(() => context?.ancestors || [])

const followerLabel = computed(() => {
  if (!loaded.value) return 'Loading...'
  if (!team.value) return 'Followers unavailable'
  const count = Number(team.value.follower_count) || 0
  return count === 1 ? '1 follower' : `${count} followers`
})

const ratingLabel = computed(() => {
  if (!team.value) return ''
  if (team.value.sport?.name !== 'Hockey') return ''
  const summary = sportDetailSummary('Hockey', team.value.sport_details)
  return summary[0] || 'No MHR'
})

const loadTeam = async () => {
  const { data, error } = await supabase
    .from('teams')
    .select('id, name, logo_url, follower_count, sport_details, sport:sports(name)')
    .eq('id', props.teamId)
    .maybeSingle()
  if (!error) team.value = data
  loaded.value = true
}

const toggle = async () => {
  open.value = !open.value
  if (open.value && !team.value) await loadTeam()
  if (open.value) {
    await nextTick()
    placePopout()
    popoutEl.value?.scrollIntoView({ block: 'nearest', inline: 'nearest' })
  }
}

const openTeam = async () => {
  if (!team.value) await loadTeam()
  open.value = false
  modalOpen.value = true
}

const placePopout = () => {
  const popout = popoutEl.value
  const wrap = popout?.parentElement
  if (!popout || !wrap) return
  const wrapRect = wrap.getBoundingClientRect()
  const width = popout.offsetWidth
  const maxLeft = window.innerWidth - 8 - width - wrapRect.left
  const minLeft = 8 - wrapRect.left
  const left = Math.max(minLeft, Math.min(0, maxLeft))
  popoutStyle.value = { left: `${left}px` }
}

const closePopout = () => {
  open.value = false
}

watch(() => props.teamId, () => {
  team.value = null
  loaded.value = false
  open.value = false
  modalOpen.value = false
})

onMounted(() => document.addEventListener('click', closePopout))
onUnmounted(() => document.removeEventListener('click', closePopout))
</script>
