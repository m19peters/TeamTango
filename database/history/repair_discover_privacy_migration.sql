-- Widen teams.state so a full state or province name can be stored.
-- Hide phone and venue_address from public and anonymous team reads.
-- Distance search also accepts an availability filter and no longer returns
-- those private columns. Existing two-character state values stay valid.

ALTER TABLE public.teams
  ALTER COLUMN state TYPE VARCHAR(100);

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
  TEXT
);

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

CREATE OR REPLACE FUNCTION public.get_own_team_private_fields()
RETURNS TABLE (
  id UUID,
  phone VARCHAR,
  venue_address TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.id, t.phone, t.venue_address
  FROM public.teams t
  WHERE t.user_id = auth.uid();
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
  updated_at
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

REVOKE ALL ON FUNCTION public.get_own_team_private_fields() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_own_team_private_fields() TO authenticated;

NOTIFY pgrst, 'reload schema';
