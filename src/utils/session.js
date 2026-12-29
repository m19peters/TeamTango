// Identifies the current signed-in session so work started before sign out can be dropped.
let generation = 0
let signedIn = false
const pending = new Set()
let draining = false
let drainTimer = null
let drainDeadline = 0
let onStaleAction = null

export const sessionGeneration = () => generation

export const startSessionCheck = () => {
  const started = generation
  return () => started === generation
}

export const changeSession = (nextSignedIn) => {
  generation += 1
  signedIn = nextSignedIn
  clearTimeout(drainTimer)
  draining = !nextSignedIn
  drainDeadline = Date.now() + 10000
  if (draining) settleDrain()
}

const staleActions = () => [...pending].filter(action => action.generation !== generation)

const settleDrain = () => {
  clearTimeout(drainTimer)
  if (!draining || staleActions().length) return
  // Give callers of the finished actions a turn to run their follow-up work.
  drainTimer = setTimeout(() => {
    if (!staleActions().length) draining = false
  }, 250)
}

export const isDrainingSession = () => draining && !signedIn && Date.now() < drainDeadline

export const waitForStaleActions = (timeout = 1500) => {
  const stale = staleActions()
  if (!stale.length) return Promise.resolve()
  return Promise.race([
    Promise.all(stale.map(action => action.done)),
    new Promise(resolve => setTimeout(resolve, timeout))
  ])
}

export const setStaleActionHandler = (handler) => {
  onStaleAction = handler
}

const UNTRACKED_STORES = new Set(['auth', 'notifications', 'theme'])

export const sessionActionsPlugin = ({ store }) => {
  if (UNTRACKED_STORES.has(store.$id)) return
  store.$onAction(({ after, onError }) => {
    if (!signedIn) return
    const action = { generation }
    action.done = new Promise((resolve) => {
      const finish = () => {
        pending.delete(action)
        if (action.generation !== generation) {
          onStaleAction?.(store)
          settleDrain()
        }
        resolve()
      }
      after(finish)
      onError(finish)
    })
    pending.add(action)
  })
}
