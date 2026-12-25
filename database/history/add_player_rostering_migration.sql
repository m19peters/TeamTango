-- Player rostering: players, team membership, user links, invites, and group chat.
-- Additive only. Safe to re-run. Does not drop existing team, tournament, or message data.

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS account_kind VARCHAR(20);

UPDATE public.user_profiles
SET account_kind = 'manager'
WHERE account_kind IS NULL;

ALTER TABLE public.user_profiles
  ALTER COLUMN account_kind SET DEFAULT 'manager';

ALTER TABLE public.user_profiles
  ALTER COLUMN account_kind SET NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'user_profiles_account_kind_check'
  ) THEN
    ALTER TABLE public.user_profiles
      ADD CONSTRAINT user_profiles_account_kind_check
      CHECK (account_kind IN ('manager', 'player'));
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.players (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  first_name VARCHAR(100) NOT NULL,
  last_name VARCHAR(100) NOT NULL,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT players_first_name_present CHECK (length(btrim(first_name)) > 0),
  CONSTRAINT players_last_name_present CHECK (length(btrim(last_name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.team_roster (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  jersey_number VARCHAR(10),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, player_id)
);

CREATE TABLE IF NOT EXISTS public.player_users (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  relationship VARCHAR(20) NOT NULL DEFAULT 'guardian'
    CHECK (relationship IN ('parent', 'guardian', 'player')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (player_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.player_invites (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  token UUID DEFAULT gen_random_uuid() NOT NULL UNIQUE,
  email VARCHAR(255) NOT NULL,
  invited_by UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  relationship VARCHAR(20) NOT NULL DEFAULT 'guardian'
    CHECK (relationship IN ('parent', 'guardian', 'player')),
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'cancelled')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  accepted_at TIMESTAMPTZ,
  accepted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS public.player_invite_players (
  invite_id UUID REFERENCES public.player_invites(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (invite_id, player_id)
);

CREATE TABLE IF NOT EXISTS public.player_invite_teams (
  invite_id UUID REFERENCES public.player_invites(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (invite_id, team_id)
);

CREATE TABLE IF NOT EXISTS public.group_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  title VARCHAR(120) NOT NULL,
  is_team_default BOOLEAN NOT NULL DEFAULT FALSE,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_group_conversations_team_default
  ON public.group_conversations (team_id)
  WHERE is_team_default;

CREATE TABLE IF NOT EXISTS public.group_conversation_members (
  conversation_id UUID REFERENCES public.group_conversations(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  last_read_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.group_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.group_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  message TEXT NOT NULL,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_players_created_by ON public.players(created_by);
CREATE INDEX IF NOT EXISTS idx_team_roster_team_id ON public.team_roster(team_id);
CREATE INDEX IF NOT EXISTS idx_team_roster_player_id ON public.team_roster(player_id);
CREATE INDEX IF NOT EXISTS idx_player_users_user_id ON public.player_users(user_id);
CREATE INDEX IF NOT EXISTS idx_player_users_player_id ON public.player_users(player_id);
CREATE INDEX IF NOT EXISTS idx_player_invites_email ON public.player_invites(email);
CREATE INDEX IF NOT EXISTS idx_player_invites_invited_by ON public.player_invites(invited_by);
CREATE INDEX IF NOT EXISTS idx_group_conversations_team_id ON public.group_conversations(team_id);
CREATE INDEX IF NOT EXISTS idx_group_messages_conversation ON public.group_messages(conversation_id);
CREATE INDEX IF NOT EXISTS idx_group_members_user ON public.group_conversation_members(user_id);

DROP TRIGGER IF EXISTS update_players_updated_at ON public.players;
CREATE TRIGGER update_players_updated_at
  BEFORE UPDATE ON public.players
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_group_conversations_updated_at ON public.group_conversations;
CREATE TRIGGER update_group_conversations_updated_at
  BEFORE UPDATE ON public.group_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  requested_kind TEXT;
BEGIN
  requested_kind := COALESCE(NEW.raw_user_meta_data->>'account_kind', 'manager');
  IF requested_kind NOT IN ('manager', 'player') THEN
    requested_kind := 'manager';
  END IF;

  INSERT INTO public.user_profiles (id, email, account_kind)
  VALUES (NEW.id, COALESCE(NEW.email, ''), requested_kind)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.is_linked_to_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.player_users
    WHERE player_id = player_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.manages_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.teams t ON t.id = tr.team_id
    WHERE tr.player_id = player_uuid
      AND t.user_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1
    FROM public.players p
    WHERE p.id = player_uuid
      AND p.created_by = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.can_view_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_linked_to_player(player_uuid)
    OR public.manages_player(player_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.team_roster teammate
      JOIN public.team_roster mine ON mine.team_id = teammate.team_id
      JOIN public.player_users pu ON pu.player_id = mine.player_id
      WHERE teammate.player_id = player_uuid
        AND pu.user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.is_rostered_on_team(team_uuid UUID)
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
      AND pu.user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.can_access_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.owns_team(team_uuid) OR public.is_rostered_on_team(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.is_group_member(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_conversation_members
    WHERE conversation_id = conversation_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.team_member_user_ids(team_uuid UUID)
RETURNS TABLE (user_id UUID)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id
  FROM public.teams t
  WHERE t.id = team_uuid
  UNION
  SELECT pu.user_id
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  WHERE tr.team_id = team_uuid;
$$;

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

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_player_invite_preview(invite_token UUID)
RETURNS TABLE (
  id UUID,
  email VARCHAR,
  relationship VARCHAR,
  status VARCHAR,
  player_names TEXT,
  team_names TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    i.id,
    i.email,
    i.relationship,
    i.status,
    COALESCE((
      SELECT string_agg(p.first_name || ' ' || p.last_name, ', ' ORDER BY p.last_name, p.first_name)
      FROM public.player_invite_players ip
      JOIN public.players p ON p.id = ip.player_id
      WHERE ip.invite_id = i.id
    ), ''),
    COALESCE((
      SELECT string_agg(t.name, ', ' ORDER BY t.name)
      FROM public.player_invite_teams it
      JOIN public.teams t ON t.id = it.team_id
      WHERE it.invite_id = i.id
    ), '')
  FROM public.player_invites i
  WHERE i.token = invite_token;
$$;

CREATE OR REPLACE FUNCTION public.accept_player_invite(invite_token UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  invite_row public.player_invites%ROWTYPE;
  actor_email TEXT;
  linked_player UUID;
  linked_team UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to accept this invite';
  END IF;

  SELECT * INTO invite_row
  FROM public.player_invites
  WHERE token = invite_token
  FOR UPDATE;

  IF invite_row.id IS NULL THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;

  IF invite_row.status <> 'pending' THEN
    RAISE EXCEPTION 'This invite is no longer pending';
  END IF;

  SELECT email INTO actor_email
  FROM public.user_profiles
  WHERE id = auth.uid();

  IF lower(btrim(COALESCE(actor_email, ''))) <> lower(btrim(invite_row.email)) THEN
    RAISE EXCEPTION 'Sign in with the invited email address to accept';
  END IF;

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

  RETURN invite_row.id;
END;
$$;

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
    );
$$;

CREATE OR REPLACE FUNCTION public.get_team_group_people(team_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  role_label TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id, up.email, 'Manager'::TEXT
  FROM public.teams t
  JOIN public.user_profiles up ON up.id = t.user_id
  WHERE t.id = team_uuid
    AND public.can_access_team(team_uuid)
  UNION
  SELECT pu.user_id, up.email, 'Roster'::TEXT
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE tr.team_id = team_uuid
    AND public.can_access_team(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.create_group_conversation(
  team_uuid UUID,
  conversation_title TEXT,
  member_ids UUID[]
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  member_id UUID;
  allowed UUID[];
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to start a group for this team';
  END IF;

  IF conversation_title IS NULL OR length(btrim(conversation_title)) = 0 THEN
    RAISE EXCEPTION 'Group title is required';
  END IF;

  SELECT array_agg(user_id) INTO allowed
  FROM public.team_member_user_ids(team_uuid);

  IF member_ids IS NULL OR array_length(member_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'Choose at least one other person';
  END IF;

  INSERT INTO public.group_conversations (team_id, title, is_team_default, created_by)
  VALUES (team_uuid, btrim(conversation_title), FALSE, auth.uid())
  RETURNING id INTO conversation_uuid;

  INSERT INTO public.group_conversation_members (conversation_id, user_id)
  VALUES (conversation_uuid, auth.uid())
  ON CONFLICT DO NOTHING;

  FOREACH member_id IN ARRAY member_ids
  LOOP
    IF member_id = auth.uid() THEN
      CONTINUE;
    END IF;
    IF allowed IS NULL OR NOT member_id = ANY (allowed) THEN
      RAISE EXCEPTION 'Group members must belong to this team';
    END IF;
    INSERT INTO public.group_conversation_members (conversation_id, user_id)
    VALUES (conversation_uuid, member_id)
    ON CONFLICT DO NOTHING;
  END LOOP;

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE VIEW public.group_conversation_list
WITH (security_invoker = true) AS
SELECT
  gc.id,
  gc.team_id,
  gc.title,
  gc.is_team_default,
  gc.created_by,
  gc.created_at,
  gc.updated_at,
  teams.name AS team_name,
  COALESCE(last_msg.message, '') AS last_message,
  COALESCE(last_msg.sent_at, gc.updated_at, gc.created_at) AS last_activity_at,
  (
    SELECT COUNT(*)
    FROM public.group_messages gm
    WHERE gm.conversation_id = gc.id
      AND gm.sender_user_id <> auth.uid()
      AND (
        members.last_read_at IS NULL
        OR gm.sent_at > members.last_read_at
      )
  ) AS unread_count
FROM public.group_conversations gc
JOIN public.teams ON teams.id = gc.team_id
JOIN public.group_conversation_members members
  ON members.conversation_id = gc.id
 AND members.user_id = auth.uid()
LEFT JOIN LATERAL (
  SELECT gm.message, gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = gc.id
  ORDER BY gm.sent_at DESC
  LIMIT 1
) last_msg ON TRUE;

ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_roster ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invite_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invite_teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_conversation_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view linked or managed players" ON public.players;
CREATE POLICY "Users can view linked or managed players" ON public.players
  FOR SELECT USING (public.can_view_player(id));

DROP POLICY IF EXISTS "Users can create players" ON public.players;
CREATE POLICY "Users can create players" ON public.players
  FOR INSERT WITH CHECK (created_by = auth.uid());

DROP POLICY IF EXISTS "Managers and linked users can update players" ON public.players;
CREATE POLICY "Managers and linked users can update players" ON public.players
  FOR UPDATE USING (
    created_by = auth.uid()
    OR public.is_linked_to_player(id)
    OR public.manages_player(id)
  );

DROP POLICY IF EXISTS "Team members can view roster" ON public.team_roster;
CREATE POLICY "Team members can view roster" ON public.team_roster
  FOR SELECT USING (public.can_access_team(team_id));

DROP POLICY IF EXISTS "Managers can add roster players" ON public.team_roster;
CREATE POLICY "Managers can add roster players" ON public.team_roster
  FOR INSERT WITH CHECK (public.owns_team(team_id));

DROP POLICY IF EXISTS "Managers can update roster players" ON public.team_roster;
CREATE POLICY "Managers can update roster players" ON public.team_roster
  FOR UPDATE USING (public.owns_team(team_id))
  WITH CHECK (public.owns_team(team_id));

DROP POLICY IF EXISTS "Managers can remove roster players" ON public.team_roster;
CREATE POLICY "Managers can remove roster players" ON public.team_roster
  FOR DELETE USING (public.owns_team(team_id));

DROP POLICY IF EXISTS "Users can view relevant player links" ON public.player_users;
CREATE POLICY "Users can view relevant player links" ON public.player_users
  FOR SELECT USING (
    user_id = auth.uid()
    OR public.is_linked_to_player(player_id)
    OR public.manages_player(player_id)
  );

DROP POLICY IF EXISTS "Users can view relevant invites" ON public.player_invites;
CREATE POLICY "Users can view relevant invites" ON public.player_invites
  FOR SELECT USING (
    invited_by = auth.uid()
    OR lower(email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
  );

DROP POLICY IF EXISTS "Users can create invites they are allowed to send" ON public.player_invites;
CREATE POLICY "Users can create invites they are allowed to send" ON public.player_invites
  FOR INSERT WITH CHECK (invited_by = auth.uid());

DROP POLICY IF EXISTS "Inviters can cancel pending invites" ON public.player_invites;
CREATE POLICY "Inviters can cancel pending invites" ON public.player_invites
  FOR UPDATE USING (invited_by = auth.uid())
  WITH CHECK (invited_by = auth.uid());

DROP POLICY IF EXISTS "Users can view invite players" ON public.player_invite_players;
CREATE POLICY "Users can view invite players" ON public.player_invite_players
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND (
          i.invited_by = auth.uid()
          OR lower(i.email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
        )
    )
  );

DROP POLICY IF EXISTS "Inviters can add invite players" ON public.player_invite_players;
CREATE POLICY "Inviters can add invite players" ON public.player_invite_players
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND i.invited_by = auth.uid()
    )
    AND (
      public.manages_player(player_id)
      OR public.is_linked_to_player(player_id)
    )
  );

DROP POLICY IF EXISTS "Users can view invite teams" ON public.player_invite_teams;
CREATE POLICY "Users can view invite teams" ON public.player_invite_teams
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND (
          i.invited_by = auth.uid()
          OR lower(i.email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
        )
    )
  );

DROP POLICY IF EXISTS "Inviters can add invite teams" ON public.player_invite_teams;
CREATE POLICY "Inviters can add invite teams" ON public.player_invite_teams
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND i.invited_by = auth.uid()
    )
    AND public.can_access_team(team_id)
  );

DROP POLICY IF EXISTS "Members can view group conversations" ON public.group_conversations;
CREATE POLICY "Members can view group conversations" ON public.group_conversations
  FOR SELECT USING (public.is_group_member(id) OR public.can_access_team(team_id));

DROP POLICY IF EXISTS "Members can view group members" ON public.group_conversation_members;
CREATE POLICY "Members can view group members" ON public.group_conversation_members
  FOR SELECT USING (public.is_group_member(conversation_id));

DROP POLICY IF EXISTS "Members can update own group membership" ON public.group_conversation_members;
CREATE POLICY "Members can update own group membership" ON public.group_conversation_members
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Members can view group messages" ON public.group_messages;
CREATE POLICY "Members can view group messages" ON public.group_messages
  FOR SELECT USING (public.is_group_member(conversation_id));

DROP POLICY IF EXISTS "Members can send group messages" ON public.group_messages;
CREATE POLICY "Members can send group messages" ON public.group_messages
  FOR INSERT WITH CHECK (
    sender_user_id = auth.uid()
    AND public.is_group_member(conversation_id)
  );

GRANT SELECT (
  id,
  email,
  first_name,
  last_name,
  phone,
  theme_preference,
  account_kind,
  created_at,
  updated_at
) ON public.user_profiles TO authenticated;

GRANT SELECT, INSERT, UPDATE ON public.players TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.team_roster TO authenticated;
GRANT SELECT ON public.player_users TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.player_invites TO authenticated;
GRANT SELECT, INSERT ON public.player_invite_players TO authenticated;
GRANT SELECT, INSERT ON public.player_invite_teams TO authenticated;
GRANT SELECT ON public.group_conversations TO authenticated;
GRANT SELECT, UPDATE ON public.group_conversation_members TO authenticated;
GRANT SELECT, INSERT ON public.group_messages TO authenticated;
GRANT SELECT ON public.group_conversation_list TO authenticated;

REVOKE ALL ON FUNCTION public.is_linked_to_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manages_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_view_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_rostered_on_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_group_member(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.team_member_user_ids(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_team_group_members(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_player_invite_preview(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.accept_player_invite(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_roster_linked_users(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_group_people(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_group_conversation(UUID, TEXT, UUID[]) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_linked_to_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manages_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_rostered_on_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_group_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.team_member_user_ids(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_team_group_members(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_player_invite_preview(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.accept_player_invite(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_group_people(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_group_conversation(UUID, TEXT, UUID[]) TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'group_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.group_messages;
  END IF;
END;
$$;
