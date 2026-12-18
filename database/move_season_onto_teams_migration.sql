-- Put season on the team itself and remove the separate team_seasons table.
-- A later season is a new team record. Extra seasons already stored on one team
-- become additional teams with the same name and details.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS season VARCHAR(80),
  ADD COLUMN IF NOT EXISTS season_year INTEGER;

DO $$
BEGIN
  IF to_regclass('public.team_seasons') IS NULL THEN
    UPDATE public.teams
    SET
      season = COALESCE(NULLIF(BTRIM(season), ''), EXTRACT(YEAR FROM CURRENT_DATE)::int::text),
      season_year = COALESCE(season_year, EXTRACT(YEAR FROM CURRENT_DATE)::int)
    WHERE season IS NULL OR BTRIM(season) = '' OR season_year IS NULL;
    RETURN;
  END IF;

  CREATE TEMP TABLE season_team_map (
    season_id UUID PRIMARY KEY,
    source_team_id UUID NOT NULL,
    team_id UUID
  ) ON COMMIT DROP;

  INSERT INTO season_team_map (season_id, source_team_id)
  SELECT id, team_id
  FROM public.team_seasons;

  -- Keep the season a game already points at. Otherwise keep this year's season,
  -- then the earliest saved season, on the original team.
  WITH ranked AS (
    SELECT
      ts.id,
      ts.team_id,
      ts.name,
      ts.year,
      ROW_NUMBER() OVER (
        PARTITION BY ts.team_id
        ORDER BY
          CASE WHEN EXISTS (
            SELECT 1 FROM public.team_games g WHERE g.season_id = ts.id
          ) THEN 0 ELSE 1 END,
          CASE WHEN ts.year = EXTRACT(YEAR FROM CURRENT_DATE)::int THEN 0 ELSE 1 END,
          ts.created_at,
          ts.name
      ) AS rn
    FROM public.team_seasons ts
  )
  UPDATE public.teams t
  SET
    season = ranked.name,
    season_year = ranked.year
  FROM ranked
  WHERE ranked.team_id = t.id
    AND ranked.rn = 1;

  UPDATE season_team_map m
  SET team_id = t.id
  FROM public.teams t
  JOIN public.team_seasons ts ON ts.team_id = t.id
  WHERE m.season_id = ts.id
    AND t.season = ts.name
    AND t.season_year = ts.year
    AND m.team_id IS NULL;

  -- Each remaining season becomes its own team with the same roster details.
  INSERT INTO public.teams (
    user_id, name, sport_id, age_group, skill_level, phone, city, state, zip,
    home_venue, venue_address, description, logo_url, status, active,
    latitude, longitude, geocoded_at, geocoding_failed, season, season_year
  )
  SELECT
    t.user_id, t.name, t.sport_id, t.age_group, t.skill_level, t.phone, t.city, t.state, t.zip,
    t.home_venue, t.venue_address, t.description, t.logo_url, t.status, t.active,
    t.latitude, t.longitude, t.geocoded_at, t.geocoding_failed, ts.name, ts.year
  FROM season_team_map m
  JOIN public.team_seasons ts ON ts.id = m.season_id
  JOIN public.teams t ON t.id = m.source_team_id
  WHERE m.team_id IS NULL;

  UPDATE season_team_map m
  SET team_id = created.id
  FROM public.team_seasons ts
  JOIN public.teams created
    ON created.name = (SELECT name FROM public.teams WHERE id = ts.team_id)
   AND created.season = ts.name
   AND created.season_year = ts.year
   AND created.id <> ts.team_id
  WHERE m.season_id = ts.id
    AND m.team_id IS NULL
    AND ts.team_id = m.source_team_id;

  IF EXISTS (SELECT 1 FROM season_team_map WHERE team_id IS NULL) THEN
    RAISE EXCEPTION 'Could not assign every saved season to a team';
  END IF;

  UPDATE public.team_games g
  SET team_id = m.team_id
  FROM season_team_map m
  WHERE g.season_id = m.season_id
    AND g.team_id <> m.team_id;

  UPDATE public.teams
  SET
    season = COALESCE(NULLIF(BTRIM(season), ''), EXTRACT(YEAR FROM CURRENT_DATE)::int::text),
    season_year = COALESCE(season_year, EXTRACT(YEAR FROM CURRENT_DATE)::int)
  WHERE season IS NULL OR BTRIM(season) = '' OR season_year IS NULL;
END $$;

ALTER TABLE public.teams
  ALTER COLUMN season SET NOT NULL,
  ALTER COLUMN season_year SET NOT NULL;

ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_season_year_range;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_season_year_range CHECK (season_year BETWEEN 2000 AND 2100);

ALTER TABLE public.team_games
  DROP COLUMN IF EXISTS season_id;

DROP TRIGGER IF EXISTS update_team_seasons_updated_at ON public.team_seasons;
DROP TABLE IF EXISTS public.team_seasons;

DROP FUNCTION IF EXISTS public.teams_within_distance(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  UUID[],
  UUID,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT
);

