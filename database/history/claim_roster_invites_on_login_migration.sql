-- Let a signed-in player or guardian claim roster invites sent to their email.
-- Safe to re-run. Does not change existing roster rows.

CREATE OR REPLACE FUNCTION public.claim_pending_player_invites()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  actor_email TEXT;
  invite_row public.player_invites%ROWTYPE;
  linked_player UUID;
  linked_team UUID;
  claimed INTEGER := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to join a roster';
  END IF;

  SELECT email INTO actor_email
  FROM public.user_profiles
  WHERE id = auth.uid();

  IF actor_email IS NULL OR btrim(actor_email) = '' THEN
    SELECT email INTO actor_email
    FROM auth.users
    WHERE id = auth.uid();
  END IF;

  actor_email := lower(btrim(COALESCE(actor_email, '')));
  IF actor_email = '' THEN
    RETURN 0;
  END IF;

  FOR invite_row IN
    SELECT *
    FROM public.player_invites
    WHERE status = 'pending'
      AND lower(btrim(email)) = actor_email
    FOR UPDATE
  LOOP
    FOR linked_player IN
      SELECT player_id FROM public.player_invite_players WHERE invite_id = invite_row.id
    LOOP
      INSERT INTO public.player_users (player_id, user_id, relationship)
      VALUES (linked_player, auth.uid(), invite_row.relationship)
      ON CONFLICT (player_id, user_id) DO NOTHING;
    END LOOP;

    UPDATE public.user_profiles
    SET account_kind = 'player'
    WHERE id = auth.uid()
      AND account_kind = 'manager'
      AND NOT EXISTS (SELECT 1 FROM public.teams WHERE user_id = auth.uid())
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = auth.uid());

    UPDATE public.player_invites
    SET status = 'accepted',
        accepted_at = NOW(),
        accepted_by = auth.uid()
    WHERE id = invite_row.id;

    FOR linked_team IN
      SELECT DISTINCT tr.team_id
      FROM public.player_invite_players ip
      JOIN public.team_roster tr ON tr.player_id = ip.player_id
      WHERE ip.invite_id = invite_row.id
    LOOP
      PERFORM public.sync_team_group_members(linked_team);
    END LOOP;

    claimed := claimed + 1;
  END LOOP;

  RETURN claimed;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_pending_player_invites() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_pending_player_invites() TO authenticated;
