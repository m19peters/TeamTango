-- Manager roster modal: player email, link-by-email, and unlink.
-- Additive only. Safe to re-run. Does not drop existing roster or invite data.

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS email VARCHAR(255);

CREATE INDEX IF NOT EXISTS idx_players_email ON public.players (lower(email));

-- Player email is for managers and linked accounts. Teammates still see names.
-- created_by is checked directly so INSERT ... RETURNING can see the new row.
DROP POLICY IF EXISTS "Users can view linked or managed players" ON public.players;
CREATE POLICY "Users can view linked or managed players" ON public.players
  FOR SELECT USING (
    created_by = auth.uid()
    OR public.can_view_player(id)
  );

REVOKE SELECT ON public.players FROM authenticated;
GRANT SELECT (
  id,
  first_name,
  last_name,
  created_by,
  created_at,
  updated_at
) ON public.players TO authenticated;
GRANT INSERT, UPDATE ON public.players TO authenticated;

CREATE OR REPLACE FUNCTION public.sync_team_group_members(team_uuid UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  team_name TEXT;
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to open this team group';
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = team_uuid;
  IF team_name IS NULL THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  SELECT id INTO conversation_uuid
  FROM public.group_conversations
  WHERE team_id = team_uuid
    AND is_team_default = TRUE
  LIMIT 1;

  IF conversation_uuid IS NULL THEN
    INSERT INTO public.group_conversations (team_id, title, is_team_default, created_by)
    VALUES (team_uuid, team_name || ' group', TRUE, auth.uid())
    RETURNING id INTO conversation_uuid;
  END IF;

  INSERT INTO public.group_conversation_members (conversation_id, user_id)
  SELECT conversation_uuid, member.user_id
  FROM public.team_member_user_ids(team_uuid) AS member
  ON CONFLICT (conversation_id, user_id) DO NOTHING;

  DELETE FROM public.group_conversation_members
  WHERE conversation_id = conversation_uuid
    AND user_id NOT IN (
      SELECT member.user_id
      FROM public.team_member_user_ids(team_uuid) AS member
    );

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_manager_team_roster(team_uuid UUID)
RETURNS TABLE (
  roster_id UUID,
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  email VARCHAR,
  jersey_number VARCHAR,
  linked_users JSONB,
  pending_invites JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can open this roster';
  END IF;

  RETURN QUERY
  SELECT
    tr.id,
    p.id,
    p.first_name,
    p.last_name,
    p.email,
    tr.jersey_number,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'relationship', pu.relationship
        )
        ORDER BY up.email
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb),
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', i.id,
          'token', i.token,
          'email', i.email,
          'relationship', i.relationship,
          'status', i.status
        )
        ORDER BY i.created_at DESC
      )
      FROM public.player_invite_players ip
      JOIN public.player_invites i ON i.id = ip.invite_id
      WHERE ip.player_id = p.id
        AND i.status = 'pending'
    ), '[]'::jsonb)
  FROM public.team_roster tr
  JOIN public.players p ON p.id = tr.player_id
  WHERE tr.team_id = team_uuid
  ORDER BY p.last_name, p.first_name, tr.created_at;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_update_roster_player(
  team_uuid UUID,
  player_uuid UUID,
  first_name_text TEXT,
  last_name_text TEXT,
  email_text TEXT,
  jersey_text TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  roster_uuid UUID;
  normalized_email TEXT;
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can update this roster';
  END IF;

  SELECT id INTO roster_uuid
  FROM public.team_roster
  WHERE team_id = team_uuid
    AND player_id = player_uuid;

  IF roster_uuid IS NULL THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  IF first_name_text IS NULL OR length(btrim(first_name_text)) = 0 THEN
    RAISE EXCEPTION 'First name is required';
  END IF;
  IF last_name_text IS NULL OR length(btrim(last_name_text)) = 0 THEN
    RAISE EXCEPTION 'Last name is required';
  END IF;

  normalized_email := NULLIF(lower(btrim(COALESCE(email_text, ''))), '');

  UPDATE public.players
  SET first_name = btrim(first_name_text),
      last_name = btrim(last_name_text),
      email = normalized_email
  WHERE id = player_uuid;

  UPDATE public.team_roster
  SET jersey_number = NULLIF(btrim(COALESCE(jersey_text, '')), '')
  WHERE id = roster_uuid;

  RETURN roster_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_link_player_email(
  team_uuid UUID,
  player_uuid UUID,
  email_text TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  normalized_email TEXT;
  matched_user UUID;
  player_email TEXT;
  link_relationship TEXT;
  existing_invite public.player_invites%ROWTYPE;
  new_invite public.player_invites%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to link a user';
  END IF;

  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can link a user';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  normalized_email := lower(btrim(COALESCE(email_text, '')));
  IF normalized_email = '' OR position('@' IN normalized_email) = 0 THEN
    RAISE EXCEPTION 'Enter a valid email address';
  END IF;

  SELECT email INTO player_email
  FROM public.players
  WHERE id = player_uuid;

  link_relationship := CASE
    WHEN player_email IS NOT NULL AND lower(player_email) = normalized_email THEN 'player'
    ELSE 'guardian'
  END;

  SELECT id INTO matched_user
  FROM public.user_profiles
  WHERE lower(email) = normalized_email
  LIMIT 1;

  IF matched_user IS NOT NULL THEN
    INSERT INTO public.player_users (player_id, user_id, relationship)
    VALUES (player_uuid, matched_user, link_relationship)
    ON CONFLICT (player_id, user_id) DO NOTHING;

    UPDATE public.user_profiles
    SET account_kind = 'player'
    WHERE id = matched_user
      AND account_kind = 'manager'
      AND NOT EXISTS (SELECT 1 FROM public.teams WHERE user_id = matched_user)
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = matched_user);

    UPDATE public.player_invites i
    SET status = 'accepted',
        accepted_at = NOW(),
        accepted_by = matched_user
    WHERE i.status = 'pending'
      AND lower(i.email) = normalized_email
      AND EXISTS (
        SELECT 1
        FROM public.player_invite_players ip
        WHERE ip.invite_id = i.id
          AND ip.player_id = player_uuid
      );

    PERFORM public.sync_team_group_members(team_uuid);

    RETURN jsonb_build_object(
      'status', 'linked',
      'email', normalized_email,
      'user_id', matched_user
    );
  END IF;

  SELECT i.* INTO existing_invite
  FROM public.player_invites i
  JOIN public.player_invite_players ip ON ip.invite_id = i.id
  WHERE ip.player_id = player_uuid
    AND i.status = 'pending'
    AND lower(i.email) = normalized_email
  ORDER BY i.created_at DESC
  LIMIT 1;

  IF existing_invite.id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status', 'invited',
      'email', normalized_email,
      'invite_id', existing_invite.id,
      'token', existing_invite.token,
      'already_pending', TRUE
    );
  END IF;

  INSERT INTO public.player_invites (email, invited_by, relationship)
  VALUES (normalized_email, auth.uid(), link_relationship)
  RETURNING * INTO new_invite;

  INSERT INTO public.player_invite_players (invite_id, player_id)
  VALUES (new_invite.id, player_uuid);

  INSERT INTO public.player_invite_teams (invite_id, team_id)
  VALUES (new_invite.id, team_uuid);

  RETURN jsonb_build_object(
    'status', 'invited',
    'email', normalized_email,
    'invite_id', new_invite.id,
    'token', new_invite.token,
    'already_pending', FALSE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_unlink_player_user(
  team_uuid UUID,
  player_uuid UUID,
  linked_user_uuid UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  linked_team UUID;
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can remove a linked user';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  DELETE FROM public.player_users
  WHERE player_id = player_uuid
    AND user_id = linked_user_uuid;

  FOR linked_team IN
    SELECT DISTINCT team_id
    FROM public.team_roster
    WHERE player_id = player_uuid
  LOOP
    IF public.can_access_team(linked_team) THEN
      PERFORM public.sync_team_group_members(linked_team);
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_remove_player_invite(
  team_uuid UUID,
  player_uuid UUID,
  invite_uuid UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can remove an invite';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.player_invites i
    JOIN public.player_invite_players ip ON ip.invite_id = i.id
    WHERE i.id = invite_uuid
      AND ip.player_id = player_uuid
      AND i.status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;

  UPDATE public.player_invites
  SET status = 'cancelled'
  WHERE id = invite_uuid
    AND status = 'pending';
END;
$$;

REVOKE ALL ON FUNCTION public.get_manager_team_roster(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_update_roster_player(UUID, UUID, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_link_player_email(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_unlink_player_user(UUID, UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_remove_player_invite(UUID, UUID, UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_manager_team_roster(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_update_roster_player(UUID, UUID, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_link_player_email(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_unlink_player_user(UUID, UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_remove_player_invite(UUID, UUID, UUID) TO authenticated;
