-- Public follower counts. Returns totals only, not who follows.
-- Safe to re-run.

CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id, COUNT(follows.id) AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.follows
    ON follows.target_kind = p_kind
   AND follows.target_id = ids.id
  WHERE p_kind IN ('team', 'tournament')
  GROUP BY ids.id;
$$;

REVOKE ALL ON FUNCTION public.follow_counts(TEXT, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.follow_counts(TEXT, UUID[]) TO anon, authenticated;
