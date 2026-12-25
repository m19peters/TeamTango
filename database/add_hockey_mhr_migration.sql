-- Sport-specific team fields live in sport_details so each sport can add inputs
-- without a new column. Hockey currently stores mhr, an approximate MyHockey rating.
-- Safe to re-run.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS sport_details JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_sport_details_object;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_sport_details_object
  CHECK (jsonb_typeof(sport_details) = 'object');

ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_sport_details_mhr;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_sport_details_mhr
  CHECK (
    NOT (sport_details ? 'mhr')
    OR (
      jsonb_typeof(sport_details -> 'mhr') = 'number'
      AND (sport_details ->> 'mhr')::numeric >= 50
      AND (sport_details ->> 'mhr')::numeric <= 100
    )
  );

GRANT SELECT (sport_details) ON public.teams TO anon, authenticated;
