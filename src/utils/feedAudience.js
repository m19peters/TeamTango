export const audienceShade = (post) => {
  if (!post || post.is_public) return 0
  const players = Boolean(post.audience_players)
  const guardians = Boolean(post.audience_guardians)
  const staff = Boolean(post.audience_staff)
  if (players && !guardians && !staff) return 4
  if (players) return 3
  if (guardians && staff) return 2
  if (guardians || staff) return 1
  return 1
}

export const audienceShadeClass = (post) => {
  const shade = audienceShade(post)
  return [
    'feed-shade-0 bg-white dark:bg-slate-800',
    'feed-shade-1 bg-slate-50 dark:bg-slate-800/95',
    'feed-shade-2 bg-slate-100/80 dark:bg-slate-700/40',
    'feed-shade-3 bg-slate-100 dark:bg-slate-700/55',
    'feed-shade-4 bg-slate-200/80 dark:bg-slate-700/75'
  ][shade]
}
