-- Seasons are a typed name and a year. Date windows are no longer used.

ALTER TABLE public.team_seasons
  ADD COLUMN IF NOT EXISTS year INTEGER;

UPDATE public.team_seasons
SET year = EXTRACT(YEAR FROM start_date)::INTEGER
WHERE year IS NULL AND start_date IS NOT NULL;

UPDATE public.team_seasons
SET year = EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER
WHERE year IS NULL;

ALTER TABLE public.team_seasons
  ALTER COLUMN year SET NOT NULL;

ALTER TABLE public.team_seasons
  DROP CONSTRAINT IF EXISTS team_seasons_dates;

ALTER TABLE public.team_seasons
  DROP COLUMN IF EXISTS start_date;

ALTER TABLE public.team_seasons
  DROP COLUMN IF EXISTS end_date;

NOTIFY pgrst, 'reload schema';
