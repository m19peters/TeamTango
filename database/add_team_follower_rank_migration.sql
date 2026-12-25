-- Store each team's follower count and follower rank so Rankings can read an ordered pool.
-- Follows stay the source of the count. Likes are not used.
-- Safe to re-run.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS follower_count INTEGER NOT NULL DEFAULT 0;

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS follower_rank INTEGER;

CREATE OR REPLACE FUNCTION public.refresh_team_follower_ranks(p_sport_id UUID, p_age_group TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_sport_id IS NULL OR p_age_group IS NULL OR p_age_group = '' THEN
    RETURN;
  END IF;

  UPDATE public.teams
  SET follower_rank = NULL
  WHERE sport_id = p_sport_id
    AND age_group = p_age_group
    AND (active IS DISTINCT FROM TRUE OR status IS DISTINCT FROM 'Active')
    AND follower_rank IS NOT NULL;

  WITH ranked AS (
    SELECT
      id,
      ROW_NUMBER() OVER (
        ORDER BY follower_count DESC, name ASC, id ASC
      ) AS next_rank
    FROM public.teams
    WHERE sport_id = p_sport_id
      AND age_group = p_age_group
      AND active = TRUE
      AND status = 'Active'
  )
  UPDATE public.teams AS teams
  SET follower_rank = ranked.next_rank
  FROM ranked
  WHERE teams.id = ranked.id
    AND teams.follower_rank IS DISTINCT FROM ranked.next_rank;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_all_team_follower_ranks()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  pool RECORD;
BEGIN
  UPDATE public.teams
  SET follower_rank = NULL
  WHERE follower_rank IS NOT NULL
    AND (
      active IS DISTINCT FROM TRUE
      OR status IS DISTINCT FROM 'Active'
      OR sport_id IS NULL
      OR age_group IS NULL
      OR age_group = ''
    );

  FOR pool IN
    SELECT DISTINCT sport_id, age_group
    FROM public.teams
    WHERE sport_id IS NOT NULL
      AND age_group IS NOT NULL
      AND age_group <> ''
  LOOP
    PERFORM public.refresh_team_follower_ranks(pool.sport_id, pool.age_group);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.target_kind = 'team' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = OLD.target_id
    )
    WHERE id = OLD.target_id;

    SELECT sport_id, age_group INTO team_row
    FROM public.teams
    WHERE id = OLD.target_id;

    IF FOUND THEN
      PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.target_kind = 'team' THEN
    IF TG_OP = 'INSERT'
       OR OLD.target_kind IS DISTINCT FROM NEW.target_kind
       OR OLD.target_id IS DISTINCT FROM NEW.target_id THEN
      UPDATE public.teams
      SET follower_count = (
        SELECT COUNT(*)::INTEGER
        FROM public.follows
        WHERE target_kind = 'team'
          AND target_id = NEW.target_id
      )
      WHERE id = NEW.target_id;

      SELECT sport_id, age_group INTO team_row
      FROM public.teams
      WHERE id = NEW.target_id;

      IF FOUND THEN
        PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
      END IF;
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_rank_pool()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = NEW.id
    )
    WHERE id = NEW.id;
    PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group);
    RETURN NEW;
  END IF;

  IF OLD.sport_id IS DISTINCT FROM NEW.sport_id
     OR OLD.age_group IS DISTINCT FROM NEW.age_group
     OR OLD.name IS DISTINCT FROM NEW.name
     OR OLD.status IS DISTINCT FROM NEW.status
     OR OLD.active IS DISTINCT FROM NEW.active THEN
    PERFORM public.refresh_team_follower_ranks(OLD.sport_id, OLD.age_group);
    IF NEW.sport_id IS DISTINCT FROM OLD.sport_id
       OR NEW.age_group IS DISTINCT FROM OLD.age_group THEN
      PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group);
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS follows_sync_team_follower_count ON public.follows;
CREATE TRIGGER follows_sync_team_follower_count
AFTER INSERT OR UPDATE OR DELETE ON public.follows
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_follower_count();

DROP TRIGGER IF EXISTS teams_sync_follower_rank_pool ON public.teams;
CREATE TRIGGER teams_sync_follower_rank_pool
AFTER INSERT OR UPDATE OF name, sport_id, age_group, status, active ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_follower_rank_pool();

UPDATE public.teams AS teams
SET follower_count = counts.follower_count
FROM (
  SELECT teams.id, COUNT(follows.id)::INTEGER AS follower_count
  FROM public.teams
  LEFT JOIN public.follows
    ON follows.target_kind = 'team'
   AND follows.target_id = teams.id
  GROUP BY teams.id
) AS counts
WHERE teams.id = counts.id
  AND teams.follower_count IS DISTINCT FROM counts.follower_count;

SELECT public.refresh_all_team_follower_ranks();

CREATE INDEX IF NOT EXISTS idx_teams_follower_rank
  ON public.teams (sport_id, age_group, follower_rank)
  WHERE active = TRUE AND status = 'Active';

CREATE INDEX IF NOT EXISTS idx_teams_follower_count
  ON public.teams (sport_id, follower_count DESC, name)
  WHERE active = TRUE AND status = 'Active';

GRANT SELECT (follower_count, follower_rank) ON public.teams TO anon, authenticated;

REVOKE ALL ON FUNCTION public.refresh_team_follower_ranks(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.refresh_all_team_follower_ranks() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_team_follower_count() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_team_follower_rank_pool() FROM PUBLIC, anon, authenticated;

-- Team follower totals come from the stored count. Tournament totals still count follows.
CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id,
         CASE
           WHEN p_kind = 'team' THEN COALESCE(teams.follower_count, 0)::BIGINT
           ELSE COUNT(follows.id)
         END AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.teams
    ON p_kind = 'team'
   AND teams.id = ids.id
  LEFT JOIN public.follows
    ON p_kind = 'tournament'
   AND follows.target_kind = 'tournament'
   AND follows.target_id = ids.id
  WHERE p_kind IN ('team', 'tournament')
  GROUP BY ids.id, teams.follower_count;
$$;

REVOKE ALL ON FUNCTION public.follow_counts(TEXT, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.follow_counts(TEXT, UUID[]) TO anon, authenticated;

ALTER TABLE public.teams REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'teams'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.teams;
  END IF;
END;
$$;
