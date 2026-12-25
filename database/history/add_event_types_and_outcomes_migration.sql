-- Scheduled events can be games, practices, or other team events.
-- Existing rows stay games. Game outcomes are optional.

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS event_type VARCHAR(20);

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS title VARCHAR(120);

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS outcome VARCHAR(10);

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS team_score INTEGER;

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS opponent_score INTEGER;

UPDATE public.team_games
SET event_type = 'game'
WHERE event_type IS NULL;

ALTER TABLE public.team_games
  ALTER COLUMN event_type SET DEFAULT 'game';

ALTER TABLE public.team_games
  ALTER COLUMN event_type SET NOT NULL;

ALTER TABLE public.team_games
  ALTER COLUMN opponent_name DROP NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_event_type_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_event_type_check
      CHECK (event_type IN ('game', 'practice', 'other'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_outcome_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_outcome_check
      CHECK (outcome IS NULL OR outcome IN ('win', 'loss', 'tie'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_team_score_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_team_score_check
      CHECK (team_score IS NULL OR team_score >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_opponent_score_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_opponent_score_check
      CHECK (opponent_score IS NULL OR opponent_score >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_game_fields_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_game_fields_check
      CHECK (
        (
          event_type = 'game'
          AND opponent_name IS NOT NULL
          AND length(btrim(opponent_name)) > 0
        )
        OR (
          event_type <> 'game'
          AND title IS NOT NULL
          AND length(btrim(title)) > 0
          AND outcome IS NULL
          AND team_score IS NULL
          AND opponent_score IS NULL
        )
      );
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_team_games_event_type ON public.team_games(event_type);

NOTIFY pgrst, 'reload schema';
