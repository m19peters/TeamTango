-- Tournament directors can discover available teams and message them.
-- A report from either side blocks further messages between that tournament and team.

CREATE TABLE IF NOT EXISTS public.tournament_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  started_by VARCHAR(20) NOT NULL CHECK (started_by IN ('tournament', 'team')),
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (tournament_id, team_id)
);

CREATE TABLE IF NOT EXISTS public.tournament_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.tournament_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_side VARCHAR(20) NOT NULL CHECK (sender_side IN ('tournament', 'team')),
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.tournament_reports (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.tournament_conversations(id) ON DELETE CASCADE NOT NULL,
  reporter_side VARCHAR(20) NOT NULL CHECK (reporter_side IN ('tournament', 'team')),
  reason VARCHAR(20) NOT NULL CHECK (reason IN ('spam', 'harassment', 'other')),
  details TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (conversation_id, reporter_side)
);

CREATE TABLE IF NOT EXISTS public.tournament_blocks (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  blocked_by_side VARCHAR(20) NOT NULL CHECK (blocked_by_side IN ('tournament', 'team')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (tournament_id, team_id)
);

CREATE INDEX IF NOT EXISTS idx_tournament_conversations_tournament ON public.tournament_conversations(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_conversations_team ON public.tournament_conversations(team_id);
CREATE INDEX IF NOT EXISTS idx_tournament_messages_conversation ON public.tournament_messages(conversation_id);
CREATE INDEX IF NOT EXISTS idx_tournament_blocks_tournament ON public.tournament_blocks(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_blocks_team ON public.tournament_blocks(team_id);

DROP TRIGGER IF EXISTS update_tournament_conversations_updated_at ON public.tournament_conversations;
CREATE TRIGGER update_tournament_conversations_updated_at
  BEFORE UPDATE ON public.tournament_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Security definer helpers avoid RLS recursion between tournaments and conversations.
CREATE OR REPLACE FUNCTION public.is_tournament_owner(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_published_tournament_owner(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND user_id = auth.uid()
      AND published = true
  );
$$;

CREATE OR REPLACE FUNCTION public.owns_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.team_can_view_tournament(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tournament_conversations tc
    JOIN public.teams ON teams.id = tc.team_id
    WHERE tc.tournament_id = tournament_uuid
      AND teams.user_id = auth.uid()
  );
$$;

REVOKE ALL ON FUNCTION public.is_tournament_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_published_tournament_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.owns_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.team_can_view_tournament(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_tournament_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_published_tournament_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owns_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.team_can_view_tournament(UUID) TO authenticated;

ALTER TABLE public.tournament_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Conversation participants can view tournament" ON public.tournaments;
CREATE POLICY "Conversation participants can view tournament" ON public.tournaments
  FOR SELECT USING (public.team_can_view_tournament(id));

DROP POLICY IF EXISTS "Participants can view tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Participants can view tournament conversations" ON public.tournament_conversations
  FOR SELECT USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Directors can start tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Directors can start tournament conversations" ON public.tournament_conversations
  FOR INSERT WITH CHECK (
    started_by = 'tournament'
    AND public.is_published_tournament_owner(tournament_id)
    AND NOT public.owns_team(team_id)
    AND NOT EXISTS (
      SELECT 1 FROM public.tournament_blocks
      WHERE tournament_blocks.tournament_id = tournament_conversations.tournament_id
        AND tournament_blocks.team_id = tournament_conversations.team_id
    )
  );

DROP POLICY IF EXISTS "Participants can update tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Participants can update tournament conversations" ON public.tournament_conversations
  FOR UPDATE USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Participants can view tournament messages" ON public.tournament_messages;
CREATE POLICY "Participants can view tournament messages" ON public.tournament_messages
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND (
          public.is_tournament_owner(tc.tournament_id)
          OR public.owns_team(tc.team_id)
        )
    )
  );

DROP POLICY IF EXISTS "Participants can send tournament messages" ON public.tournament_messages;
CREATE POLICY "Participants can send tournament messages" ON public.tournament_messages
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND NOT EXISTS (
          SELECT 1 FROM public.tournament_blocks
          WHERE tournament_blocks.tournament_id = tc.tournament_id
            AND tournament_blocks.team_id = tc.team_id
        )
        AND (
          (
            tournament_messages.sender_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_messages.sender_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Receivers can mark tournament messages read" ON public.tournament_messages;
CREATE POLICY "Receivers can mark tournament messages read" ON public.tournament_messages
  FOR UPDATE USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND (
          (
            tournament_messages.sender_side = 'tournament'
            AND public.owns_team(tc.team_id)
          )
          OR (
            tournament_messages.sender_side = 'team'
            AND public.is_tournament_owner(tc.tournament_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can view tournament reports" ON public.tournament_reports;
CREATE POLICY "Participants can view tournament reports" ON public.tournament_reports
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_reports.conversation_id
        AND (
          (
            tournament_reports.reporter_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_reports.reporter_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can report tournament conversations" ON public.tournament_reports;
CREATE POLICY "Participants can report tournament conversations" ON public.tournament_reports
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_reports.conversation_id
        AND (
          (
            tournament_reports.reporter_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_reports.reporter_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can view tournament blocks" ON public.tournament_blocks;
CREATE POLICY "Participants can view tournament blocks" ON public.tournament_blocks
  FOR SELECT USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Participants can block tournament conversations" ON public.tournament_blocks;
CREATE POLICY "Participants can block tournament conversations" ON public.tournament_blocks
  FOR INSERT WITH CHECK (
    (
      tournament_blocks.blocked_by_side = 'tournament'
      AND public.is_tournament_owner(tournament_id)
    )
    OR (
      tournament_blocks.blocked_by_side = 'team'
      AND public.owns_team(team_id)
    )
  );

CREATE OR REPLACE VIEW public.tournament_conversation_list
WITH (security_invoker = true) AS
SELECT
  tc.id,
  tc.tournament_id,
  tc.team_id,
  tc.started_by,
  tc.message AS initial_message,
  COALESCE(last_msg.message, tc.message) AS last_message,
  COALESCE(last_msg.sent_at, tc.updated_at, tc.created_at) AS last_activity_at,
  tc.created_at,
  tournaments.name AS tournament_name,
  tournaments.start_date,
  tournaments.end_date,
  teams.name AS team_name,
  sports.name AS team_sport,
  teams.active AS team_active,
  (
    SELECT COUNT(*)
    FROM public.tournament_messages unread
    WHERE unread.conversation_id = tc.id
      AND unread.sender_side = 'tournament'
      AND unread.is_read = FALSE
  ) AS team_unread_count,
  (
    SELECT COUNT(*)
    FROM public.tournament_messages unread
    WHERE unread.conversation_id = tc.id
      AND unread.sender_side = 'team'
      AND unread.is_read = FALSE
  ) AS tournament_unread_count
FROM public.tournament_conversations tc
JOIN public.tournaments ON tournaments.id = tc.tournament_id
JOIN public.teams ON teams.id = tc.team_id
LEFT JOIN public.sports ON sports.id = teams.sport_id
LEFT JOIN LATERAL (
  SELECT tm.message, tm.sent_at
  FROM public.tournament_messages tm
  WHERE tm.conversation_id = tc.id
  ORDER BY tm.sent_at DESC
  LIMIT 1
) last_msg ON TRUE;

GRANT SELECT, INSERT, UPDATE ON public.tournament_conversations TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.tournament_messages TO authenticated;
GRANT SELECT, INSERT ON public.tournament_reports TO authenticated;
GRANT SELECT, INSERT ON public.tournament_blocks TO authenticated;
GRANT SELECT ON public.tournament_conversation_list TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'tournament_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.tournament_messages;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
