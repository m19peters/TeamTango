-- Let teams message each other without a like, and record spam or other reports.
-- A report also blocks further messages between those two teams.

CREATE TABLE IF NOT EXISTS public.team_reports (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  reporter_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  reported_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  match_request_id UUID REFERENCES public.match_requests(id) ON DELETE SET NULL,
  reason VARCHAR(20) NOT NULL CHECK (reason IN ('spam', 'harassment', 'other')),
  details TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (reporter_team_id, reported_team_id),
  CONSTRAINT different_report_teams CHECK (reporter_team_id <> reported_team_id)
);

CREATE TABLE IF NOT EXISTS public.team_blocks (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  blocker_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  blocked_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (blocker_team_id, blocked_team_id),
  CONSTRAINT different_block_teams CHECK (blocker_team_id <> blocked_team_id)
);

CREATE INDEX IF NOT EXISTS idx_team_reports_reported ON public.team_reports(reported_team_id);
CREATE INDEX IF NOT EXISTS idx_team_blocks_blocker ON public.team_blocks(blocker_team_id);
CREATE INDEX IF NOT EXISTS idx_team_blocks_blocked ON public.team_blocks(blocked_team_id);

ALTER TABLE public.team_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own team reports" ON public.team_reports;
CREATE POLICY "Users can view own team reports" ON public.team_reports
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_reports.reporter_team_id
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Users can report from their teams" ON public.team_reports;
CREATE POLICY "Users can report from their teams" ON public.team_reports
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_reports.reporter_team_id
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Users can view blocks for their teams" ON public.team_blocks;
CREATE POLICY "Users can view blocks for their teams" ON public.team_blocks
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE (teams.id = team_blocks.blocker_team_id OR teams.id = team_blocks.blocked_team_id)
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Users can block from their teams" ON public.team_blocks;
CREATE POLICY "Users can block from their teams" ON public.team_blocks
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_blocks.blocker_team_id
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Users can create match requests from their teams" ON public.match_requests;
CREATE POLICY "Users can create match requests from their teams" ON public.match_requests
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = match_requests.requesting_team_id
        AND teams.user_id = auth.uid()
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.team_blocks
      WHERE (blocker_team_id = match_requests.requesting_team_id AND blocked_team_id = match_requests.target_team_id)
         OR (blocker_team_id = match_requests.target_team_id AND blocked_team_id = match_requests.requesting_team_id)
    )
  );

DROP POLICY IF EXISTS "Users can send messages from their teams" ON public.team_messages;
CREATE POLICY "Users can send messages from their teams" ON public.team_messages
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_messages.sender_team_id
        AND teams.user_id = auth.uid()
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.team_blocks
      WHERE (blocker_team_id = team_messages.sender_team_id AND blocked_team_id = team_messages.receiver_team_id)
         OR (blocker_team_id = team_messages.receiver_team_id AND blocked_team_id = team_messages.sender_team_id)
    )
  );

GRANT SELECT, INSERT ON public.team_reports TO authenticated;
GRANT SELECT, INSERT ON public.team_blocks TO authenticated;

CREATE OR REPLACE VIEW public.team_conversations
WITH (security_invoker = true) AS
SELECT
  mr.id AS match_request_id,
  mr.requesting_team_id,
  mr.target_team_id,
  mr.status,
  mr.message AS initial_message,
  COALESCE(last_msg.message, mr.message) AS last_message,
  COALESCE(last_msg.sent_at, mr.updated_at, mr.created_at) AS last_activity_at,
  requesting_team.name AS requesting_team_name,
  target_team.name AS target_team_name,
  requesting_sport.name AS requesting_team_sport,
  target_sport.name AS target_team_sport,
  requesting_team.active AS requesting_team_active,
  target_team.active AS target_team_active,
  (
    SELECT COUNT(*)
    FROM public.team_messages unread
    WHERE unread.match_request_id = mr.id
      AND unread.receiver_team_id = mr.requesting_team_id
      AND unread.is_read = FALSE
  ) AS requesting_team_unread_count,
  (
    SELECT COUNT(*)
    FROM public.team_messages unread
    WHERE unread.match_request_id = mr.id
      AND unread.receiver_team_id = mr.target_team_id
      AND unread.is_read = FALSE
  ) AS target_team_unread_count,
  mr.created_at
FROM public.match_requests mr
JOIN public.teams requesting_team ON requesting_team.id = mr.requesting_team_id
JOIN public.teams target_team ON target_team.id = mr.target_team_id
LEFT JOIN public.sports requesting_sport ON requesting_sport.id = requesting_team.sport_id
LEFT JOIN public.sports target_sport ON target_sport.id = target_team.sport_id
LEFT JOIN LATERAL (
  SELECT tm.message, tm.sent_at
  FROM public.team_messages tm
  WHERE tm.match_request_id = mr.id
  ORDER BY tm.sent_at DESC
  LIMIT 1
) last_msg ON TRUE;

GRANT SELECT ON public.team_conversations TO authenticated;
