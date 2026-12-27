import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { supabase } from '../config/supabase.js'
import { useAuthStore } from './auth.js'
import { useNotificationStore } from './notifications.js'

export const useFeedStore = defineStore('feeds', () => {
  const forYou = ref([])
  const teamPosts = ref([])
  const tournamentPosts = ref([])
  const publicPosts = ref([])
  const inquiries = ref([])
  const promotions = ref([])
  const repliesByParent = ref({})
  const unread = ref({ forYou: 0, assignments: {} })
  const loading = ref(false)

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
    const { data, error } = await supabase.rpc('get_feed_descendants', { p_root_ids: ids })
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

  const forYouUnread = computed(() => unread.value.forYou || 0)

  const loadUnread = async () => {
    if (!authStore.user?.id) {
      unread.value = { forYou: 0, assignments: {} }
      return
    }
    const { data, error } = await supabase.rpc('get_feed_unread_counts')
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
    if (!unique.length) return
    const { error } = await supabase.rpc('mark_feed_items_read', {
      p_item_kind: itemKind,
      p_item_ids: unique
    })
    if (error) console.error('Error marking feed items read:', error)
    else await loadUnread()
  }

  const loadForYou = async () => {
    if (!authStore.user?.id) {
      forYou.value = []
      return
    }
    loading.value = true
    const { data, error } = await supabase.rpc('get_for_you_feed')
    loading.value = false
    if (error) {
      console.error('Error loading Feed:', error)
      forYou.value = []
      return
    }
    forYou.value = (data || []).filter((item) => {
      if (item.item_kind === 'score' || item.item_kind === 'availability') return true
      if (item.item_kind !== 'post') return false
      return item.payload?.is_public === true
    })
    await loadDescendants(forYou.value.filter(item => item.item_kind === 'post').map(item => item.item_id))
  }

  const loadTeamFeed = async (teamId) => {
    if (!teamId) {
      teamPosts.value = []
      promotions.value = []
      return
    }
    const [{ data, error }, promo] = await Promise.all([
      supabase.rpc('get_team_feed', { team_uuid: teamId }),
      supabase.rpc('get_team_promotions', { team_uuid: teamId })
    ])
    if (error) {
      console.error('Error loading team feed:', error)
      teamPosts.value = []
    } else {
      teamPosts.value = data || []
    }
    promotions.value = promo.error ? [] : (promo.data || [])
    await loadDescendants(teamPosts.value.map(post => post.id))
  }

  const loadPublicPosts = async (teamId) => {
    if (!teamId) {
      publicPosts.value = []
      return
    }
    const { data, error } = await supabase.rpc('get_public_team_posts', { team_uuid: teamId })
    if (error) {
      console.error('Error loading public posts:', error)
      publicPosts.value = []
      return
    }
    publicPosts.value = data || []
    await loadDescendants(publicPosts.value.map(post => post.id))
  }

  const loadTournamentFeed = async (tournamentId) => {
    if (!tournamentId) {
      tournamentPosts.value = []
      return
    }
    const { data, error } = await supabase.rpc('get_tournament_feed', { tournament_uuid: tournamentId })
    if (error) {
      console.error('Error loading tournament feed:', error)
      tournamentPosts.value = []
      return
    }
    tournamentPosts.value = data || []
    await loadDescendants(tournamentPosts.value.map(post => post.id))
  }

  const loadInquiries = async (kind, id) => {
    if (!kind || !id) {
      inquiries.value = []
      return
    }
    const { data, error } = await supabase.rpc('get_assignment_inquiries', {
      p_owner_kind: kind,
      p_owner_id: id
    })
    if (error) {
      console.error('Error loading inquiries:', error)
      inquiries.value = []
      return
    }
    inquiries.value = data || []
    await loadDescendants(inquiries.value.map(post => post.id))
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
    await loadTournamentFeed(tournamentId)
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

  const clear = () => {
    forYou.value = []
    teamPosts.value = []
    tournamentPosts.value = []
    publicPosts.value = []
    inquiries.value = []
    promotions.value = []
    repliesByParent.value = {}
    unread.value = { forYou: 0, assignments: {} }
  }

  return {
    forYou,
    teamPosts,
    tournamentPosts,
    publicPosts,
    inquiries,
    promotions,
    repliesByParent,
    unread,
    loading,
    forYouUnread,
    assignmentUnread,
    repliesFor,
    descendantIds,
    loadDescendants,
    loadUnread,
    markRead,
    loadForYou,
    loadTeamFeed,
    loadPublicPosts,
    loadTournamentFeed,
    loadInquiries,
    createTeamPost,
    createTournamentPost,
    createInquiry,
    createReply,
    toggleReaction,
    requestPromotion,
    reviewPromotion,
    unpublishPost,
    deletePost,
    updatePost,
    clear
  }
})
