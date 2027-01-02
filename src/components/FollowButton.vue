<template>
  <button
    v-if="canShow"
    type="button"
    class="btn text-sm whitespace-nowrap shrink-0"
    :class="followStore.isFollowing(kind, targetId) ? 'btn-secondary' : 'btn-primary'"
    :disabled="busy"
    :data-testid="testid || undefined"
    @click.stop="onClick"
  >
    {{ followStore.isFollowing(kind, targetId) ? 'Following' : 'Follow' }}
  </button>
</template>

<script setup>
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth.js'
import { useFollowStore } from '../stores/follows.js'
import { useTrainingMembershipStore } from '../stores/trainingMembership.js'

const props = defineProps({
  kind: { type: String, required: true },
  targetId: { type: String, required: true },
  testid: { type: String, default: '' }
})
const emit = defineEmits(['changed'])

const router = useRouter()
const authStore = useAuthStore()
const followStore = useFollowStore()
const trainingMembership = useTrainingMembershipStore()
const busy = ref(false)

const canShow = computed(() => {
  if (!props.targetId) return false
  if (!authStore.isAuthenticated) return true
  if (props.kind === 'trainer') return props.targetId !== authStore.user?.id
  if (props.kind === 'training') {
    const role = trainingMembership.roleFor(props.targetId)
    if (role === 'head_trainer' || role === 'trainer') return false
    return true
  }
  return !followStore.belongsTo(props.kind, props.targetId)
})

const onClick = async () => {
  if (!authStore.isAuthenticated) {
    const { path, query } = router.currentRoute.value
    const redirect = path === '/' && query.age ? router.resolve({ path: '/rankings', query }).fullPath : '/rankings'
    router.push(`/login?redirect=${encodeURIComponent(redirect)}`)
    return
  }
  busy.value = true
  await followStore.toggleFollow(props.kind, props.targetId)
  busy.value = false
  emit('changed')
}
</script>