CREATE FUNCTION public.teams_within_distance(
  user_lat DOUBLE PRECISION,
  user_lng DOUBLE PRECISION,
  max_distance_miles DOUBLE PRECISION,
  sport_ids UUID[] DEFAULT NULL,
  user_id_to_exclude UUID DEFAULT NULL,
  age_group_filter TEXT DEFAULT NULL,
  skill_level_filter TEXT DEFAULT NULL,
  city_filter TEXT DEFAULT NULL,
  state_filter TEXT DEFAULT NULL,
  sport_name_filter TEXT DEFAULT NULL,
  availability_filter TEXT DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  user_id UUID,
  name VARCHAR,
  sport_id UUID,
  age_group VARCHAR,
  skill_level VARCHAR,
  city VARCHAR,
  state VARCHAR,
  zip VARCHAR,
  home_venue VARCHAR,
  description TEXT,
  logo_url TEXT,
  status VARCHAR,
  active BOOLEAN,
  latitude DECIMAL,
  longitude DECIMAL,
  geocoded_at TIMESTAMPTZ,
  geocoding_failed BOOLEAN,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  season VARCHAR,
  season_year INTEGER,
  sport_name TEXT,
  distance DOUBLE PRECISION
)
LANGUAGE sql
STABLE
AS $$
  SELECT
    t.id,
    t.user_id,
    t.name,
    t.sport_id,
    t.age_group,
    t.skill_level,
    t.city,
    t.state,
    t.zip,
    t.home_venue,
    t.description,
    t.logo_url,
    t.status,
    t.active,
    t.latitude,
    t.longitude,
    t.geocoded_at,
    t.geocoding_failed,
    t.created_at,
    t.updated_at,
    t.season,
    t.season_year,
    s.name::TEXT AS sport_name,
    (
      3959 * ACOS(
        LEAST(1, GREATEST(-1,
          COS(RADIANS(user_lat)) * COS(RADIANS(t.latitude::DOUBLE PRECISION)) *
          COS(RADIANS(t.longitude::DOUBLE PRECISION) - RADIANS(user_lng)) +
          SIN(RADIANS(user_lat)) * SIN(RADIANS(t.latitude::DOUBLE PRECISION))
        ))
      )
    ) AS distance
  FROM public.teams t
  LEFT JOIN public.sports s ON s.id = t.sport_id
  WHERE t.active = TRUE
    AND t.status = 'Active'
    AND t.latitude IS NOT NULL
    AND t.longitude IS NOT NULL
    AND (user_id_to_exclude IS NULL OR t.user_id <> user_id_to_exclude)
    AND (sport_ids IS NULL OR t.sport_id = ANY (sport_ids))
    AND (age_group_filter IS NULL OR t.age_group = age_group_filter)
    AND (skill_level_filter IS NULL OR t.skill_level = skill_level_filter)
    AND (city_filter IS NULL OR t.city ILIKE '%' || city_filter || '%')
    AND (state_filter IS NULL OR t.state ILIKE '%' || state_filter || '%')
    AND (sport_name_filter IS NULL OR s.name = sport_name_filter)
    AND (
      availability_filter IS NULL
      OR (
        availability_filter = 'host'
        AND EXISTS (
          SELECT 1
          FROM public.team_availability a
          WHERE a.team_id = t.id
            AND a.type = 'available'
            AND a.date >= CURRENT_DATE
        )
      )
      OR (
        availability_filter = 'travel'
        AND EXISTS (
          SELECT 1
          FROM public.team_availability a
          WHERE a.team_id = t.id
            AND a.type = 'travel'
            AND a.date >= CURRENT_DATE
        )
      )
      OR (
        availability_filter = 'both'
        AND EXISTS (
          SELECT 1
          FROM public.team_availability a
          WHERE a.team_id = t.id
            AND a.type = 'available'
            AND a.date >= CURRENT_DATE
        )
        AND EXISTS (
          SELECT 1
          FROM public.team_availability a
          WHERE a.team_id = t.id
            AND a.type = 'travel'
            AND a.date >= CURRENT_DATE
        )
      )
    )
    AND (
      3959 * ACOS(
        LEAST(1, GREATEST(-1,
          COS(RADIANS(user_lat)) * COS(RADIANS(t.latitude::DOUBLE PRECISION)) *
          COS(RADIANS(t.longitude::DOUBLE PRECISION) - RADIANS(user_lng)) +
          SIN(RADIANS(user_lat)) * SIN(RADIANS(t.latitude::DOUBLE PRECISION))
        ))
      )
    ) <= max_distance_miles
  ORDER BY distance ASC
  LIMIT 50;
$$;

REVOKE ALL ON TABLE public.teams FROM anon, authenticated;
GRANT SELECT (
  id,
  user_id,
  name,
  sport_id,
  age_group,
  skill_level,
  city,
  state,
  zip,
  home_venue,
  description,
  logo_url,
  status,
  active,
  latitude,
  longitude,
  geocoded_at,
  geocoding_failed,
  created_at,
  updated_at,
  season,
  season_year
) ON public.teams TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.teams TO authenticated;

REVOKE ALL ON FUNCTION public.teams_within_distance(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  UUID[],
  UUID,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.teams_within_distance(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  UUID[],
  UUID,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT,
  TEXT
) TO authenticated;
