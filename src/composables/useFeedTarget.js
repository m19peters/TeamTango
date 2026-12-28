import { nextTick, onUnmounted, provide, watch } from 'vue'
import { useFeedStore } from '../stores/feeds.js'
import { useNotificationStore } from '../stores/notifications.js'

let scopeCount = 0

const nextFrame = () => new Promise(resolve => requestAnimationFrame(() => resolve()))

const findPostElement = (root, id) => {
  if (!root || !id) return null
  return root.querySelector(`[data-feed-id="${CSS.escape(id)}"]`)
}

const scrollToPost = (postEl, replyEl) => {
  const scroller = postEl.closest('main')
  if (!scroller) {
    ;(replyEl || postEl).scrollIntoView({ block: 'start' })
    return
  }
  const margin = 12
  const view = scroller.getBoundingClientRect()
  const post = postEl.getBoundingClientRect()
  let offset = post.top - view.top - margin
  if (replyEl) {
    const reply = replyEl.getBoundingClientRect()
    const visibleHeight = scroller.clientHeight - margin * 2
    if (reply.bottom - post.top > visibleHeight) {
      offset = reply.height > visibleHeight
        ? reply.top - view.top - margin
        : reply.bottom - view.top - (scroller.clientHeight - margin)
    }
  }
  scroller.scrollTop += offset
}

export function useFeedTarget({ root, matches, reload, hasPost }) {
  const feedStore = useFeedStore()
  const notificationStore = useNotificationStore()
  scopeCount += 1
  const scope = scopeCount
  provide('feedRevealScope', scope)

  let ready = false
  let alive = true
  let handled = 0

  const pending = () => {
    const target = feedStore.target
    return target && target.token !== handled && matches(target) ? target : null
  }

  const revealTarget = async () => {
    const target = pending()
    if (!target || !alive) return
    handled = target.token
    if (!(await hasPost(target))) {
      if (alive && feedStore.target?.token === target.token) {
        feedStore.clearTarget(target.token)
        notificationStore.info('Post unavailable', 'That post is no longer available.')
      }
      return
    }
    if (!alive || feedStore.target?.token !== target.token) return
    const replyId = feedStore.showReveal(scope, target.postId, target.replyId)
    feedStore.clearTarget(target.token)
    await nextTick()
    await nextFrame()
    if (!alive) return
    feedStore.finishExpand(scope)
    const postEl = findPostElement(root.value, target.postId)
    if (!postEl) return
    scrollToPost(postEl, findPostElement(postEl, replyId))
    await nextFrame()
    if (alive && postEl.isConnected) scrollToPost(postEl, findPostElement(postEl, replyId))
  }

  const settle = async (loadedToken) => {
    ready = true
    const target = pending()
    if (!target) return
    if (target.token !== loadedToken) await reload()
    await revealTarget()
  }

  watch(() => feedStore.target?.token, async () => {
    if (!ready) return
    const target = pending()
    if (!target) return
    await reload()
    await settle(target.token)
  })

  onUnmounted(() => {
    alive = false
    feedStore.clearReveal(scope)
  })

  return { settle, scope }
}
