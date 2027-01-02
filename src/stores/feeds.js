import { defineStore } from 'pinia'
import { startSessionCheck } from '../utils/session.js'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const useFeedStore = defineStore('feeds', () => {
  const forYou = ref([])
  const forYouHasOlder = ref(false)
  const forYouHasNewer = ref(false)
  const forYouLoadingOlder = ref(false)
  const forYouRefreshing = ref(false)
  const teamPosts = ref([])
  const tournamentPosts = ref([])
  const publicPosts = ref([])
  const trainingPublicPosts = ref([])
  const inquiries = ref([])
  const promotions = ref([])
  const repliesByParent = ref({})
  const unread = ref({ forYou: 0, assignments: {} })
  const loading = ref(false)
  const teamFeedOwner = ref(null)
  const teamFeedHasOlder = ref(false)
  const teamFeedHasNewer = ref(false)
  const teamFeedLoadingOlder = ref(false)
  const teamFeedRefreshing = ref(false)
  const tournamentHomePosts = ref([])
  const tournamentHomeOwner = ref(null)
  const tournamentHomeHasOlder = ref(false)
  const tournamentHomeHasNewer = ref(false)
  const tournamentHomeLoadingOlder = ref(false)
  const tournamentHomeRefreshing = ref(false)
  const tournamentHomeFilter = ref({ scope: 'all', teamId: null })
  const target = ref(null)
  const reveal = ref(null)
  const HOME_FEED_PAGE_SIZE = 50
  const HOME_FEED_WINDOW = 100
  let targetToken = 0
  let highlightTimer = null
  let pinnedForYou = null
  const latestLoads = {}

  const trackLoad = async (key, run) => {
    const entry = {}
    const isCurrent = startSessionCheck()
    latestLoads[key] = entry
    entry.promise = run(() => latestLoads[key] === entry && isCurrent())
    await entry.promise
    while (latestLoads[key] !== entry && latestLoads[key]) {
      const next = latestLoads[key]
      await next.promise
      if (latestLoads[key] === next) break
    }
  }

  const setTarget = (next) => {
    targetToken += 1
    target.value = next ? { ...next, token: targetToken } : null
  }

  const clearTarget = (token) => {
    if (token === undefined || target.value?.token === token) target.value = null
  }

  const replyPath = (rootId, replyId) => {
    if (!replyId) return []
    const parents = {}
    const walk = (parentId) => {
      for (const reply of repliesFor(parentId)) {
        parents[reply.id] = parentId
        walk(reply.id)
      }
    }
    walk(rootId)
    if (!parents[replyId]) return []
    const path = []
    let current = parents[replyId]
    while (current) {
      path.unshift(current)
      current = current === rootId ? null : parents[current]
    }
    return path
  }

  const showReveal = (scope, postId, replyId) => {
    const expandIds = replyPath(postId, replyId)
    const shownReplyId = expandIds.length ? replyId : null
    clearTimeout(highlightTimer)
    reveal.value = { scope, postId, replyId: shownReplyId, expandIds, highlighted: true }
    highlightTimer = setTimeout(() => {
      if (reveal.value) reveal.value = { ...reveal.value, highlighted: false }
    }, 5000)
    return shownReplyId
  }

  const finishExpand = (scope) => {
    if (reveal.value?.scope === scope) reveal.value = { ...reveal.value, expandIds: [] }
  }

  const clearReveal = (scope) => {
    if (scope && reveal.value?.scope !== scope) return
    clearTimeout(highlightTimer)
    reveal.value = null
  }

  const authStore = useAuthStore()
  const notificationStore = useNotificationStore()

  const assignmentKey = (kind, id) => `${kind}:${id}`

  const assignmentUnread = (kind, id) => unread.value.assignments[assignmentKey(kind, id)] || 0

  const repliesFor = (parentId) => repliesByParent.value[parentId] || []

  const descendantIds = (rootIds) => {
    const ids = []
    const walk = (parentId) => {
      for (const reply of repliesFor(parentId)) {
        ids.push(reply.id)
        walk(reply.id)
      }
    }
    for (const id of rootIds || []) walk(id)
    return ids
  }

  const loadDescendants = async (rootIds) => {
    const ids = [...new Set((rootIds || []).filter(Boolean))]
    if (!ids.length) return
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_feed_descendants', { p_root_ids: ids })
    if (!isCurrent()) return
    if (error) {
      console.error('Error loading feed replies:', error)
      return
    }
    const next = { ...repliesByParent.value }
    const clearWalk = (parentId) => {
      for (const reply of next[parentId] || []) clearWalk(reply.id)
      delete next[parentId]
    }
    for (const id of ids) clearWalk(id)
    for (const row of data || []) {
      if (!next[row.parent_id]) next[row.parent_id] = []
      next[row.parent_id].push(row)
    }
    repliesByParent.value = next
  }

  const loadedRootIds = () => {
    const ids = []
    for (const item of forYou.value) {
      if (item.item_kind === 'post') ids.push(item.item_id)
    }
    for (const list of [teamPosts.value, tournamentPosts.value, tournamentHomePosts.value, publicPosts.value, trainingPublicPosts.value, inquiries.value, promotions.value]) {
      for (const post of list) ids.push(post.id)
    }
    return ids
  }

  const pruneReplies = () => {
    const roots = new Set(loadedRootIds())
    const keep = new Set(roots)
    const walk = (parentId) => {
      for (const reply of repliesByParent.value[parentId] || []) {
        keep.add(reply.id)
        walk(reply.id)
      }
    }
    for (const id of roots) walk(id)
    const next = {}
    for (const [parentId, replies] of Object.entries(repliesByParent.value)) {
      if (keep.has(parentId)) next[parentId] = replies
    }
    repliesByParent.value = next
  }

  const sortHomePosts = (posts) => [...posts].sort((left, right) => {
    const delta = new Date(right.created_at) - new Date(left.created_at)
    if (delta) return delta
    return String(right.id).localeCompare(String(left.id))
  })

  const mergeHomePosts = (current, incoming) => {
    const byId = new Map(current.map(post => [post.id, post]))
    for (const post of incoming) byId.set(post.id, post)
    return sortHomePosts([...byId.values()])
  }

  const trimHomeWindow = (posts, keep) => {
    if (posts.length <= HOME_FEED_WINDOW) return { posts, trimmed: false }
    return {
      posts: keep === 'older' ? posts.slice(posts.length - HOME_FEED_WINDOW) : posts.slice(0, HOME_FEED_WINDOW),
      trimmed: true
    }
  }

  const homeFeedArgs = ({ limit, before, after, postIds } = {}) => {
    const args = {}
    if (limit != null) args.p_limit = limit
    if (before) {
      args.p_before_created_at = before.created_at
      args.p_before_id = before.id
    }
    if (after) {
      args.p_after_created_at = after.created_at
      args.p_after_id = after.id
    }
    if (postIds) args.p_post_ids = postIds
    return args
  }

  const newestFirst = (rows, ascending) => (ascending ? [...(rows || [])].reverse() : (rows || []))

  const forYouUnread = computed(() => unread.value.forYou || 0)

  const loadUnread = async () => {
    if (!authStore.user?.id) {
      unread.value = { forYou: 0, assignments: {} }
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_feed_unread_counts')
    if (!isCurrent()) return
    if (error) {
      console.error('Error loading feed unread counts:', error)
      return
    }
    const assignments = {}
    for (const row of data?.assignments || []) {
      assignments[assignmentKey(row.assignment_kind, row.assignment_id)] = Number(row.unread_count) || 0
    }
    unread.value = {
      forYou: Number(data?.for_you) || 0,
      assignments
    }
  }

  const markRead = async (itemKind, ids) => {
    const unique = [...new Set((ids || []).filter(Boolean))]
    if (!unique.length || !authStore.user?.id) return
    const isCurrent = startSessionCheck()
    const { error } = await supabase.rpc('mark_feed_items_read', {
      p_item_kind: itemKind,
      p_item_ids: unique
    })
    if (!isCurrent()) return
    if (error) console.error('Error marking feed items read:', error)
    else await loadUnread()
  }

  const forYouItemFromPost = (post) => ({
    item_kind: 'post',
    item_id: post.id,
    owner_kind: post.owner_kind,
    owner_id: post.owner_id,
    owner_name: post.owner_name,
    author_name: post.author_name,
    body: post.body,
    created_at: post.created_at,
    payload: { ...post, is_public: true }
  })

  const loadPinnedForYou = async () => {
    if (!pinnedForYou) return null
    const { kind, ownerId, postId } = pinnedForYou
    const request = kind === 'tournament'
      ? supabase.rpc('get_tournament_feed', { tournament_uuid: ownerId })
      : kind === 'training'
        ? supabase.rpc('get_training_home_feed', { p_training_id: ownerId, p_limit: 100 })
        : supabase.rpc('get_public_team_posts', { team_uuid: ownerId })
    const { data, error } = await request
    if (error) {
      console.error('Error loading Feed post:', error)
      return null
    }
    const post = (data || []).find(row => row.id === postId)
    return post?.is_public ? forYouItemFromPost(post) : null
  }

  const forYouKey = (item) => `${item.item_kind}:${item.item_id}`

  const sortForYou = (items) => [...items].sort((left, right) => {
    const delta = new Date(right.created_at) - new Date(left.created_at)
    if (delta) return delta
    return String(right.item_id).localeCompare(String(left.item_id))
  })

  const mergeForYou = (current, incoming) => {
    const byKey = new Map(current.map(item => [forYouKey(item), item]))
    for (const item of incoming) byKey.set(forYouKey(item), item)
    return sortForYou([...byKey.values()])
  }

  const trimForYouWindow = (items, keep) => {
    if (items.length <= HOME_FEED_WINDOW) return { items, trimmed: false }
    return {
      items: keep === 'older' ? items.slice(items.length - HOME_FEED_WINDOW) : items.slice(0, HOME_FEED_WINDOW),
      trimmed: true
    }
  }

  const publicForYouItems = (rows) => (rows || []).filter((item) => {
    if (item.item_kind === 'score' || item.item_kind === 'availability') return true
    if (item.item_kind !== 'post') return false
    return item.payload?.is_public === true
  })

  const forYouPageArgs = ({ limit, before, after } = {}) => {
    const args = {}
    if (limit != null) args.p_limit = limit
    if (before) {
      args.p_before_created_at = before.created_at
      args.p_before_id = before.item_id
    }
    if (after) {
      args.p_after_created_at = after.created_at
      args.p_after_id = after.item_id
    }
    return args
  }

  const withPinnedForYou = (items, pinned) => {
    if (!pinned || items.some(item => item.item_kind === 'post' && item.item_id === pinned.item_id)) return items
    const index = items.findIndex(item => new Date(item.created_at) < new Date(pinned.created_at))
    if (index === -1) return [...items, pinned]
    return [...items.slice(0, index), pinned, ...items.slice(index)]
  }

  const pinForYouPost = async (next) => {
    pinnedForYou = next
    if (!next || forYou.value.some(item => item.item_kind === 'post' && item.item_id === next.postId)) return
    const pinned = await loadPinnedForYou()
    if (!pinned || pinnedForYou !== next) return
    await loadDescendants([pinned.item_id])
    forYou.value = withPinnedForYou(forYou.value, pinned)
  }

  const loadForYou = async () => {
    if (!authStore.user?.id) {
      forYou.value = []
      forYouHasOlder.value = false
      forYouHasNewer.value = false
      return
    }
    await trackLoad('forYou', async (isLatest) => {
      loading.value = true
      const { data, error } = await supabase.rpc('get_for_you_feed', forYouPageArgs({ limit: HOME_FEED_PAGE_SIZE }))
      if (!isLatest()) return
      loading.value = false
      if (error) {
        console.error('Error loading Feed:', error)
        forYou.value = []
        forYouHasOlder.value = false
        forYouHasNewer.value = false
        return
      }
      const items = publicForYouItems(data)
      const needsPinned = pinnedForYou && !items.some(item => item.item_kind === 'post' && item.item_id === pinnedForYou.postId)
      const pinned = needsPinned ? await loadPinnedForYou() : null
      if (!isLatest()) return
      forYou.value = withPinnedForYou(items, pinned)
      forYouHasOlder.value = (data || []).length === HOME_FEED_PAGE_SIZE
      forYouHasNewer.value = false
      await loadDescendants(forYou.value.filter(item => item.item_kind === 'post').map(item => item.item_id))
      pruneReplies()
    })
  }

  const loadOlderForYou = async () => {
    if (!forYouHasOlder.value || forYouLoadingOlder.value) return
    const oldest = forYou.value[forYou.value.length - 1]
    if (!oldest) return
    forYouLoadingOlder.value = true
    const { data, error } = await supabase.rpc('get_for_you_feed', forYouPageArgs({ limit: HOME_FEED_PAGE_SIZE, before: oldest }))
    forYouLoadingOlder.value = false
    if (error) {
      console.error('Error loading older Feed items:', error)
      return
    }
    const incoming = publicForYouItems(data)
    const trimmed = trimForYouWindow(mergeForYou(forYou.value, incoming), 'older')
    forYou.value = trimmed.items
    forYouHasOlder.value = (data || []).length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) forYouHasNewer.value = true
    await loadDescendants(incoming.filter(item => item.item_kind === 'post').map(item => item.item_id))
    pruneReplies()
  }

  const refreshNewerForYou = async () => {
    if (forYouRefreshing.value) return
    const newest = forYou.value[0]
    forYouRefreshing.value = true
    if (!newest) {
      forYouRefreshing.value = false
      await loadForYou()
      return
    }
    const { data, error } = await supabase.rpc('get_for_you_feed', forYouPageArgs({ limit: HOME_FEED_PAGE_SIZE, after: newest }))
    forYouRefreshing.value = false
    if (error) {
      console.error('Error loading newer Feed items:', error)
      return
    }
    const incoming = [...publicForYouItems(data)].reverse()
    const trimmed = trimForYouWindow(mergeForYou(forYou.value, incoming), 'newer')
    forYou.value = trimmed.items
    forYouHasNewer.value = (data || []).length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) forYouHasOlder.value = true
    await loadDescendants(incoming.filter(item => item.item_kind === 'post').map(item => item.item_id))
    pruneReplies()
  }

  const loadPublicTrainingPosts = async (trainingId) => {
    if (!trainingId) {
      trainingPublicPosts.value = []
      return
    }
    const { data, error } = await supabase.rpc('get_training_home_feed', {
      p_training_id: trainingId,
      p_limit: 50
    })
    if (error) {
      console.error('Error loading training posts:', error)
      trainingPublicPosts.value = []
      return
    }
    trainingPublicPosts.value = (data || []).filter(post => post.is_public === true)
    await loadDescendants(trainingPublicPosts.value.map(post => post.id))
  }

  const clearTeamHomeFeed = () => {
    teamPosts.value = []
    teamFeedOwner.value = null
    teamFeedHasOlder.value = false
    teamFeedHasNewer.value = false
    teamFeedLoadingOlder.value = false
    teamFeedRefreshing.value = false
    pruneReplies()
  }

  const loadTeamFeed = async (teamId) => {
    if (!authStore.user?.id) return
    await trackLoad('team', async (isLatest) => {
      if (!teamId) {
        clearTeamHomeFeed()
        promotions.value = []
        return
      }
      if (teamFeedOwner.value !== teamId) {
        teamPosts.value = []
        teamFeedHasOlder.value = false
        teamFeedHasNewer.value = false
        pruneReplies()
      }
      const [{ data, error }, promo] = await Promise.all([
        supabase.rpc('get_team_feed', {
          team_uuid: teamId,
          ...homeFeedArgs({ limit: HOME_FEED_PAGE_SIZE })
        }),
        supabase.rpc('get_team_promotions', { team_uuid: teamId })
      ])
      if (!isLatest()) return
      teamFeedOwner.value = teamId
      if (error) {
        console.error('Error loading team feed:', error)
        teamPosts.value = []
        teamFeedHasOlder.value = false
      } else {
        teamPosts.value = data || []
        teamFeedHasOlder.value = (data || []).length === HOME_FEED_PAGE_SIZE
        teamFeedHasNewer.value = false
      }
      promotions.value = promo.error ? [] : (promo.data || [])
      await loadDescendants(teamPosts.value.map(post => post.id))
      pruneReplies()
    })
  }

  const syncTeamFeed = async (teamId) => {
    if (!teamId || teamFeedOwner.value !== teamId || !teamPosts.value.length) {
      await loadTeamFeed(teamId)
      return
    }
    const ids = teamPosts.value.map(post => post.id)
    const { data, error } = await supabase.rpc('get_team_feed', {
      team_uuid: teamId,
      ...homeFeedArgs({ postIds: ids })
    })
    if (teamFeedOwner.value !== teamId) return
    if (error) {
      console.error('Error refreshing team feed posts:', error)
      return
    }
    const kept = new Set((data || []).map(post => post.id))
    teamPosts.value = sortHomePosts((data || []).filter(post => kept.has(post.id)))
    await loadDescendants(teamPosts.value.map(post => post.id))
    pruneReplies()
  }

  const loadOlderTeamFeed = async (teamId) => {
    if (!teamId || teamFeedOwner.value !== teamId || !teamFeedHasOlder.value || teamFeedLoadingOlder.value) return
    const oldest = teamPosts.value[teamPosts.value.length - 1]
    if (!oldest) return
    teamFeedLoadingOlder.value = true
    const { data, error } = await supabase.rpc('get_team_feed', {
      team_uuid: teamId,
      ...homeFeedArgs({ limit: HOME_FEED_PAGE_SIZE, before: oldest })
    })
    teamFeedLoadingOlder.value = false
    if (teamFeedOwner.value !== teamId) return
    if (error) {
      console.error('Error loading older team posts:', error)
      return
    }
    const incoming = data || []
    const merged = mergeHomePosts(teamPosts.value, incoming)
    const trimmed = trimHomeWindow(merged, 'older')
    teamPosts.value = trimmed.posts
    teamFeedHasOlder.value = incoming.length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) teamFeedHasNewer.value = true
    await loadDescendants(incoming.map(post => post.id))
    pruneReplies()
  }

  const refreshNewerTeamFeed = async (teamId) => {
    if (!teamId) return
    if (teamFeedOwner.value !== teamId || !teamPosts.value.length) {
      await loadTeamFeed(teamId)
      return
    }
    const newest = teamPosts.value[0]
    teamFeedRefreshing.value = true
    const { data, error } = await supabase.rpc('get_team_feed', {
      team_uuid: teamId,
      ...homeFeedArgs({ limit: HOME_FEED_PAGE_SIZE, after: newest })
    })
    teamFeedRefreshing.value = false
    if (teamFeedOwner.value !== teamId) return
    if (error) {
      console.error('Error loading newer team posts:', error)
      return
    }
    const incoming = newestFirst(data, true)
    const merged = mergeHomePosts(teamPosts.value, incoming)
    const trimmed = trimHomeWindow(merged, 'newer')
    teamPosts.value = trimmed.posts
    teamFeedHasNewer.value = incoming.length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) teamFeedHasOlder.value = true
    await loadDescendants(incoming.map(post => post.id))
    pruneReplies()
  }

  const ensureTeamHomePost = async (teamId, postId) => {
    if (!teamId || !postId) return false
    if (teamFeedOwner.value === teamId && teamPosts.value.some(post => post.id === postId)) return true
    const { data, error } = await supabase.rpc('get_team_feed', {
      team_uuid: teamId,
      ...homeFeedArgs({ postIds: [postId] })
    })
    const post = data?.[0]
    if (error || !post || teamFeedOwner.value !== teamId) return false
    const merged = mergeHomePosts(teamPosts.value, [post])
    teamPosts.value = merged.length > HOME_FEED_WINDOW && !merged.slice(0, HOME_FEED_WINDOW).some(item => item.id === postId)
      ? sortHomePosts([...merged.slice(0, HOME_FEED_WINDOW - 1), post])
      : merged.slice(0, Math.max(HOME_FEED_WINDOW, merged.length))
    if (teamPosts.value.length > HOME_FEED_WINDOW) teamFeedHasOlder.value = true
    await loadDescendants([postId])
    pruneReplies()
    return teamPosts.value.some(item => item.id === postId)
  }

  const loadPublicPosts = async (teamId) => {
    if (!teamId) {
      publicPosts.value = []
      return
    }
    const isCurrent = startSessionCheck()
    const { data, error } = await supabase.rpc('get_public_team_posts', { team_uuid: teamId })
    if (!isCurrent()) return
    if (error) {
      console.error('Error loading public posts:', error)
      publicPosts.value = []
      return
    }
    publicPosts.value = data || []
    await loadDescendants(publicPosts.value.map(post => post.id))
  }

  const loadTournamentFeed = async (tournamentId) => {
    if (!authStore.user?.id) return
    await trackLoad('tournament', async (isLatest) => {
      if (!tournamentId) {
        tournamentPosts.value = []
        pruneReplies()
        return
      }
      if (tournamentPosts.value.some(post => post.owner_id !== tournamentId)) {
        tournamentPosts.value = []
        pruneReplies()
      }
      const { data, error } = await supabase.rpc('get_tournament_feed', { tournament_uuid: tournamentId })
      if (!isLatest()) return
      if (error) {
        console.error('Error loading tournament feed:', error)
        tournamentPosts.value = []
        return
      }
      tournamentPosts.value = data || []
      await loadDescendants(tournamentPosts.value.map(post => post.id))
      pruneReplies()
    })
  }

  const tournamentHomeArgs = (tournamentId, page) => {
    const { scope, teamId } = tournamentHomeFilter.value
    const args = { tournament_uuid: tournamentId, ...homeFeedArgs(page), p_scope: scope }
    if (teamId) args.p_team_id = teamId
    return args
  }

  const setTournamentHomeFilter = async (tournamentId, filter) => {
    tournamentHomeFilter.value = { scope: filter?.scope || 'all', teamId: filter?.teamId || null }
    tournamentHomePosts.value = []
    tournamentHomeHasOlder.value = false
    tournamentHomeHasNewer.value = false
    await loadTournamentHomeFeed(tournamentId)
  }

  const clearTournamentHomeFeed = () => {
    tournamentHomeFilter.value = { scope: 'all', teamId: null }
    tournamentHomePosts.value = []
    tournamentHomeOwner.value = null
    tournamentHomeHasOlder.value = false
    tournamentHomeHasNewer.value = false
    tournamentHomeLoadingOlder.value = false
    tournamentHomeRefreshing.value = false
    pruneReplies()
  }

  const loadTournamentHomeFeed = async (tournamentId) => {
    if (!authStore.user?.id) return
    await trackLoad('tournamentHome', async (isLatest) => {
      if (!tournamentId) {
        clearTournamentHomeFeed()
        return
      }
      if (tournamentHomeOwner.value !== tournamentId) {
        tournamentHomePosts.value = []
        tournamentHomeHasOlder.value = false
        tournamentHomeHasNewer.value = false
        pruneReplies()
      }
      const { data, error } = await supabase.rpc('get_tournament_home_feed', tournamentHomeArgs(tournamentId, { limit: HOME_FEED_PAGE_SIZE }))
      if (!isLatest()) return
      tournamentHomeOwner.value = tournamentId
      if (error) {
        console.error('Error loading tournament home feed:', error)
        tournamentHomePosts.value = []
        tournamentHomeHasOlder.value = false
        return
      }
      tournamentHomePosts.value = data || []
      tournamentHomeHasOlder.value = (data || []).length === HOME_FEED_PAGE_SIZE
      tournamentHomeHasNewer.value = false
      await loadDescendants(tournamentHomePosts.value.map(post => post.id))
      pruneReplies()
    })
  }

  const syncTournamentHomeFeed = async (tournamentId) => {
    if (!tournamentId || tournamentHomeOwner.value !== tournamentId || !tournamentHomePosts.value.length) {
      await loadTournamentHomeFeed(tournamentId)
      return
    }
    const ids = tournamentHomePosts.value.map(post => post.id)
    const filter = tournamentHomeFilter.value
    const { data, error } = await supabase.rpc('get_tournament_home_feed', tournamentHomeArgs(tournamentId, { postIds: ids }))
    if (tournamentHomeOwner.value !== tournamentId || filter !== tournamentHomeFilter.value) return
    if (error) {
      console.error('Error refreshing tournament home posts:', error)
      return
    }
    tournamentHomePosts.value = sortHomePosts(data || [])
    await loadDescendants(tournamentHomePosts.value.map(post => post.id))
    pruneReplies()
  }

  const loadOlderTournamentHomeFeed = async (tournamentId) => {
    if (!tournamentId || tournamentHomeOwner.value !== tournamentId || !tournamentHomeHasOlder.value || tournamentHomeLoadingOlder.value) return
    const oldest = tournamentHomePosts.value[tournamentHomePosts.value.length - 1]
    if (!oldest) return
    const filter = tournamentHomeFilter.value
    tournamentHomeLoadingOlder.value = true
    const { data, error } = await supabase.rpc('get_tournament_home_feed', tournamentHomeArgs(tournamentId, { limit: HOME_FEED_PAGE_SIZE, before: oldest }))
    tournamentHomeLoadingOlder.value = false
    if (tournamentHomeOwner.value !== tournamentId || filter !== tournamentHomeFilter.value) return
    if (error) {
      console.error('Error loading older tournament posts:', error)
      return
    }
    const incoming = data || []
    const merged = mergeHomePosts(tournamentHomePosts.value, incoming)
    const trimmed = trimHomeWindow(merged, 'older')
    tournamentHomePosts.value = trimmed.posts
    tournamentHomeHasOlder.value = incoming.length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) tournamentHomeHasNewer.value = true
    await loadDescendants(incoming.map(post => post.id))
    pruneReplies()
  }

  const refreshNewerTournamentHomeFeed = async (tournamentId) => {
    if (!tournamentId) return
    if (tournamentHomeOwner.value !== tournamentId || !tournamentHomePosts.value.length) {
      await loadTournamentHomeFeed(tournamentId)
      return
    }
    const newest = tournamentHomePosts.value[0]
    const filter = tournamentHomeFilter.value
    tournamentHomeRefreshing.value = true
    const { data, error } = await supabase.rpc('get_tournament_home_feed', tournamentHomeArgs(tournamentId, { limit: HOME_FEED_PAGE_SIZE, after: newest }))
    tournamentHomeRefreshing.value = false
    if (tournamentHomeOwner.value !== tournamentId || filter !== tournamentHomeFilter.value) return
    if (error) {
      console.error('Error loading newer tournament posts:', error)
      return
    }
    const incoming = newestFirst(data, true)
    const merged = mergeHomePosts(tournamentHomePosts.value, incoming)
    const trimmed = trimHomeWindow(merged, 'newer')
    tournamentHomePosts.value = trimmed.posts
    tournamentHomeHasNewer.value = incoming.length === HOME_FEED_PAGE_SIZE
    if (trimmed.trimmed) tournamentHomeHasOlder.value = true
    await loadDescendants(incoming.map(post => post.id))
    pruneReplies()
  }

  const ensureTournamentHomePost = async (tournamentId, postId) => {
    if (!tournamentId || !postId) return false
    if (tournamentHomeOwner.value === tournamentId && tournamentHomePosts.value.some(post => post.id === postId)) return true
    const { data, error } = await supabase.rpc('get_tournament_home_feed', {
      tournament_uuid: tournamentId,
      ...homeFeedArgs({ postIds: [postId] }),
      p_scope: 'all'
    })
    const post = data?.[0]
    if (error || !post || tournamentHomeOwner.value !== tournamentId) return false
    const filter = tournamentHomeFilter.value
    if (filter.scope !== 'all' || filter.teamId) {
      await setTournamentHomeFilter(tournamentId, { scope: 'all' })
      if (tournamentHomePosts.value.some(item => item.id === postId)) return true
    }
    const merged = mergeHomePosts(tournamentHomePosts.value, [post])
    tournamentHomePosts.value = merged.length > HOME_FEED_WINDOW && !merged.slice(0, HOME_FEED_WINDOW).some(item => item.id === postId)
      ? sortHomePosts([...merged.slice(0, HOME_FEED_WINDOW - 1), post])
      : merged.slice(0, Math.max(HOME_FEED_WINDOW, merged.length))
    if (tournamentHomePosts.value.length > HOME_FEED_WINDOW) tournamentHomeHasOlder.value = true
    await loadDescendants([postId])
    pruneReplies()
    return tournamentHomePosts.value.some(item => item.id === postId)
  }

  const loadInquiries = async (kind, id) => {
    if (!authStore.user?.id) return
    await trackLoad('inquiries', async (isLatest) => {
      if (!kind || !id) {
        inquiries.value = []
        return
      }
      const { data, error } = await supabase.rpc('get_assignment_inquiries', {
        p_owner_kind: kind,
        p_owner_id: id
      })
      if (!isLatest()) return
      if (error) {
        console.error('Error loading inquiries:', error)
        inquiries.value = []
        return
      }
      inquiries.value = data || []
      await loadDescendants(inquiries.value.map(post => post.id))
    })
  }

  const createTeamPost = async (teamId, payload) => {
    const { data, error } = await supabase.rpc('create_team_feed_post', {
      team_uuid: teamId,
      post_body: payload.body,
      want_players: payload.players,
      want_guardians: payload.guardians,
      want_staff: payload.staff,
      want_public: payload.public
    })
    if (error) {
      notificationStore.error('Could not post', error.message)
      return { error }
    }
    await loadTeamFeed(teamId)
    await loadUnread()
    return { data, error: null }
  }

  const createTournamentPost = async (tournamentId, body) => {
    const { data, error } = await supabase.rpc('create_tournament_feed_post', {
      tournament_uuid: tournamentId,
      post_body: body
    })
    if (error) {
      notificationStore.error('Could not post', error.message)
      return { error }
    }
    await loadTournamentHomeFeed(tournamentId)
    if (tournamentPosts.value.some(post => post.owner_id === tournamentId)) {
      await loadTournamentFeed(tournamentId)
    }
    await loadUnread()
    return { data, error: null }
  }

  const createTournamentPrivatePost = async (tournamentId, body, { teamIds = null, asTeamId = null } = {}) => {
    const { data, error } = await supabase.rpc('create_tournament_private_post', {
      tournament_uuid: tournamentId,
      post_body: body,
      p_team_ids: asTeamId ? null : teamIds,
      p_as_team_id: asTeamId
    })
    if (error) {
      notificationStore.error('Could not post', error.message)
      return { error }
    }
    await loadTournamentHomeFeed(tournamentId)
    await loadUnread()
    return { data, error: null }
  }

  const createInquiry = async (payload) => {
    const { data, error } = await supabase.rpc('create_inquiry_post', {
      target_kind: payload.targetKind,
      target_id: payload.targetId,
      from_kind: payload.fromKind,
      from_id: payload.fromId,
      post_body: payload.body
    })
    if (error) {
      notificationStore.error('Could not post to staff', error.message)
      return { error }
    }
    notificationStore.success('Posted to staff', 'The other staff can read this inquiry.')
    return { data, error: null }
  }

  const requestPromotion = async (postId, teamId) => {
    const { error } = await supabase.rpc('request_feed_promotion', { post_uuid: postId })
    if (error) {
      notificationStore.error('Could not request promotion', error.message)
      return { error }
    }
    await loadTeamFeed(teamId)
    await loadUnread()
    return { error: null }
  }

  const reviewPromotion = async (postId, teamId, approve) => {
    const { error } = await supabase.rpc('review_feed_promotion', { post_uuid: postId, approve })
    if (error) {
      notificationStore.error('Could not review promotion', error.message)
      return { error }
    }
    await loadTeamFeed(teamId)
    await loadUnread()
    return { error: null }
  }

  const unpublishPost = async (postId, teamId) => {
    const { error } = await supabase.rpc('unpublish_feed_post', { post_uuid: postId })
    if (error) {
      notificationStore.error('Could not unpublish', error.message)
      return { error }
    }
    await loadTeamFeed(teamId)
    await loadForYou()
    return { error: null }
  }

  const deletePost = async (postId, reload) => {
    const { error } = await supabase.rpc('delete_feed_post', { post_uuid: postId })
    if (error) {
      notificationStore.error('Could not delete post', error.message)
      return { error }
    }
    if (reload) await reload()
    await loadUnread()
    return { error: null }
  }

  const createReply = async (parentId, body) => {
    const { data, error } = await supabase.rpc('create_feed_reply', {
      p_parent_id: parentId,
      post_body: body
    })
    if (error) {
      notificationStore.error('Could not reply', error.message)
      return { error }
    }
    await loadUnread()
    return { data, error: null }
  }

  const toggleReaction = async (postId, emoji) => {
    const { data, error } = await supabase.rpc('toggle_feed_reaction', {
      p_post_id: postId,
      p_emoji: emoji
    })
    if (error) {
      notificationStore.error('Could not react', error.message)
      return { error }
    }
    return { data, error: null }
  }

  const updatePost = async (postId, payload, reload) => {
    const { error } = await supabase.rpc('update_feed_post', {
      post_uuid: postId,
      post_body: payload.body,
      want_players: payload.players,
      want_guardians: payload.guardians,
      want_staff: payload.staff
    })
    if (error) {
      notificationStore.error('Could not edit post', error.message)
      return { error }
    }
    if (reload) await reload()
    return { error: null }
  }

  const clearPrivate = () => {
    forYou.value = []
    forYouHasOlder.value = false
    forYouHasNewer.value = false
    clearTeamHomeFeed()
    clearTournamentHomeFeed()
    tournamentPosts.value = []
    trainingPublicPosts.value = []
    inquiries.value = []
    promotions.value = []
    unread.value = { forYou: 0, assignments: {} }
    loading.value = false
    target.value = null
    pinnedForYou = null
    pruneReplies()
  }

  const clear = () => {
    for (const key of Object.keys(latestLoads)) delete latestLoads[key]
    loading.value = false
    teamFeedLoadingOlder.value = false
    teamFeedRefreshing.value = false
    tournamentHomeLoadingOlder.value = false
    tournamentHomeRefreshing.value = false
    forYou.value = []
    forYouHasOlder.value = false
    forYouHasNewer.value = false
    forYouLoadingOlder.value = false
    forYouRefreshing.value = false
    teamPosts.value = []
    tournamentPosts.value = []
    tournamentHomePosts.value = []
    publicPosts.value = []
    trainingPublicPosts.value = []
    inquiries.value = []
    promotions.value = []
    repliesByParent.value = {}
    teamFeedOwner.value = null
    teamFeedHasOlder.value = false
    teamFeedHasNewer.value = false
    tournamentHomeOwner.value = null
    tournamentHomeFilter.value = { scope: 'all', teamId: null }
    tournamentHomeHasOlder.value = false
    tournamentHomeHasNewer.value = false
    unread.value = { forYou: 0, assignments: {} }
    target.value = null
    pinnedForYou = null
    clearReveal()
  }

  return {
    forYou,
    forYouHasOlder,
    forYouHasNewer,
    forYouLoadingOlder,
    forYouRefreshing,
    teamPosts,
    tournamentPosts,
    tournamentHomePosts,
    teamFeedOwner,
    teamFeedHasOlder,
    teamFeedHasNewer,
    teamFeedLoadingOlder,
    teamFeedRefreshing,
    tournamentHomeOwner,
    tournamentHomeHasOlder,
    tournamentHomeHasNewer,
    tournamentHomeLoadingOlder,
    tournamentHomeRefreshing,
    tournamentHomeFilter,
    setTournamentHomeFilter,
    publicPosts,
    trainingPublicPosts,
    inquiries,
    promotions,
    repliesByParent,
    unread,
    loading,
    target,
    reveal,
    setTarget,
    clearTarget,
    showReveal,
    finishExpand,
    clearReveal,
    pinForYouPost,
    forYouUnread,
    assignmentUnread,
    repliesFor,
    descendantIds,
    loadDescendants,
    loadUnread,
    markRead,
    loadForYou,
    loadOlderForYou,
    refreshNewerForYou,
    loadPublicTrainingPosts,
    loadTeamFeed,
    syncTeamFeed,
    loadOlderTeamFeed,
    refreshNewerTeamFeed,
    ensureTeamHomePost,
    clearTeamHomeFeed,
    loadPublicPosts,
    loadTournamentFeed,
    loadTournamentHomeFeed,
    syncTournamentHomeFeed,
    loadOlderTournamentHomeFeed,
    refreshNewerTournamentHomeFeed,
    ensureTournamentHomePost,
    clearTournamentHomeFeed,
    loadInquiries,
    createTeamPost,
    createTournamentPost,
    createTournamentPrivatePost,
    createInquiry,
    createReply,
    toggleReaction,
    requestPromotion,
    reviewPromotion,
    unpublishPost,
    deletePost,
    updatePost,
    clearPrivate,
    clear
  }
})
