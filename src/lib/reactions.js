/** Adds the props and callout counts a trade card shows. Needs reactions(type, user_id). */
export function withReactionCounts(entry, userId) {
  const reactions = entry.reactions || []
  return {
    ...entry,
    props_count: reactions.filter(r => r.type === 'props').length,
    callout_count: reactions.filter(r => r.type === 'callout').length,
    user_reaction: reactions.find(r => r.user_id === userId)?.type || null,
  }
}
