-- Roster player details and direct messaging.
-- Additive only. Safe to re-run. Does not drop existing teams, roster, or messages.

-- ---------------------------------------------------------------------------
-- Direct conversations between users
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.direct_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_low UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  user_high UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT direct_conversations_ordered_users CHECK (user_low < user_high),
  UNIQUE (user_low, user_high)
);

CREATE TABLE IF NOT EXISTS public.direct_conversation_members (
  conversation_id UUID REFERENCES public.direct_conversations(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  last_read_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.direct_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.direct_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  message TEXT NOT NULL,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT direct_messages_present CHECK (length(btrim(message)) > 0)
);

CREATE INDEX IF NOT EXISTS idx_direct_conversations_low ON public.direct_conversations(user_low);
CREATE INDEX IF NOT EXISTS idx_direct_conversations_high ON public.direct_conversations(user_high);
CREATE INDEX IF NOT EXISTS idx_direct_members_user ON public.direct_conversation_members(user_id);
CREATE INDEX IF NOT EXISTS idx_direct_messages_conversation ON public.direct_messages(conversation_id);

DROP TRIGGER IF EXISTS update_direct_conversations_updated_at ON public.direct_conversations;
CREATE TRIGGER update_direct_conversations_updated_at
  BEFORE UPDATE ON public.direct_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- Access helpers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.user_display_name(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(btrim(concat_ws(' ', up.first_name, up.last_name)), ''),
    up.email,
    'TeamTango user'
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.is_rostered_on_team_as(team_uuid UUID, user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = team_uuid
      AND pu.user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.users_share_team(user_a UUID, user_b UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.teams t
    WHERE t.user_id IN (user_a, user_b)
      AND (
        (t.user_id = user_a AND public.is_rostered_on_team_as(t.id, user_b))
        OR (t.user_id = user_b AND public.is_rostered_on_team_as(t.id, user_a))
      )
  )
  OR EXISTS (
    SELECT 1
    FROM public.team_roster tr_a
    JOIN public.player_users pu_a ON pu_a.player_id = tr_a.player_id
    JOIN public.team_roster tr_b ON tr_b.team_id = tr_a.team_id
    JOIN public.player_users pu_b ON pu_b.player_id = tr_b.player_id
    WHERE pu_a.user_id = user_a
      AND pu_b.user_id = user_b
  );
$$;

CREATE OR REPLACE FUNCTION public.user_owns_any_team(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.teams WHERE user_id = user_uuid);
$$;

CREATE OR REPLACE FUNCTION public.user_owns_any_tournament(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = user_uuid);
$$;

CREATE OR REPLACE FUNCTION public.users_can_direct_message(user_a UUID, user_b UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT user_a IS NOT NULL
    AND user_b IS NOT NULL
    AND user_a <> user_b
    AND (
      public.users_share_team(user_a, user_b)
      OR (
        public.user_owns_any_team(user_a)
        AND public.user_owns_any_tournament(user_b)
      )
      OR (
        public.user_owns_any_tournament(user_a)
        AND public.user_owns_any_team(user_b)
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.is_direct_member(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.direct_conversation_members
    WHERE conversation_id = conversation_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.supervised_user_ids()
RETURNS TABLE (user_id UUID, player_id UUID, player_name TEXT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH my_players AS (
    SELECT pu.player_id
    FROM public.player_users pu
    WHERE pu.user_id = auth.uid()
      AND pu.relationship IN ('parent', 'guardian')
  ),
  player_logins AS (
    SELECT mp.player_id, pu.user_id
    FROM my_players mp
    JOIN public.player_users pu ON pu.player_id = mp.player_id
    WHERE pu.relationship = 'player'
      AND pu.user_id <> auth.uid()
  ),
  household AS (
    SELECT mp.player_id, pu.user_id
    FROM my_players mp
    JOIN public.player_users pu ON pu.player_id = mp.player_id
    WHERE pu.user_id <> auth.uid()
      AND NOT EXISTS (
        SELECT 1 FROM player_logins pl WHERE pl.player_id = mp.player_id
      )
  )
  SELECT DISTINCT ON (src.user_id)
    src.user_id,
    src.player_id,
    btrim(p.first_name || ' ' || p.last_name)
  FROM (
    SELECT * FROM player_logins
    UNION ALL
    SELECT * FROM household
  ) src
  JOIN public.players p ON p.id = src.player_id
  ORDER BY src.user_id, p.last_name, p.first_name;
$$;

CREATE OR REPLACE FUNCTION public.can_supervise_user(target_user UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.supervised_user_ids() s WHERE s.user_id = target_user
  );
$$;

CREATE OR REPLACE FUNCTION public.can_read_direct_conversation(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_direct_member(conversation_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.direct_conversation_members m
      WHERE m.conversation_id = conversation_uuid
        AND public.can_supervise_user(m.user_id)
    );
$$;

CREATE OR REPLACE FUNCTION public.can_read_group_conversation(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_group_member(conversation_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.group_conversation_members m
      WHERE m.conversation_id = conversation_uuid
        AND public.can_supervise_user(m.user_id)
    );
$$;

-- Teammates can see linked contacts so they can message a rostered player.
CREATE OR REPLACE FUNCTION public.get_roster_linked_users(player_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  relationship VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT pu.user_id, up.email, pu.relationship
  FROM public.player_users pu
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE pu.player_id = player_uuid
    AND (
      public.is_linked_to_player(player_uuid)
      OR public.manages_player(player_uuid)
      OR public.can_view_player(player_uuid)
    );
$$;

CREATE OR REPLACE FUNCTION public.get_roster_player_details(team_uuid UUID, player_uuid UUID)
RETURNS TABLE (
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  jersey_number VARCHAR,
  player_email VARCHAR,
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
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'phone', up.phone,
          'first_name', up.first_name,
          'last_name', up.last_name,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id)
        )
        ORDER BY pu.relationship, up.email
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

CREATE OR REPLACE FUNCTION public.get_direct_message_recipients(team_uuid UUID DEFAULT NULL)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  display_name TEXT,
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
    c.role_label,
    c.team_id,
    c.team_name
  FROM combined c
  JOIN public.user_profiles up ON up.id = c.user_id
  WHERE c.user_id <> auth.uid()
    AND public.users_can_direct_message(auth.uid(), c.user_id)
  ORDER BY c.user_id, c.role_label;
$$;

CREATE OR REPLACE FUNCTION public.start_direct_conversation(other_user_uuid UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  low_id UUID;
  high_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to send a message';
  END IF;

  IF NOT public.users_can_direct_message(auth.uid(), other_user_uuid) THEN
    RAISE EXCEPTION 'You can only message people allowed by your team or tournament role';
  END IF;

  IF auth.uid() < other_user_uuid THEN
    low_id := auth.uid();
    high_id := other_user_uuid;
  ELSE
    low_id := other_user_uuid;
    high_id := auth.uid();
  END IF;

  SELECT id INTO conversation_uuid
  FROM public.direct_conversations
  WHERE user_low = low_id AND user_high = high_id;

  IF conversation_uuid IS NULL THEN
    INSERT INTO public.direct_conversations (user_low, user_high, created_by)
    VALUES (low_id, high_id, auth.uid())
    RETURNING id INTO conversation_uuid;
  END IF;

  INSERT INTO public.direct_conversation_members (conversation_id, user_id)
  VALUES (conversation_uuid, auth.uid()), (conversation_uuid, other_user_uuid)
  ON CONFLICT DO NOTHING;

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_direct_conversation_list()
RETURNS TABLE (
  id UUID,
  other_user_id UUID,
  other_email VARCHAR,
  other_display_name TEXT,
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

CREATE OR REPLACE FUNCTION public.get_direct_messages(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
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
    dm.message,
    dm.sent_at
  FROM public.direct_messages dm
  WHERE dm.conversation_id = conversation_uuid
  ORDER BY dm.sent_at ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_group_messages_for_reader(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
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
    gm.message,
    gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = conversation_uuid
  ORDER BY gm.sent_at ASC;
END;
$$;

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
  ORDER BY 10 DESC;
$$;

CREATE OR REPLACE FUNCTION public.mark_direct_conversation_read(conversation_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.direct_conversation_members
  SET last_read_at = NOW()
  WHERE conversation_id = conversation_uuid
    AND user_id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.send_direct_message(conversation_uuid UUID, message_text TEXT)
RETURNS public.direct_messages
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  other_user UUID;
  inserted public.direct_messages;
BEGIN
  IF NOT public.is_direct_member(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to send in this conversation';
  END IF;

  SELECT CASE WHEN user_low = auth.uid() THEN user_high ELSE user_low END
    INTO other_user
  FROM public.direct_conversations
  WHERE id = conversation_uuid;

  IF other_user IS NULL OR NOT public.users_can_direct_message(auth.uid(), other_user) THEN
    RAISE EXCEPTION 'You can no longer message this person';
  END IF;

  IF message_text IS NULL OR length(btrim(message_text)) = 0 THEN
    RAISE EXCEPTION 'Message is required';
  END IF;

  INSERT INTO public.direct_messages (conversation_id, sender_user_id, message)
  VALUES (conversation_uuid, auth.uid(), btrim(message_text))
  RETURNING * INTO inserted;

  UPDATE public.direct_conversations
  SET updated_at = NOW()
  WHERE id = conversation_uuid;

  UPDATE public.direct_conversation_members
  SET last_read_at = NOW()
  WHERE conversation_id = conversation_uuid
    AND user_id = auth.uid();

  RETURN inserted;
END;
$$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

ALTER TABLE public.direct_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.direct_conversation_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.direct_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Readers can view direct conversations" ON public.direct_conversations;
CREATE POLICY "Readers can view direct conversations" ON public.direct_conversations
  FOR SELECT USING (public.can_read_direct_conversation(id));

DROP POLICY IF EXISTS "Readers can view direct members" ON public.direct_conversation_members;
CREATE POLICY "Readers can view direct members" ON public.direct_conversation_members
  FOR SELECT USING (public.can_read_direct_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can update own direct membership" ON public.direct_conversation_members;
CREATE POLICY "Members can update own direct membership" ON public.direct_conversation_members
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Readers can view direct messages" ON public.direct_messages;
CREATE POLICY "Readers can view direct messages" ON public.direct_messages
  FOR SELECT USING (public.can_read_direct_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can send direct messages" ON public.direct_messages;
CREATE POLICY "Members can send direct messages" ON public.direct_messages
  FOR INSERT WITH CHECK (
    sender_user_id = auth.uid()
    AND public.is_direct_member(conversation_id)
  );

DROP POLICY IF EXISTS "Members can view group messages" ON public.group_messages;
CREATE POLICY "Members can view group messages" ON public.group_messages
  FOR SELECT USING (public.can_read_group_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can view group conversations" ON public.group_conversations;
CREATE POLICY "Members can view group conversations" ON public.group_conversations
  FOR SELECT USING (
    public.can_read_group_conversation(id)
    OR public.can_access_team(team_id)
  );

GRANT SELECT ON public.direct_conversations TO authenticated;
GRANT SELECT, UPDATE ON public.direct_conversation_members TO authenticated;
GRANT SELECT, INSERT ON public.direct_messages TO authenticated;

REVOKE ALL ON FUNCTION public.user_display_name(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.users_share_team(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_rostered_on_team_as(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.user_owns_any_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.user_owns_any_tournament(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.users_can_direct_message(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_direct_member(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.supervised_user_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_supervise_user(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_direct_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_group_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_roster_player_details(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_message_recipients(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_direct_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_conversation_list() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_messages(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_group_messages_for_reader(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_supervised_message_threads() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mark_direct_conversation_read(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.send_direct_message(UUID, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.user_display_name(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.users_share_team(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_rostered_on_team_as(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_owns_any_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_owns_any_tournament(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.users_can_direct_message(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_direct_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.supervised_user_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_supervise_user(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_direct_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_group_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_player_details(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_message_recipients(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_direct_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_conversation_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_messages(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_group_messages_for_reader(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_supervised_message_threads() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_direct_conversation_read(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_direct_message(UUID, TEXT) TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'direct_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.direct_messages;
  END IF;
END;
$$;
