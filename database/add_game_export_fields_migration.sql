-- Home/away and duration make schedule files usable on platforms that require those fields.
-- Existing games stay valid; export treats a missing side as home and a missing duration as 60 minutes.

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS home_or_away VARCHAR(10);

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS duration_minutes INTEGER;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_home_or_away_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_home_or_away_check
      CHECK (home_or_away IS NULL OR home_or_away IN ('home', 'away'));
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_duration_minutes_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_duration_minutes_check
      CHECK (duration_minutes IS NULL OR (duration_minutes BETWEEN 1 AND 720));
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
