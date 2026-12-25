-- Follow notifications use a display name, and staff can open a read-only follower summary.
-- Safe to re-run.

CREATE OR REPLACE FUNCTION public.notify_follow_created()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  follower_name TEXT;
  target_name TEXT;
BEGIN
  follower_name := COALESCE(public.user_display_name(NEW.user_id), 'TeamTango user');

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'team', 'target_id', NEW.target_id)
    FROM public.team_staff staff
    WHERE staff.team_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSE
    SELECT name INTO target_name FROM public.tournaments WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your tournament'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'tournament', 'target_id', NEW.target_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

UPDATE public.notifications n
SET title = COALESCE(public.user_display_name((n.payload ->> 'follower_id')::uuid), 'TeamTango user')
  || ' followed '
  || COALESCE(
    CASE
      WHEN n.payload ->> 'target_kind' = 'tournament' THEN (SELECT name FROM public.tournaments WHERE id = (n.payload ->> 'target_id')::uuid)
      ELSE (SELECT name FROM public.teams WHERE id = (n.payload ->> 'target_id')::uuid)
    END,
    'your team'
  ),
  body = 'Open to see this follower.'
WHERE n.kind = 'follow'
  AND n.payload ? 'follower_id';

CREATE OR REPLACE FUNCTION public.get_follower_summary(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  summary JSONB;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION 'Sign in to view this follower.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.notifications
    WHERE user_id = auth.uid()
      AND kind = 'follow'
      AND payload ->> 'follower_id' = p_user_id::text
  ) THEN
    RAISE EXCEPTION 'You can only view followers from your notifications.';
  END IF;

  SELECT jsonb_build_object(
    'display_name', COALESCE(public.user_display_name(p_user_id), 'TeamTango user'),
    'assignments', COALESCE((
      SELECT jsonb_agg(item ORDER BY item ->> 'name')
      FROM (
        SELECT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', ts.role,
          'season', t.season,
          'season_year', t.season_year
        ) AS item
        FROM public.team_staff ts
        JOIN public.teams t ON t.id = ts.team_id
        WHERE ts.user_id = p_user_id

        UNION ALL

        SELECT jsonb_build_object(
          'kind', 'tournament',
          'name', tn.name,
          'role', tns.role,
          'season', NULL,
          'season_year', NULL
        )
        FROM public.tournament_staff tns
        JOIN public.tournaments tn ON tn.id = tns.tournament_id
        WHERE tns.user_id = p_user_id

        UNION ALL

        SELECT DISTINCT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END,
          'season', t.season,
          'season_year', t.season_year
        )
        FROM public.player_users pu
        JOIN public.team_roster tr ON tr.player_id = pu.player_id
        JOIN public.teams t ON t.id = tr.team_id
        WHERE pu.user_id = p_user_id
          AND NOT EXISTS (
            SELECT 1 FROM public.team_staff ts
            WHERE ts.team_id = tr.team_id AND ts.user_id = p_user_id
          )
      ) assignments
    ), '[]'::jsonb)
  )
  INTO summary;

  RETURN summary;
END;
$$;

REVOKE ALL ON FUNCTION public.get_follower_summary(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_follower_summary(UUID) TO authenticated;
