-- Venue suggestions can include a name and address.
ALTER TABLE public.team_games
  ALTER COLUMN location TYPE VARCHAR(200);
