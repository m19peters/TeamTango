-- Saved rankings browse defaults, and public/private team page messages.
-- Coach is an existing team_staff role. Managers and coaches can curate team messages.
-- Safe to re-run.

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS rankings_sport_id UUID REFERENCES public.sports(id);

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS rankings_age_group TEXT;

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS rankings_skill_level TEXT;

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS rankings_team_name TEXT;

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS public_message TEXT;

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS private_message TEXT;

GRANT SELECT (public_message) ON public.teams TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_team_page_messages(team_uuid UUID)
RETURNS TABLE (
  public_message TEXT,
  private_message TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    t.public_message,
    CASE
      WHEN auth.uid() IS NOT NULL AND public.can_access_team(t.id) THEN t.private_message
      ELSE NULL
    END
  FROM public.teams t
  WHERE t.id = team_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_team_page_messages(
  team_uuid UUID,
  public_text TEXT,
  private_text TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_staff(team_uuid) THEN
    RAISE EXCEPTION 'Only a team manager or coach can edit team messages';
  END IF;

  UPDATE public.teams
  SET
    public_message = NULLIF(trim(COALESCE(public_text, '')), ''),
    private_message = NULLIF(trim(COALESCE(private_text, '')), ''),
    updated_at = NOW()
  WHERE id = team_uuid;
END;
$$;

REVOKE ALL ON FUNCTION public.get_team_page_messages(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_team_page_messages(UUID) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.save_team_page_messages(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_team_page_messages(UUID, TEXT, TEXT) TO authenticated;
