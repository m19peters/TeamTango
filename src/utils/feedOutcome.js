export const isOutcomePost = (post) => Boolean(post?.team_game_id)

export const outcomePostTitle = (post, fallback = '') => {
  if (isOutcomePost(post)) return post.owner_name || fallback || post.author_name || ''
  return fallback || post?.author_name || ''
}

export const outcomePostSubtitle = (post, fallback = '') => {
  if (isOutcomePost(post)) return 'Public'
  return fallback
}
