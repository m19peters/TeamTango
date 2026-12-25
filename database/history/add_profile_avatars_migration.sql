-- Names and profile pictures for players and users.
-- Additive only. Safe to re-run. Does not drop existing roster or message data.

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;

GRANT SELECT (
  id,
  email,
  first_name,
  last_name,
  phone,
  theme_preference,
  account_kind,
  avatar_url,
  created_at,
  updated_at
) ON public.user_profiles TO authenticated;

GRANT SELECT (
  id,
  first_name,
  last_name,
  avatar_url,
  created_by,
  created_at,
  updated_at
) ON public.players TO authenticated;

CREATE OR REPLACE FUNCTION public.user_display_name(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(btrim(concat_ws(' ', up.first_name, up.last_name)), ''),
    (
      SELECT NULLIF(btrim(concat_ws(' ', p.first_name, p.last_name)), '')
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
        AND pu.relationship = 'player'
      ORDER BY p.last_name, p.first_name
      LIMIT 1
    ),
    (
      SELECT NULLIF(btrim(concat_ws(' ', p.first_name, p.last_name)), '') || ' ' || pu.relationship
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
      ORDER BY p.last_name, p.first_name
      LIMIT 1
    ),
    CASE
      WHEN EXISTS (SELECT 1 FROM public.teams t WHERE t.user_id = up.id) THEN 'Team manager'
      WHEN EXISTS (SELECT 1 FROM public.tournaments tn WHERE tn.user_id = up.id) THEN 'Tournament director'
      ELSE 'TeamTango user'
    END
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.user_avatar_url(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(up.avatar_url, ''),
    (
      SELECT NULLIF(p.avatar_url, '')
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
        AND pu.relationship = 'player'
        AND p.avatar_url IS NOT NULL
      LIMIT 1
    )
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.can_edit_player_photo(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.manages_player(player_uuid) OR public.is_linked_to_player(player_uuid);
$$;

CREATE OR REPLACE FUNCTION public.update_own_profile(
  first_name_text TEXT,
  last_name_text TEXT,
  avatar_url_text TEXT DEFAULT NULL
)
RETURNS public.user_profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  updated public.user_profiles;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to update your profile';
  END IF;

  UPDATE public.user_profiles
  SET first_name = NULLIF(btrim(COALESCE(first_name_text, '')), ''),
      last_name = NULLIF(btrim(COALESCE(last_name_text, '')), ''),
      avatar_url = CASE
        WHEN avatar_url_text IS NULL THEN avatar_url
        ELSE NULLIF(btrim(avatar_url_text), '')
      END
  WHERE id = auth.uid()
  RETURNING * INTO updated;

  RETURN updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_player_avatar(player_uuid UUID, avatar_url_text TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_edit_player_photo(player_uuid) THEN
    RAISE EXCEPTION 'Not allowed to update this player photo';
  END IF;

  UPDATE public.players
  SET avatar_url = NULLIF(btrim(COALESCE(avatar_url_text, '')), '')
  WHERE id = player_uuid;

  RETURN avatar_url_text;
END;
$$;

DROP FUNCTION IF EXISTS public.get_roster_linked_users(UUID);
CREATE OR REPLACE FUNCTION public.get_roster_linked_users(player_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  relationship VARCHAR,
  display_name TEXT,
  avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    pu.user_id,
    up.email,
    pu.relationship,
    public.user_display_name(pu.user_id),
    public.user_avatar_url(pu.user_id)
  FROM public.player_users pu
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE pu.player_id = player_uuid
    AND (
      public.is_linked_to_player(player_uuid)
      OR public.manages_player(player_uuid)
      OR public.can_view_player(player_uuid)
    );
$$;

DROP FUNCTION IF EXISTS public.get_team_group_people(UUID);
CREATE OR REPLACE FUNCTION public.get_team_group_people(team_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  role_label TEXT,
  display_name TEXT,
  avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id, up.email, 'Manager'::TEXT, public.user_display_name(t.user_id), public.user_avatar_url(t.user_id)
  FROM public.teams t
  JOIN public.user_profiles up ON up.id = t.user_id
  WHERE t.id = team_uuid
    AND public.can_access_team(team_uuid)
  UNION
  SELECT
    pu.user_id,
    up.email,
    CASE pu.relationship
      WHEN 'player' THEN 'Player'
      WHEN 'parent' THEN 'Parent'
      ELSE 'Guardian'
    END,
    public.user_display_name(pu.user_id),
    public.user_avatar_url(pu.user_id)
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE tr.team_id = team_uuid
    AND public.can_access_team(team_uuid);
$$;

DROP FUNCTION IF EXISTS public.get_manager_team_roster(UUID);
CREATE OR REPLACE FUNCTION public.get_manager_team_roster(team_uuid UUID)
RETURNS TABLE (
  roster_id UUID,
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  email VARCHAR,
  jersey_number VARCHAR,
  avatar_url TEXT,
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
    p.avatar_url,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id),
          'avatar_url', public.user_avatar_url(pu.user_id)
        )
        ORDER BY public.user_display_name(pu.user_id)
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

DROP FUNCTION IF EXISTS public.get_roster_player_details(UUID, UUID);
CREATE OR REPLACE FUNCTION public.get_roster_player_details(team_uuid UUID, player_uuid UUID)
RETURNS TABLE (
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  jersey_number VARCHAR,
  player_email VARCHAR,
  avatar_url TEXT,
  linked_users JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to view this roster';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster roster_row
    WHERE roster_row.team_id = team_uuid AND roster_row.player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this team';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    tr.jersey_number,
    CASE
      WHEN public.owns_team(team_uuid) OR public.is_linked_to_player(p.id) THEN p.email
      ELSE NULL
    END,
    p.avatar_url,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'phone', up.phone,
          'first_name', up.first_name,
          'last_name', up.last_name,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id),
          'avatar_url', public.user_avatar_url(pu.user_id)
        )
        ORDER BY pu.relationship, public.user_display_name(pu.user_id)
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb)
  FROM public.players p
  JOIN public.team_roster tr ON tr.player_id = p.id AND tr.team_id = team_uuid
  WHERE p.id = player_uuid;
END;
$$;

DROP FUNCTION IF EXISTS public.get_direct_message_recipients(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_message_recipients(team_uuid UUID DEFAULT NULL)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  display_name TEXT,
  avatar_url TEXT,
  role_label TEXT,
  team_id UUID,
  team_name VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH team_people AS (
    SELECT
      t.user_id,
      t.id AS team_id,
      t.name AS team_name,
      'Manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
    UNION
    SELECT
      pu.user_id,
      t.id,
      t.name,
      CASE pu.relationship
        WHEN 'player' THEN 'Player'
        WHEN 'parent' THEN 'Parent'
        ELSE 'Guardian'
      END
    FROM public.teams t
    JOIN public.team_roster tr ON tr.team_id = t.id
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
  ),
  directors AS (
    SELECT DISTINCT
      tn.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Tournament director'::TEXT AS role_label
    FROM public.tournaments tn
    WHERE public.user_owns_any_team(auth.uid())
  ),
  managers AS (
    SELECT DISTINCT
      t.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Team manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.user_owns_any_tournament(auth.uid())
  ),
  combined AS (
    SELECT * FROM team_people
    UNION
    SELECT * FROM directors
    UNION
    SELECT * FROM managers
  )
  SELECT DISTINCT ON (c.user_id)
    c.user_id,
    up.email,
    public.user_display_name(c.user_id),
    public.user_avatar_url(c.user_id),
    c.role_label,
    c.team_id,
    c.team_name
  FROM combined c
  JOIN public.user_profiles up ON up.id = c.user_id
  WHERE c.user_id <> auth.uid()
    AND public.users_can_direct_message(auth.uid(), c.user_id)
  ORDER BY c.user_id, c.role_label;
$$;

DROP FUNCTION IF EXISTS public.get_direct_conversation_list();
CREATE OR REPLACE FUNCTION public.get_direct_conversation_list()
RETURNS TABLE (
  id UUID,
  other_user_id UUID,
  other_email VARCHAR,
  other_display_name TEXT,
  other_avatar_url TEXT,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  unread_count BIGINT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    dc.id,
    CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END,
    up.email,
    public.user_display_name(up.id),
    public.user_avatar_url(up.id),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    (
      SELECT COUNT(*)
      FROM public.direct_messages dm
      WHERE dm.conversation_id = dc.id
        AND dm.sender_user_id <> auth.uid()
        AND (members.last_read_at IS NULL OR dm.sent_at > members.last_read_at)
    ),
    dc.created_at
  FROM public.direct_conversations dc
  JOIN public.direct_conversation_members members
    ON members.conversation_id = dc.id
   AND members.user_id = auth.uid()
  JOIN public.user_profiles up
    ON up.id = CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at) DESC;
$$;

DROP FUNCTION IF EXISTS public.get_direct_messages(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_messages(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  sender_avatar_url TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_direct_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this conversation';
  END IF;

  RETURN QUERY
  SELECT
    dm.id,
    dm.conversation_id,
    dm.sender_user_id,
    public.user_display_name(dm.sender_user_id),
    public.user_avatar_url(dm.sender_user_id),
    dm.message,
    dm.sent_at
  FROM public.direct_messages dm
  WHERE dm.conversation_id = conversation_uuid
  ORDER BY dm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_group_messages_for_reader(UUID);
CREATE OR REPLACE FUNCTION public.get_group_messages_for_reader(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  sender_avatar_url TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_group_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this group';
  END IF;

  RETURN QUERY
  SELECT
    gm.id,
    gm.conversation_id,
    gm.sender_user_id,
    public.user_display_name(gm.sender_user_id),
    public.user_avatar_url(gm.sender_user_id),
    gm.message,
    gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = conversation_uuid
  ORDER BY gm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_supervised_message_threads();
CREATE OR REPLACE FUNCTION public.get_supervised_message_threads()
RETURNS TABLE (
  kind TEXT,
  id UUID,
  team_id UUID,
  team_name VARCHAR,
  title TEXT,
  player_id UUID,
  player_name TEXT,
  supervised_user_id UUID,
  avatar_url TEXT,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  can_send BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    'group'::TEXT,
    gc.id,
    gc.team_id,
    t.name,
    gc.title,
    s.player_id,
    s.player_name,
    s.user_id,
    (
      SELECT p.avatar_url FROM public.players p WHERE p.id = s.player_id
    ),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, gc.updated_at, gc.created_at),
    public.is_group_member(gc.id)
  FROM public.supervised_user_ids() s
  JOIN public.group_conversation_members gmbr ON gmbr.user_id = s.user_id
  JOIN public.group_conversations gc ON gc.id = gmbr.conversation_id
  JOIN public.teams t ON t.id = gc.team_id
  LEFT JOIN LATERAL (
    SELECT gm.message, gm.sent_at
    FROM public.group_messages gm
    WHERE gm.conversation_id = gc.id
    ORDER BY gm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE

  UNION ALL

  SELECT
    'direct'::TEXT,
    dc.id,
    NULL::UUID,
    NULL::VARCHAR,
    public.user_display_name(
      CASE WHEN dc.user_low = s.user_id THEN dc.user_high ELSE dc.user_low END
    ),
    s.player_id,
    s.player_name,
    s.user_id,
    public.user_avatar_url(
      CASE WHEN dc.user_low = s.user_id THEN dc.user_high ELSE dc.user_low END
    ),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    public.is_direct_member(dc.id)
  FROM public.supervised_user_ids() s
  JOIN public.direct_conversations dc
    ON dc.user_low = s.user_id OR dc.user_high = s.user_id
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY 11 DESC;
$$;

INSERT INTO storage.buckets (id, name, public)
VALUES ('profile-avatars', 'profile-avatars', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Anyone can view profile avatars" ON storage.objects;
CREATE POLICY "Anyone can view profile avatars"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'profile-avatars');

DROP POLICY IF EXISTS "Users can upload own profile avatar" ON storage.objects;
CREATE POLICY "Users can upload own profile avatar"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'users'
  AND (storage.foldername(name))[2] = auth.uid()::text
);

DROP POLICY IF EXISTS "Users can update own profile avatar" ON storage.objects;
CREATE POLICY "Users can update own profile avatar"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'users'
  AND (storage.foldername(name))[2] = auth.uid()::text
);

DROP POLICY IF EXISTS "Users can upload player avatars they can edit" ON storage.objects;
CREATE POLICY "Users can upload player avatars they can edit"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'players'
  AND public.can_edit_player_photo(((storage.foldername(name))[2])::uuid)
);

DROP POLICY IF EXISTS "Users can update player avatars they can edit" ON storage.objects;
CREATE POLICY "Users can update player avatars they can edit"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'players'
  AND public.can_edit_player_photo(((storage.foldername(name))[2])::uuid)
);

REVOKE ALL ON FUNCTION public.user_avatar_url(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_edit_player_photo(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_own_profile(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_player_avatar(UUID, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.user_display_name(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_avatar_url(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_edit_player_photo(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_own_profile(TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_player_avatar(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_group_people(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_manager_team_roster(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_player_details(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_message_recipients(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_conversation_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_messages(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_group_messages_for_reader(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_supervised_message_threads() TO authenticated;
