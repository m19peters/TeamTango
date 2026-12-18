-- A team can start a conversation with a published tournament it finds in Discover.

CREATE OR REPLACE FUNCTION public.is_published_tournament(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND published = true
  );
$$;

REVOKE ALL ON FUNCTION public.is_published_tournament(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_published_tournament(UUID) TO authenticated;

DROP POLICY IF EXISTS "Teams can start tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Teams can start tournament conversations" ON public.tournament_conversations
  FOR INSERT WITH CHECK (
    started_by = 'team'
    AND public.owns_team(team_id)
    AND public.is_published_tournament(tournament_id)
    AND NOT public.is_tournament_owner(tournament_id)
    AND NOT EXISTS (
      SELECT 1 FROM public.tournament_blocks
      WHERE tournament_blocks.tournament_id = tournament_conversations.tournament_id
        AND tournament_blocks.team_id = tournament_conversations.team_id
    )
  );

NOTIFY pgrst, 'reload schema';
