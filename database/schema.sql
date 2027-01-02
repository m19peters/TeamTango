-- TeamTango schema: the one idempotent setup script for a blank or current project.
-- Safe to re-run: objects are created only when missing, and policies are replaced.
-- Older setup and migration files live in database/history/ and are not the setup path.
-- This file does not wipe team, tournament, or account data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- Sports
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.sports (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name VARCHAR(50) NOT NULL UNIQUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

INSERT INTO public.sports (name) VALUES
  ('Hockey'),
  ('Baseball'),
  ('Basketball'),
  ('Football'),
  ('Soccer'),
  ('Lacrosse'),
  ('Softball'),
  ('Volleyball'),
  ('Field Hockey')
ON CONFLICT (name) DO NOTHING;

-- ---------------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.user_profiles (
  id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
  email VARCHAR(255) NOT NULL,
  first_name VARCHAR(100),
  last_name VARCHAR(100),
  phone VARCHAR(20),
  theme_preference VARCHAR(10) DEFAULT 'system'
    CHECK (theme_preference IN ('light', 'dark', 'system')),
  account_kind VARCHAR(20) NOT NULL DEFAULT 'manager'
    CHECK (account_kind IN ('manager', 'player')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ---------------------------------------------------------------------------
-- Teams
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.teams (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  name VARCHAR(100) NOT NULL,
  sport_id UUID REFERENCES public.sports(id),
  age_group VARCHAR(40),
  skill_level VARCHAR(40),
  listing_status VARCHAR(20) NOT NULL DEFAULT 'official'
    CHECK (listing_status IN ('official', 'unofficial')),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  phone VARCHAR(20),
  city VARCHAR(50),
  state VARCHAR(100),
  zip VARCHAR(10),
  home_venue VARCHAR(100),
  venue_address TEXT,
  description TEXT,
  logo_url TEXT,
  status VARCHAR(20) DEFAULT 'Active' CHECK (status IN ('Active', 'Inactive')),
  active BOOLEAN NOT NULL DEFAULT TRUE,
  latitude DECIMAL(10, 8),
  longitude DECIMAL(11, 8),
  geocoded_at TIMESTAMPTZ,
  geocoding_failed BOOLEAN DEFAULT FALSE,
  season VARCHAR(80) NOT NULL,
  season_year INTEGER NOT NULL CHECK (season_year BETWEEN 2000 AND 2100),
  follower_count INTEGER NOT NULL DEFAULT 0,
  follower_rank INTEGER,
  sport_details JSONB NOT NULL DEFAULT '{}'::jsonb
    CONSTRAINT teams_sport_details_object CHECK (jsonb_typeof(sport_details) = 'object'),
  rating NUMERIC,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT teams_official_fields_check CHECK (
    listing_status = 'unofficial'
    OR (user_id IS NOT NULL AND skill_level IS NOT NULL)
  )
);

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS rating NUMERIC;

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS listing_status VARCHAR(20) NOT NULL DEFAULT 'official';

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE public.teams
  ALTER COLUMN user_id DROP NOT NULL;

ALTER TABLE public.teams
  ALTER COLUMN skill_level DROP NOT NULL;

ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_listing_status_check;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_listing_status_check
  CHECK (listing_status IN ('official', 'unofficial'));

ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_official_fields_check;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_official_fields_check CHECK (
    listing_status = 'unofficial'
    OR (user_id IS NOT NULL AND skill_level IS NOT NULL)
  );

UPDATE public.teams
SET listing_status = 'official'
WHERE listing_status IS NULL OR listing_status = '';

-- ---------------------------------------------------------------------------
-- Availability
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.team_availability (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  date DATE NOT NULL,
  time TIME,
  duration DECIMAL(3,1),
  all_day BOOLEAN NOT NULL DEFAULT FALSE,
  type VARCHAR(20) CHECK (type IN ('available', 'travel', 'unavailable')) NOT NULL,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, date)
);

-- ---------------------------------------------------------------------------
-- Scheduled events: games, practices, and other team events
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.team_games (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  date DATE NOT NULL,
  time TIME,
  event_type VARCHAR(20) NOT NULL DEFAULT 'game' CHECK (event_type IN ('game', 'practice', 'other')),
  title VARCHAR(120),
  opponent_name VARCHAR(100),
  opponent_team_id UUID REFERENCES public.teams(id) ON DELETE SET NULL,
  game_id UUID,
  location VARCHAR(200),
  notes TEXT,
  home_or_away VARCHAR(10) CHECK (home_or_away IS NULL OR home_or_away IN ('home', 'away')),
  duration_minutes INTEGER CHECK (duration_minutes IS NULL OR (duration_minutes BETWEEN 1 AND 720)),
  outcome VARCHAR(10) CHECK (outcome IS NULL OR outcome IN ('win', 'loss', 'tie')),
  team_score INTEGER CHECK (team_score IS NULL OR team_score >= 0),
  opponent_score INTEGER CHECK (opponent_score IS NULL OR opponent_score >= 0),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT team_games_game_fields_check CHECK (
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
  )
);

-- ---------------------------------------------------------------------------
-- Tournaments
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.tournaments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  name VARCHAR(120) NOT NULL,
  sport_id UUID REFERENCES public.sports(id),
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  city VARCHAR(100),
  state VARCHAR(100),
  venue VARCHAR(120),
  registration TEXT,
  details TEXT,
  published BOOLEAN NOT NULL DEFAULT TRUE,
  event_kind VARCHAR(20) NOT NULL DEFAULT 'tournament',
  latitude DECIMAL(10, 8),
  longitude DECIMAL(11, 8),
  geocoded_at TIMESTAMPTZ,
  geocoding_failed BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT tournaments_dates CHECK (end_date >= start_date),
  CONSTRAINT tournaments_event_kind CHECK (event_kind IN ('tournament', 'training'))
);

-- ---------------------------------------------------------------------------
-- Match requests and messages
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.match_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  requesting_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  target_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  preferred_dates TEXT,
  message TEXT,
  response_message TEXT,
  status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT different_teams CHECK (requesting_team_id <> target_team_id)
);

CREATE TABLE IF NOT EXISTS public.team_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  match_request_id UUID REFERENCES public.match_requests(id) ON DELETE CASCADE NOT NULL,
  sender_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  receiver_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------------
-- Reports and blocks
-- ---------------------------------------------------------------------------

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

-- ---------------------------------------------------------------------------
-- Tournament conversations
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.tournament_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  started_by VARCHAR(20) NOT NULL CHECK (started_by IN ('tournament', 'team')),
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (tournament_id, team_id)
);

CREATE TABLE IF NOT EXISTS public.tournament_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.tournament_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_side VARCHAR(20) NOT NULL CHECK (sender_side IN ('tournament', 'team')),
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.tournament_reports (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.tournament_conversations(id) ON DELETE CASCADE NOT NULL,
  reporter_side VARCHAR(20) NOT NULL CHECK (reporter_side IN ('tournament', 'team')),
  reason VARCHAR(20) NOT NULL CHECK (reason IN ('spam', 'harassment', 'other')),
  details TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (conversation_id, reporter_side)
);

CREATE TABLE IF NOT EXISTS public.tournament_blocks (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  blocked_by_side VARCHAR(20) NOT NULL CHECK (blocked_by_side IN ('tournament', 'team')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (tournament_id, team_id)
);

-- ---------------------------------------------------------------------------
-- Likes and dislikes
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.team_interactions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  target_team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  interaction_type VARCHAR(20) NOT NULL CHECK (interaction_type IN ('like', 'dislike')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (user_team_id, target_team_id),
  CONSTRAINT different_interaction_teams CHECK (user_team_id <> target_team_id)
);

-- ---------------------------------------------------------------------------
-- Indexes
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_teams_user_id ON public.teams(user_id);
CREATE INDEX IF NOT EXISTS idx_teams_sport_id ON public.teams(sport_id);
CREATE INDEX IF NOT EXISTS idx_teams_skill_level ON public.teams(skill_level);
CREATE INDEX IF NOT EXISTS idx_teams_location ON public.teams(city, state);
CREATE INDEX IF NOT EXISTS idx_teams_active ON public.teams(active);

CREATE INDEX IF NOT EXISTS idx_team_availability_team_id ON public.team_availability(team_id);
CREATE INDEX IF NOT EXISTS idx_team_availability_date ON public.team_availability(date);
CREATE INDEX IF NOT EXISTS idx_team_availability_type ON public.team_availability(type);

CREATE INDEX IF NOT EXISTS idx_team_games_team_id ON public.team_games(team_id);
CREATE INDEX IF NOT EXISTS idx_team_games_date ON public.team_games(date);
CREATE INDEX IF NOT EXISTS idx_team_games_event_type ON public.team_games(event_type);

CREATE INDEX IF NOT EXISTS idx_tournaments_user_id ON public.tournaments(user_id);
CREATE INDEX IF NOT EXISTS idx_tournaments_dates ON public.tournaments(start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_tournaments_sport_id ON public.tournaments(sport_id);
CREATE INDEX IF NOT EXISTS idx_teams_sport_active_status ON public.teams(sport_id, active, status);
CREATE INDEX IF NOT EXISTS idx_team_availability_date_type_team ON public.team_availability(date, type, team_id);
CREATE INDEX IF NOT EXISTS idx_tournaments_published_end_sport ON public.tournaments(published, end_date, sport_id);
CREATE INDEX IF NOT EXISTS idx_tournament_conversations_tournament ON public.tournament_conversations(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_conversations_team ON public.tournament_conversations(team_id);
CREATE INDEX IF NOT EXISTS idx_tournament_messages_conversation ON public.tournament_messages(conversation_id);
CREATE INDEX IF NOT EXISTS idx_tournament_blocks_tournament ON public.tournament_blocks(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_blocks_team ON public.tournament_blocks(team_id);

CREATE INDEX IF NOT EXISTS idx_match_requests_requesting_team ON public.match_requests(requesting_team_id);
CREATE INDEX IF NOT EXISTS idx_match_requests_target_team ON public.match_requests(target_team_id);
CREATE INDEX IF NOT EXISTS idx_match_requests_status ON public.match_requests(status);

CREATE INDEX IF NOT EXISTS idx_team_messages_request ON public.team_messages(match_request_id);
CREATE INDEX IF NOT EXISTS idx_team_messages_sender ON public.team_messages(sender_team_id);
CREATE INDEX IF NOT EXISTS idx_team_messages_receiver ON public.team_messages(receiver_team_id);

CREATE INDEX IF NOT EXISTS idx_team_reports_reported ON public.team_reports(reported_team_id);
CREATE INDEX IF NOT EXISTS idx_team_blocks_blocker ON public.team_blocks(blocker_team_id);
CREATE INDEX IF NOT EXISTS idx_team_blocks_blocked ON public.team_blocks(blocked_team_id);

CREATE INDEX IF NOT EXISTS idx_team_interactions_user_team ON public.team_interactions(user_team_id);
CREATE INDEX IF NOT EXISTS idx_team_interactions_target_team ON public.team_interactions(target_team_id);

-- ---------------------------------------------------------------------------
-- Updated-at triggers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS update_user_profiles_updated_at ON public.user_profiles;
CREATE TRIGGER update_user_profiles_updated_at
  BEFORE UPDATE ON public.user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_teams_updated_at ON public.teams;
CREATE TRIGGER update_teams_updated_at
  BEFORE UPDATE ON public.teams
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_team_games_updated_at ON public.team_games;
CREATE TRIGGER update_team_games_updated_at
  BEFORE UPDATE ON public.team_games
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_tournaments_updated_at ON public.tournaments;
CREATE TRIGGER update_tournaments_updated_at
  BEFORE UPDATE ON public.tournaments
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_tournament_conversations_updated_at ON public.tournament_conversations;
CREATE TRIGGER update_tournament_conversations_updated_at
  BEFORE UPDATE ON public.tournament_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_match_requests_updated_at ON public.match_requests;
CREATE TRIGGER update_match_requests_updated_at
  BEFORE UPDATE ON public.match_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_team_interactions_updated_at ON public.team_interactions;
CREATE TRIGGER update_team_interactions_updated_at
  BEFORE UPDATE ON public.team_interactions
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  requested_kind TEXT;
BEGIN
  requested_kind := COALESCE(NEW.raw_user_meta_data->>'account_kind', 'manager');
  IF requested_kind NOT IN ('manager', 'player') THEN
    requested_kind := 'manager';
  END IF;

  INSERT INTO public.user_profiles (id, email, account_kind)
  VALUES (NEW.id, COALESCE(NEW.email, ''), requested_kind)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Views used by the app
-- ---------------------------------------------------------------------------

CREATE OR REPLACE VIEW public.team_interaction_stats
WITH (security_invoker = true) AS
SELECT
  target_team_id,
  COUNT(*) FILTER (WHERE interaction_type = 'like') AS like_count,
  COUNT(*) FILTER (WHERE interaction_type = 'dislike') AS dislike_count,
  COUNT(*) AS total_interactions
FROM public.team_interactions
GROUP BY target_team_id;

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

CREATE OR REPLACE VIEW public.tournament_conversation_list
WITH (security_invoker = true) AS
SELECT
  tc.id,
  tc.tournament_id,
  tc.team_id,
  tc.started_by,
  tc.message AS initial_message,
  COALESCE(last_msg.message, tc.message) AS last_message,
  COALESCE(last_msg.sent_at, tc.updated_at, tc.created_at) AS last_activity_at,
  tc.created_at,
  tournaments.name AS tournament_name,
  tournaments.start_date,
  tournaments.end_date,
  teams.name AS team_name,
  sports.name AS team_sport,
  teams.active AS team_active,
  (
    SELECT COUNT(*)
    FROM public.tournament_messages unread
    WHERE unread.conversation_id = tc.id
      AND unread.sender_side = 'tournament'
      AND unread.is_read = FALSE
  ) AS team_unread_count,
  (
    SELECT COUNT(*)
    FROM public.tournament_messages unread
    WHERE unread.conversation_id = tc.id
      AND unread.sender_side = 'team'
      AND unread.is_read = FALSE
  ) AS tournament_unread_count
FROM public.tournament_conversations tc
JOIN public.tournaments ON tournaments.id = tc.tournament_id
JOIN public.teams ON teams.id = tc.team_id
LEFT JOIN public.sports ON sports.id = teams.sport_id
LEFT JOIN LATERAL (
  SELECT tm.message, tm.sent_at
  FROM public.tournament_messages tm
  WHERE tm.conversation_id = tc.id
  ORDER BY tm.sent_at DESC
  LIMIT 1
) last_msg ON TRUE;

-- ---------------------------------------------------------------------------
-- Distance search
-- ---------------------------------------------------------------------------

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
  TEXT,
  UUID[]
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
  availability_filter TEXT DEFAULT NULL,
  team_id_filter UUID[] DEFAULT NULL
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
    AND t.listing_status = 'official'
    AND t.latitude IS NOT NULL
    AND t.longitude IS NOT NULL
    AND (user_id_to_exclude IS NULL OR t.user_id <> user_id_to_exclude)
    AND (sport_ids IS NULL OR t.sport_id = ANY (sport_ids))
    AND (age_group_filter IS NULL OR t.age_group = age_group_filter)
    AND (skill_level_filter IS NULL OR t.skill_level = skill_level_filter)
    AND (city_filter IS NULL OR t.city ILIKE '%' || city_filter || '%')
    AND (state_filter IS NULL OR t.state ILIKE '%' || state_filter || '%')
    AND (sport_name_filter IS NULL OR s.name = sport_name_filter)
    AND (team_id_filter IS NULL OR t.id = ANY (team_id_filter))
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

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_availability ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournaments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.match_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_interactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own profile" ON public.user_profiles;
CREATE POLICY "Users can view own profile" ON public.user_profiles
  FOR SELECT USING (auth.uid() = id);

DROP POLICY IF EXISTS "Users can update own profile" ON public.user_profiles;
CREATE POLICY "Users can update own profile" ON public.user_profiles
  FOR UPDATE USING (auth.uid() = id);

DROP POLICY IF EXISTS "Users can insert own profile" ON public.user_profiles;
CREATE POLICY "Users can insert own profile" ON public.user_profiles
  FOR INSERT WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "Anyone can view teams" ON public.teams;
CREATE POLICY "Anyone can view teams" ON public.teams
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can manage own teams" ON public.teams;
CREATE POLICY "Users can manage own teams" ON public.teams
  FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Anyone can view team availability" ON public.team_availability;
CREATE POLICY "Anyone can view team availability" ON public.team_availability
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Anyone can view team games" ON public.team_games;
CREATE POLICY "Anyone can view team games" ON public.team_games
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Team owners can manage games" ON public.team_games;
CREATE POLICY "Team owners can manage games" ON public.team_games
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_games.team_id
        AND teams.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_games.team_id
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Anyone can view published tournaments" ON public.tournaments;
CREATE POLICY "Anyone can view published tournaments" ON public.tournaments
  FOR SELECT USING (published = true);

DROP POLICY IF EXISTS "Owners can view own tournaments" ON public.tournaments;
CREATE POLICY "Owners can view own tournaments" ON public.tournaments
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Owners can manage tournaments" ON public.tournaments;
CREATE POLICY "Owners can manage tournaments" ON public.tournaments
  FOR ALL USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Security definer helpers avoid RLS recursion between tournaments and conversations.
CREATE OR REPLACE FUNCTION public.is_tournament_owner(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_published_tournament_owner(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND user_id = auth.uid()
      AND published = true
  );
$$;

CREATE OR REPLACE FUNCTION public.owns_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.team_can_view_tournament(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tournament_conversations tc
    JOIN public.teams ON teams.id = tc.team_id
    WHERE tc.tournament_id = tournament_uuid
      AND teams.user_id = auth.uid()
  );
$$;

REVOKE ALL ON FUNCTION public.is_tournament_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_published_tournament_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.owns_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.team_can_view_tournament(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_tournament_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_published_tournament_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owns_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.team_can_view_tournament(UUID) TO authenticated;

DROP POLICY IF EXISTS "Conversation participants can view tournament" ON public.tournaments;
CREATE POLICY "Conversation participants can view tournament" ON public.tournaments
  FOR SELECT USING (public.team_can_view_tournament(id));

DROP POLICY IF EXISTS "Participants can view tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Participants can view tournament conversations" ON public.tournament_conversations
  FOR SELECT USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Directors can start tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Directors can start tournament conversations" ON public.tournament_conversations
  FOR INSERT WITH CHECK (
    started_by = 'tournament'
    AND public.is_published_tournament_owner(tournament_id)
    AND NOT public.owns_team(team_id)
    AND NOT EXISTS (
      SELECT 1 FROM public.tournament_blocks
      WHERE tournament_blocks.tournament_id = tournament_conversations.tournament_id
        AND tournament_blocks.team_id = tournament_conversations.team_id
    )
  );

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

DROP POLICY IF EXISTS "Participants can update tournament conversations" ON public.tournament_conversations;
CREATE POLICY "Participants can update tournament conversations" ON public.tournament_conversations
  FOR UPDATE USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Participants can view tournament messages" ON public.tournament_messages;
CREATE POLICY "Participants can view tournament messages" ON public.tournament_messages
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND (
          public.is_tournament_owner(tc.tournament_id)
          OR public.owns_team(tc.team_id)
        )
    )
  );

DROP POLICY IF EXISTS "Participants can send tournament messages" ON public.tournament_messages;
CREATE POLICY "Participants can send tournament messages" ON public.tournament_messages
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND NOT EXISTS (
          SELECT 1 FROM public.tournament_blocks
          WHERE tournament_blocks.tournament_id = tc.tournament_id
            AND tournament_blocks.team_id = tc.team_id
        )
        AND (
          (
            tournament_messages.sender_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_messages.sender_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Receivers can mark tournament messages read" ON public.tournament_messages;
CREATE POLICY "Receivers can mark tournament messages read" ON public.tournament_messages
  FOR UPDATE USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_messages.conversation_id
        AND (
          (
            tournament_messages.sender_side = 'tournament'
            AND public.owns_team(tc.team_id)
          )
          OR (
            tournament_messages.sender_side = 'team'
            AND public.is_tournament_owner(tc.tournament_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can view tournament reports" ON public.tournament_reports;
CREATE POLICY "Participants can view tournament reports" ON public.tournament_reports
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_reports.conversation_id
        AND (
          (
            tournament_reports.reporter_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_reports.reporter_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can report tournament conversations" ON public.tournament_reports;
CREATE POLICY "Participants can report tournament conversations" ON public.tournament_reports
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.tournament_conversations tc
      WHERE tc.id = tournament_reports.conversation_id
        AND (
          (
            tournament_reports.reporter_side = 'tournament'
            AND public.is_tournament_owner(tc.tournament_id)
          )
          OR (
            tournament_reports.reporter_side = 'team'
            AND public.owns_team(tc.team_id)
          )
        )
    )
  );

DROP POLICY IF EXISTS "Participants can view tournament blocks" ON public.tournament_blocks;
CREATE POLICY "Participants can view tournament blocks" ON public.tournament_blocks
  FOR SELECT USING (
    public.is_tournament_owner(tournament_id)
    OR public.owns_team(team_id)
  );

DROP POLICY IF EXISTS "Participants can block tournament conversations" ON public.tournament_blocks;
CREATE POLICY "Participants can block tournament conversations" ON public.tournament_blocks
  FOR INSERT WITH CHECK (
    (
      tournament_blocks.blocked_by_side = 'tournament'
      AND public.is_tournament_owner(tournament_id)
    )
    OR (
      tournament_blocks.blocked_by_side = 'team'
      AND public.owns_team(team_id)
    )
  );

DROP POLICY IF EXISTS "Users can update messages for their teams" ON public.team_messages;
CREATE POLICY "Users can update messages for their teams" ON public.team_messages
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_messages.receiver_team_id
        AND teams.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Authenticated users can view team interactions" ON public.team_interactions;
CREATE POLICY "Authenticated users can view team interactions" ON public.team_interactions
  FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "Users can manage interactions for their teams" ON public.team_interactions;
CREATE POLICY "Users can manage interactions for their teams" ON public.team_interactions
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_interactions.user_team_id
        AND teams.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_interactions.user_team_id
        AND teams.user_id = auth.uid()
    )
  );

GRANT SELECT ON public.sports TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.user_profiles TO authenticated;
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
  season_year,
  sport_details,
  rating,
  follower_count,
  follower_rank
) ON public.teams TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.teams TO authenticated;
GRANT SELECT ON public.team_availability TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.team_availability TO authenticated;
GRANT SELECT ON public.team_games TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.team_games TO authenticated;
GRANT SELECT ON public.tournaments TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tournaments TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.match_requests TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.team_messages TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.team_interactions TO authenticated;
GRANT SELECT, INSERT ON public.team_reports TO authenticated;
GRANT SELECT, INSERT ON public.team_blocks TO authenticated;
GRANT SELECT ON public.team_conversations TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.tournament_conversations TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.tournament_messages TO authenticated;
GRANT SELECT, INSERT ON public.tournament_reports TO authenticated;
GRANT SELECT, INSERT ON public.tournament_blocks TO authenticated;
GRANT SELECT ON public.tournament_conversation_list TO authenticated;
GRANT SELECT ON public.team_interaction_stats TO anon, authenticated;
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
  TEXT,
  UUID[]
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
  TEXT,
  UUID[]
) TO authenticated;
REVOKE ALL ON FUNCTION public.get_own_team_private_fields() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_own_team_private_fields() TO authenticated;

-- ---------------------------------------------------------------------------
-- Storage for team logos
-- ---------------------------------------------------------------------------

INSERT INTO storage.buckets (id, name, public)
VALUES ('team-logos', 'team-logos', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Authenticated users can upload team logos" ON storage.objects;
CREATE POLICY "Authenticated users can upload team logos"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'team-logos');

DROP POLICY IF EXISTS "Users can update own team logos" ON storage.objects;
CREATE POLICY "Users can update own team logos"
ON storage.objects FOR UPDATE
TO authenticated
USING (bucket_id = 'team-logos' AND auth.uid()::text = (storage.foldername(name))[1]);

DROP POLICY IF EXISTS "Users can delete own team logos" ON storage.objects;
CREATE POLICY "Users can delete own team logos"
ON storage.objects FOR DELETE
TO authenticated
USING (bucket_id = 'team-logos' AND auth.uid()::text = (storage.foldername(name))[1]);

DROP POLICY IF EXISTS "Anyone can view team logos" ON storage.objects;
CREATE POLICY "Anyone can view team logos"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'team-logos');

-- ---------------------------------------------------------------------------
-- Realtime for chat
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'team_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.team_messages;
  END IF;
END;
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'tournament_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.tournament_messages;
  END IF;
END;
$$;

-- Existing databases created before sport-specific labels still need wider columns.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'teams'
      AND column_name = 'age_group'
      AND (character_maximum_length IS NULL OR character_maximum_length < 40)
  ) THEN
    ALTER TABLE public.teams
      ALTER COLUMN age_group TYPE VARCHAR(40);
  END IF;
END $$;

DO $$
DECLARE
  constraint_name text;
BEGIN
  FOR constraint_name IN
    SELECT con.conname
    FROM pg_constraint con
    JOIN pg_class rel ON rel.oid = con.conrelid
    JOIN pg_namespace nsp ON nsp.oid = rel.relnamespace
    WHERE nsp.nspname = 'public'
      AND rel.relname = 'teams'
      AND con.contype = 'c'
      AND pg_get_constraintdef(con.oid) ILIKE '%skill_level%'
  LOOP
    EXECUTE format('ALTER TABLE public.teams DROP CONSTRAINT %I', constraint_name);
  END LOOP;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'teams'
      AND column_name = 'skill_level'
      AND (character_maximum_length IS NULL OR character_maximum_length < 40)
  ) THEN
    ALTER TABLE public.teams
      ALTER COLUMN skill_level TYPE VARCHAR(40);
  END IF;
END $$;

ALTER TABLE public.teams
  ALTER COLUMN state TYPE VARCHAR(100);

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS season VARCHAR(80);

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS season_year INTEGER;

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS home_or_away VARCHAR(10);

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS duration_minutes INTEGER;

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

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_event_type_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_event_type_check
      CHECK (event_type IS NULL OR event_type IN ('game', 'practice', 'other'));
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_outcome_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_outcome_check
      CHECK (outcome IS NULL OR outcome IN ('win', 'loss', 'tie'));
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_team_score_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_team_score_check
      CHECK (team_score IS NULL OR team_score >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_opponent_score_check'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_opponent_score_check
      CHECK (opponent_score IS NULL OR opponent_score >= 0);
  END IF;
END $$;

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
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'team_games_game_fields_check'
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

-- ---------------------------------------------------------------------------
-- Player rostering (kept in sync with add_player_rostering_migration.sql)
-- ---------------------------------------------------------------------------

-- Player rostering: players, team membership, user links, invites, and group chat.
-- Additive only. Safe to re-run. Does not drop existing team, tournament, or message data.

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS account_kind VARCHAR(20);

UPDATE public.user_profiles
SET account_kind = 'manager'
WHERE account_kind IS NULL;

ALTER TABLE public.user_profiles
  ALTER COLUMN account_kind SET DEFAULT 'manager';

ALTER TABLE public.user_profiles
  ALTER COLUMN account_kind SET NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'user_profiles_account_kind_check'
  ) THEN
    ALTER TABLE public.user_profiles
      ADD CONSTRAINT user_profiles_account_kind_check
      CHECK (account_kind IN ('manager', 'player'));
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.players (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  first_name VARCHAR(100) NOT NULL,
  last_name VARCHAR(100) NOT NULL,
  email VARCHAR(255),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT players_first_name_present CHECK (length(btrim(first_name)) > 0),
  CONSTRAINT players_last_name_present CHECK (length(btrim(last_name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.team_roster (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  jersey_number VARCHAR(10),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, player_id)
);

CREATE TABLE IF NOT EXISTS public.player_users (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  relationship VARCHAR(20) NOT NULL DEFAULT 'guardian'
    CHECK (relationship IN ('parent', 'guardian', 'player')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (player_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.player_invites (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  token UUID DEFAULT gen_random_uuid() NOT NULL UNIQUE,
  email VARCHAR(255) NOT NULL,
  invited_by UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  relationship VARCHAR(20) NOT NULL DEFAULT 'guardian'
    CHECK (relationship IN ('parent', 'guardian', 'player')),
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'cancelled')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  accepted_at TIMESTAMPTZ,
  accepted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS public.player_invite_players (
  invite_id UUID REFERENCES public.player_invites(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (invite_id, player_id)
);

CREATE TABLE IF NOT EXISTS public.player_invite_teams (
  invite_id UUID REFERENCES public.player_invites(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (invite_id, team_id)
);

CREATE TABLE IF NOT EXISTS public.group_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  title VARCHAR(120) NOT NULL,
  is_team_default BOOLEAN NOT NULL DEFAULT FALSE,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_group_conversations_team_default
  ON public.group_conversations (team_id)
  WHERE is_team_default;

CREATE TABLE IF NOT EXISTS public.group_conversation_members (
  conversation_id UUID REFERENCES public.group_conversations(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  last_read_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.group_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.group_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  message TEXT NOT NULL,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_players_created_by ON public.players(created_by);
CREATE INDEX IF NOT EXISTS idx_team_roster_team_id ON public.team_roster(team_id);
CREATE INDEX IF NOT EXISTS idx_team_roster_player_id ON public.team_roster(player_id);
CREATE INDEX IF NOT EXISTS idx_player_users_user_id ON public.player_users(user_id);
CREATE INDEX IF NOT EXISTS idx_player_users_player_id ON public.player_users(player_id);
CREATE INDEX IF NOT EXISTS idx_player_invites_email ON public.player_invites(email);
CREATE INDEX IF NOT EXISTS idx_player_invites_invited_by ON public.player_invites(invited_by);
CREATE INDEX IF NOT EXISTS idx_group_conversations_team_id ON public.group_conversations(team_id);
CREATE INDEX IF NOT EXISTS idx_group_messages_conversation ON public.group_messages(conversation_id);
CREATE INDEX IF NOT EXISTS idx_group_members_user ON public.group_conversation_members(user_id);

DROP TRIGGER IF EXISTS update_players_updated_at ON public.players;
CREATE TRIGGER update_players_updated_at
  BEFORE UPDATE ON public.players
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_group_conversations_updated_at ON public.group_conversations;
CREATE TRIGGER update_group_conversations_updated_at
  BEFORE UPDATE ON public.group_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  requested_kind TEXT;
BEGIN
  requested_kind := COALESCE(NEW.raw_user_meta_data->>'account_kind', 'manager');
  IF requested_kind NOT IN ('manager', 'player') THEN
    requested_kind := 'manager';
  END IF;

  INSERT INTO public.user_profiles (id, email, account_kind)
  VALUES (NEW.id, COALESCE(NEW.email, ''), requested_kind)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.is_linked_to_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.player_users
    WHERE player_id = player_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.manages_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.teams t ON t.id = tr.team_id
    WHERE tr.player_id = player_uuid
      AND t.user_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1
    FROM public.players p
    WHERE p.id = player_uuid
      AND p.created_by = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.can_view_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_linked_to_player(player_uuid)
    OR public.manages_player(player_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.team_roster teammate
      JOIN public.team_roster mine ON mine.team_id = teammate.team_id
      JOIN public.player_users pu ON pu.player_id = mine.player_id
      WHERE teammate.player_id = player_uuid
        AND pu.user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.is_rostered_on_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = team_uuid
      AND pu.user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.can_access_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.owns_team(team_uuid) OR public.is_rostered_on_team(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.is_group_member(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_conversation_members
    WHERE conversation_id = conversation_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.team_member_user_ids(team_uuid UUID)
RETURNS TABLE (user_id UUID)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id
  FROM public.teams t
  WHERE t.id = team_uuid
  UNION
  SELECT pu.user_id
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  WHERE tr.team_id = team_uuid;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_group_members(team_uuid UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  team_name TEXT;
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to open this team group';
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = team_uuid;
  IF team_name IS NULL THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  SELECT id INTO conversation_uuid
  FROM public.group_conversations
  WHERE team_id = team_uuid
    AND is_team_default = TRUE
  LIMIT 1;

  IF conversation_uuid IS NULL THEN
    INSERT INTO public.group_conversations (team_id, title, is_team_default, created_by)
    VALUES (team_uuid, team_name || ' group', TRUE, auth.uid())
    RETURNING id INTO conversation_uuid;
  END IF;

  INSERT INTO public.group_conversation_members (conversation_id, user_id)
  SELECT conversation_uuid, member.user_id
  FROM public.team_member_user_ids(team_uuid) AS member
  ON CONFLICT (conversation_id, user_id) DO NOTHING;

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_player_invite_preview(invite_token UUID)
RETURNS TABLE (
  id UUID,
  email VARCHAR,
  relationship VARCHAR,
  status VARCHAR,
  player_names TEXT,
  team_names TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    i.id,
    i.email,
    i.relationship,
    i.status,
    COALESCE((
      SELECT string_agg(p.first_name || ' ' || p.last_name, ', ' ORDER BY p.last_name, p.first_name)
      FROM public.player_invite_players ip
      JOIN public.players p ON p.id = ip.player_id
      WHERE ip.invite_id = i.id
    ), ''),
    COALESCE((
      SELECT string_agg(t.name, ', ' ORDER BY t.name)
      FROM public.player_invite_teams it
      JOIN public.teams t ON t.id = it.team_id
      WHERE it.invite_id = i.id
    ), '')
  FROM public.player_invites i
  WHERE i.token = invite_token;
$$;

CREATE OR REPLACE FUNCTION public.accept_player_invite(invite_token UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  invite_row public.player_invites%ROWTYPE;
  actor_email TEXT;
  linked_player UUID;
  linked_team UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to accept this invite';
  END IF;

  SELECT * INTO invite_row
  FROM public.player_invites
  WHERE token = invite_token
  FOR UPDATE;

  IF invite_row.id IS NULL THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;

  IF invite_row.status <> 'pending' THEN
    RAISE EXCEPTION 'This invite is no longer pending';
  END IF;

  SELECT email INTO actor_email
  FROM public.user_profiles
  WHERE id = auth.uid();

  IF lower(btrim(COALESCE(actor_email, ''))) <> lower(btrim(invite_row.email)) THEN
    RAISE EXCEPTION 'Sign in with the invited email address to accept';
  END IF;

  FOR linked_player IN
    SELECT player_id FROM public.player_invite_players WHERE invite_id = invite_row.id
  LOOP
    INSERT INTO public.player_users (player_id, user_id, relationship)
    VALUES (linked_player, auth.uid(), invite_row.relationship)
    ON CONFLICT (player_id, user_id) DO NOTHING;
  END LOOP;

  UPDATE public.user_profiles
  SET account_kind = 'player'
  WHERE id = auth.uid()
    AND account_kind = 'manager'
    AND NOT EXISTS (SELECT 1 FROM public.teams WHERE user_id = auth.uid())
    AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = auth.uid());

  UPDATE public.player_invites
  SET status = 'accepted',
      accepted_at = NOW(),
      accepted_by = auth.uid()
  WHERE id = invite_row.id;

  FOR linked_team IN
    SELECT DISTINCT tr.team_id
    FROM public.player_invite_players ip
    JOIN public.team_roster tr ON tr.player_id = ip.player_id
    WHERE ip.invite_id = invite_row.id
  LOOP
    PERFORM public.sync_team_group_members(linked_team);
  END LOOP;

  RETURN invite_row.id;
END;
$$;

DROP FUNCTION IF EXISTS public.get_roster_linked_users(UUID);
CREATE OR REPLACE FUNCTION public.get_roster_linked_users(player_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  relationship VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT pu.user_id, up.email, pu.relationship
  FROM public.player_users pu
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE pu.player_id = player_uuid
    AND (
      public.is_linked_to_player(player_uuid)
      OR public.manages_player(player_uuid)
    );
$$;

DROP FUNCTION IF EXISTS public.get_team_group_people(UUID);
CREATE OR REPLACE FUNCTION public.get_team_group_people(team_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  role_label TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id, up.email, 'Manager'::TEXT
  FROM public.teams t
  JOIN public.user_profiles up ON up.id = t.user_id
  WHERE t.id = team_uuid
    AND public.can_access_team(team_uuid)
  UNION
  SELECT pu.user_id, up.email, 'Roster'::TEXT
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE tr.team_id = team_uuid
    AND public.can_access_team(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.create_group_conversation(
  team_uuid UUID,
  conversation_title TEXT,
  member_ids UUID[]
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  member_id UUID;
  allowed UUID[];
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to start a group for this team';
  END IF;

  IF conversation_title IS NULL OR length(btrim(conversation_title)) = 0 THEN
    RAISE EXCEPTION 'Group title is required';
  END IF;

  SELECT array_agg(user_id) INTO allowed
  FROM public.team_member_user_ids(team_uuid);

  IF member_ids IS NULL OR array_length(member_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'Choose at least one other person';
  END IF;

  INSERT INTO public.group_conversations (team_id, title, is_team_default, created_by)
  VALUES (team_uuid, btrim(conversation_title), FALSE, auth.uid())
  RETURNING id INTO conversation_uuid;

  INSERT INTO public.group_conversation_members (conversation_id, user_id)
  VALUES (conversation_uuid, auth.uid())
  ON CONFLICT DO NOTHING;

  FOREACH member_id IN ARRAY member_ids
  LOOP
    IF member_id = auth.uid() THEN
      CONTINUE;
    END IF;
    IF allowed IS NULL OR NOT member_id = ANY (allowed) THEN
      RAISE EXCEPTION 'Group members must belong to this team';
    END IF;
    INSERT INTO public.group_conversation_members (conversation_id, user_id)
    VALUES (conversation_uuid, member_id)
    ON CONFLICT DO NOTHING;
  END LOOP;

  RETURN conversation_uuid;
END;
$$;

CREATE OR REPLACE VIEW public.group_conversation_list
WITH (security_invoker = true) AS
SELECT
  gc.id,
  gc.team_id,
  gc.title,
  gc.is_team_default,
  gc.created_by,
  gc.created_at,
  gc.updated_at,
  teams.name AS team_name,
  COALESCE(last_msg.message, '') AS last_message,
  COALESCE(last_msg.sent_at, gc.updated_at, gc.created_at) AS last_activity_at,
  (
    SELECT COUNT(*)
    FROM public.group_messages gm
    WHERE gm.conversation_id = gc.id
      AND gm.sender_user_id <> auth.uid()
      AND (
        members.last_read_at IS NULL
        OR gm.sent_at > members.last_read_at
      )
  ) AS unread_count
FROM public.group_conversations gc
JOIN public.teams ON teams.id = gc.team_id
JOIN public.group_conversation_members members
  ON members.conversation_id = gc.id
 AND members.user_id = auth.uid()
LEFT JOIN LATERAL (
  SELECT gm.message, gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = gc.id
  ORDER BY gm.sent_at DESC
  LIMIT 1
) last_msg ON TRUE;

ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_roster ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invite_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_invite_teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_conversation_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view linked or managed players" ON public.players;
CREATE POLICY "Users can view linked or managed players" ON public.players
  FOR SELECT USING (
    created_by = auth.uid()
    OR public.can_view_player(id)
  );

DROP POLICY IF EXISTS "Users can create players" ON public.players;
CREATE POLICY "Users can create players" ON public.players
  FOR INSERT WITH CHECK (created_by = auth.uid());

DROP POLICY IF EXISTS "Managers and linked users can update players" ON public.players;
CREATE POLICY "Managers and linked users can update players" ON public.players
  FOR UPDATE USING (
    created_by = auth.uid()
    OR public.is_linked_to_player(id)
    OR public.manages_player(id)
  );

DROP POLICY IF EXISTS "Team members can view roster" ON public.team_roster;
CREATE POLICY "Team members can view roster" ON public.team_roster
  FOR SELECT USING (public.can_access_team(team_id));

DROP POLICY IF EXISTS "Managers can add roster players" ON public.team_roster;
CREATE POLICY "Managers can add roster players" ON public.team_roster
  FOR INSERT WITH CHECK (public.owns_team(team_id));

DROP POLICY IF EXISTS "Managers can update roster players" ON public.team_roster;
CREATE POLICY "Managers can update roster players" ON public.team_roster
  FOR UPDATE USING (public.owns_team(team_id))
  WITH CHECK (public.owns_team(team_id));

DROP POLICY IF EXISTS "Managers can remove roster players" ON public.team_roster;
CREATE POLICY "Managers can remove roster players" ON public.team_roster
  FOR DELETE USING (public.owns_team(team_id));

DROP POLICY IF EXISTS "Users can view relevant player links" ON public.player_users;
CREATE POLICY "Users can view relevant player links" ON public.player_users
  FOR SELECT USING (
    user_id = auth.uid()
    OR public.is_linked_to_player(player_id)
    OR public.manages_player(player_id)
  );

DROP POLICY IF EXISTS "Users can view relevant invites" ON public.player_invites;
CREATE POLICY "Users can view relevant invites" ON public.player_invites
  FOR SELECT USING (
    invited_by = auth.uid()
    OR lower(email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
  );

DROP POLICY IF EXISTS "Users can create invites they are allowed to send" ON public.player_invites;
CREATE POLICY "Users can create invites they are allowed to send" ON public.player_invites
  FOR INSERT WITH CHECK (invited_by = auth.uid());

DROP POLICY IF EXISTS "Inviters can cancel pending invites" ON public.player_invites;
CREATE POLICY "Inviters can cancel pending invites" ON public.player_invites
  FOR UPDATE USING (invited_by = auth.uid())
  WITH CHECK (invited_by = auth.uid());

DROP POLICY IF EXISTS "Users can view invite players" ON public.player_invite_players;
CREATE POLICY "Users can view invite players" ON public.player_invite_players
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND (
          i.invited_by = auth.uid()
          OR lower(i.email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
        )
    )
  );

DROP POLICY IF EXISTS "Inviters can add invite players" ON public.player_invite_players;
CREATE POLICY "Inviters can add invite players" ON public.player_invite_players
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND i.invited_by = auth.uid()
    )
    AND (
      public.manages_player(player_id)
      OR public.is_linked_to_player(player_id)
    )
  );

DROP POLICY IF EXISTS "Users can view invite teams" ON public.player_invite_teams;
CREATE POLICY "Users can view invite teams" ON public.player_invite_teams
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND (
          i.invited_by = auth.uid()
          OR lower(i.email) = lower(COALESCE((SELECT email FROM public.user_profiles WHERE id = auth.uid()), ''))
        )
    )
  );

DROP POLICY IF EXISTS "Inviters can add invite teams" ON public.player_invite_teams;
CREATE POLICY "Inviters can add invite teams" ON public.player_invite_teams
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.player_invites i
      WHERE i.id = invite_id
        AND i.invited_by = auth.uid()
    )
    AND public.can_access_team(team_id)
  );

DROP POLICY IF EXISTS "Members can view group conversations" ON public.group_conversations;
CREATE POLICY "Members can view group conversations" ON public.group_conversations
  FOR SELECT USING (public.is_group_member(id) OR public.can_access_team(team_id));

DROP POLICY IF EXISTS "Members can view group members" ON public.group_conversation_members;
CREATE POLICY "Members can view group members" ON public.group_conversation_members
  FOR SELECT USING (public.is_group_member(conversation_id));

DROP POLICY IF EXISTS "Members can update own group membership" ON public.group_conversation_members;
CREATE POLICY "Members can update own group membership" ON public.group_conversation_members
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Members can view group messages" ON public.group_messages;
CREATE POLICY "Members can view group messages" ON public.group_messages
  FOR SELECT USING (public.is_group_member(conversation_id));

DROP POLICY IF EXISTS "Members can send group messages" ON public.group_messages;
CREATE POLICY "Members can send group messages" ON public.group_messages
  FOR INSERT WITH CHECK (
    sender_user_id = auth.uid()
    AND public.is_group_member(conversation_id)
  );

GRANT SELECT (
  id,
  email,
  first_name,
  last_name,
  phone,
  theme_preference,
  account_kind,
  created_at,
  updated_at
) ON public.user_profiles TO authenticated;

GRANT SELECT (
  id,
  first_name,
  last_name,
  created_by,
  created_at,
  updated_at
) ON public.players TO authenticated;
GRANT INSERT, UPDATE ON public.players TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.team_roster TO authenticated;
GRANT SELECT ON public.player_users TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.player_invites TO authenticated;
GRANT SELECT, INSERT ON public.player_invite_players TO authenticated;
GRANT SELECT, INSERT ON public.player_invite_teams TO authenticated;
GRANT SELECT ON public.group_conversations TO authenticated;
GRANT SELECT, UPDATE ON public.group_conversation_members TO authenticated;
GRANT SELECT, INSERT ON public.group_messages TO authenticated;
GRANT SELECT ON public.group_conversation_list TO authenticated;

REVOKE ALL ON FUNCTION public.is_linked_to_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manages_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_view_player(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_rostered_on_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_group_member(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.team_member_user_ids(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_team_group_members(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_player_invite_preview(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.accept_player_invite(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_roster_linked_users(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_group_people(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_group_conversation(UUID, TEXT, UUID[]) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_linked_to_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manages_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_player(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_rostered_on_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_group_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.team_member_user_ids(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_team_group_members(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_player_invite_preview(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.accept_player_invite(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_group_people(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_group_conversation(UUID, TEXT, UUID[]) TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'group_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.group_messages;
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- Manager roster modal (kept in sync with add_manager_roster_modal_migration.sql)
-- ---------------------------------------------------------------------------

-- Manager roster modal: player email, link-by-email, and unlink.
-- Additive only. Safe to re-run. Does not drop existing roster or invite data.

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS email VARCHAR(255);

CREATE INDEX IF NOT EXISTS idx_players_email ON public.players (lower(email));

-- Player email is for managers and linked accounts. Teammates still see names.
-- created_by is checked directly so INSERT ... RETURNING can see the new row.
DROP POLICY IF EXISTS "Users can view linked or managed players" ON public.players;
CREATE POLICY "Users can view linked or managed players" ON public.players
  FOR SELECT USING (
    created_by = auth.uid()
    OR public.can_view_player(id)
  );

REVOKE SELECT ON public.players FROM authenticated;
GRANT SELECT (
  id,
  first_name,
  last_name,
  created_by,
  created_at,
  updated_at
) ON public.players TO authenticated;
GRANT INSERT, UPDATE ON public.players TO authenticated;

CREATE OR REPLACE FUNCTION public.sync_team_group_members(team_uuid UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  team_name TEXT;
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to open this team group';
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = team_uuid;
  IF team_name IS NULL THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  SELECT id INTO conversation_uuid
  FROM public.group_conversations
  WHERE team_id = team_uuid
    AND is_team_default = TRUE
  LIMIT 1;

  IF conversation_uuid IS NULL THEN
    INSERT INTO public.group_conversations (team_id, title, is_team_default, created_by)
    VALUES (team_uuid, team_name || ' group', TRUE, auth.uid())
    RETURNING id INTO conversation_uuid;
  END IF;

  INSERT INTO public.group_conversation_members (conversation_id, user_id)
  SELECT conversation_uuid, member.user_id
  FROM public.team_member_user_ids(team_uuid) AS member
  ON CONFLICT (conversation_id, user_id) DO NOTHING;

  DELETE FROM public.group_conversation_members
  WHERE conversation_id = conversation_uuid
    AND user_id NOT IN (
      SELECT member.user_id
      FROM public.team_member_user_ids(team_uuid) AS member
    );

  RETURN conversation_uuid;
END;
$$;

DROP FUNCTION IF EXISTS public.get_manager_team_roster(UUID);
CREATE OR REPLACE FUNCTION public.get_manager_team_roster(team_uuid UUID)
RETURNS TABLE (
  roster_id UUID,
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  email VARCHAR,
  jersey_number VARCHAR,
  linked_users JSONB,
  pending_invites JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can open this roster';
  END IF;

  RETURN QUERY
  SELECT
    tr.id,
    p.id,
    p.first_name,
    p.last_name,
    p.email,
    tr.jersey_number,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'relationship', pu.relationship
        )
        ORDER BY up.email
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb),
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', i.id,
          'token', i.token,
          'email', i.email,
          'relationship', i.relationship,
          'status', i.status
        )
        ORDER BY i.created_at DESC
      )
      FROM public.player_invite_players ip
      JOIN public.player_invites i ON i.id = ip.invite_id
      WHERE ip.player_id = p.id
        AND i.status = 'pending'
    ), '[]'::jsonb)
  FROM public.team_roster tr
  JOIN public.players p ON p.id = tr.player_id
  WHERE tr.team_id = team_uuid
  ORDER BY p.last_name, p.first_name, tr.created_at;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_update_roster_player(
  team_uuid UUID,
  player_uuid UUID,
  first_name_text TEXT,
  last_name_text TEXT,
  email_text TEXT,
  jersey_text TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  roster_uuid UUID;
  normalized_email TEXT;
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can update this roster';
  END IF;

  SELECT id INTO roster_uuid
  FROM public.team_roster
  WHERE team_id = team_uuid
    AND player_id = player_uuid;

  IF roster_uuid IS NULL THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  IF first_name_text IS NULL OR length(btrim(first_name_text)) = 0 THEN
    RAISE EXCEPTION 'First name is required';
  END IF;
  IF last_name_text IS NULL OR length(btrim(last_name_text)) = 0 THEN
    RAISE EXCEPTION 'Last name is required';
  END IF;

  normalized_email := NULLIF(lower(btrim(COALESCE(email_text, ''))), '');

  UPDATE public.players
  SET first_name = btrim(first_name_text),
      last_name = btrim(last_name_text),
      email = normalized_email
  WHERE id = player_uuid;

  UPDATE public.team_roster
  SET jersey_number = NULLIF(btrim(COALESCE(jersey_text, '')), '')
  WHERE id = roster_uuid;

  RETURN roster_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_link_player_email(
  team_uuid UUID,
  player_uuid UUID,
  email_text TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  normalized_email TEXT;
  matched_user UUID;
  player_email TEXT;
  link_relationship TEXT;
  existing_invite public.player_invites%ROWTYPE;
  new_invite public.player_invites%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to link a user';
  END IF;

  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can link a user';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  normalized_email := lower(btrim(COALESCE(email_text, '')));
  IF normalized_email = '' OR position('@' IN normalized_email) = 0 THEN
    RAISE EXCEPTION 'Enter a valid email address';
  END IF;

  SELECT email INTO player_email
  FROM public.players
  WHERE id = player_uuid;

  link_relationship := CASE
    WHEN player_email IS NOT NULL AND lower(player_email) = normalized_email THEN 'player'
    ELSE 'guardian'
  END;

  SELECT id INTO matched_user
  FROM public.user_profiles
  WHERE lower(email) = normalized_email
  LIMIT 1;

  IF matched_user IS NOT NULL THEN
    INSERT INTO public.player_users (player_id, user_id, relationship)
    VALUES (player_uuid, matched_user, link_relationship)
    ON CONFLICT (player_id, user_id) DO NOTHING;

    UPDATE public.user_profiles
    SET account_kind = 'player'
    WHERE id = matched_user
      AND account_kind = 'manager'
      AND NOT EXISTS (SELECT 1 FROM public.teams WHERE user_id = matched_user)
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = matched_user);

    UPDATE public.player_invites i
    SET status = 'accepted',
        accepted_at = NOW(),
        accepted_by = matched_user
    WHERE i.status = 'pending'
      AND lower(i.email) = normalized_email
      AND EXISTS (
        SELECT 1
        FROM public.player_invite_players ip
        WHERE ip.invite_id = i.id
          AND ip.player_id = player_uuid
      );

    PERFORM public.sync_team_group_members(team_uuid);

    RETURN jsonb_build_object(
      'status', 'linked',
      'email', normalized_email,
      'user_id', matched_user
    );
  END IF;

  SELECT i.* INTO existing_invite
  FROM public.player_invites i
  JOIN public.player_invite_players ip ON ip.invite_id = i.id
  WHERE ip.player_id = player_uuid
    AND i.status = 'pending'
    AND lower(i.email) = normalized_email
  ORDER BY i.created_at DESC
  LIMIT 1;

  IF existing_invite.id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status', 'invited',
      'email', normalized_email,
      'invite_id', existing_invite.id,
      'token', existing_invite.token,
      'already_pending', TRUE
    );
  END IF;

  INSERT INTO public.player_invites (email, invited_by, relationship)
  VALUES (normalized_email, auth.uid(), link_relationship)
  RETURNING * INTO new_invite;

  INSERT INTO public.player_invite_players (invite_id, player_id)
  VALUES (new_invite.id, player_uuid);

  INSERT INTO public.player_invite_teams (invite_id, team_id)
  VALUES (new_invite.id, team_uuid);

  RETURN jsonb_build_object(
    'status', 'invited',
    'email', normalized_email,
    'invite_id', new_invite.id,
    'token', new_invite.token,
    'already_pending', FALSE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_unlink_player_user(
  team_uuid UUID,
  player_uuid UUID,
  linked_user_uuid UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  linked_team UUID;
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can remove a linked user';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  DELETE FROM public.player_users
  WHERE player_id = player_uuid
    AND user_id = linked_user_uuid;

  FOR linked_team IN
    SELECT DISTINCT team_id
    FROM public.team_roster
    WHERE player_id = player_uuid
  LOOP
    IF public.can_access_team(linked_team) THEN
      PERFORM public.sync_team_group_members(linked_team);
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.manager_remove_player_invite(
  team_uuid UUID,
  player_uuid UUID,
  invite_uuid UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can remove an invite';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = team_uuid AND player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this roster';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.player_invites i
    JOIN public.player_invite_players ip ON ip.invite_id = i.id
    WHERE i.id = invite_uuid
      AND ip.player_id = player_uuid
      AND i.status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;

  UPDATE public.player_invites
  SET status = 'cancelled'
  WHERE id = invite_uuid
    AND status = 'pending';
END;
$$;

REVOKE ALL ON FUNCTION public.get_manager_team_roster(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_update_roster_player(UUID, UUID, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_link_player_email(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_unlink_player_user(UUID, UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.manager_remove_player_invite(UUID, UUID, UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_manager_team_roster(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_update_roster_player(UUID, UUID, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_link_player_email(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_unlink_player_user(UUID, UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manager_remove_player_invite(UUID, UUID, UUID) TO authenticated;

-- Signed-in players and guardians join any pending roster invite sent to their email.
CREATE OR REPLACE FUNCTION public.claim_pending_player_invites()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  actor_email TEXT;
  invite_row public.player_invites%ROWTYPE;
  linked_player UUID;
  linked_team UUID;
  claimed INTEGER := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to join a roster';
  END IF;

  SELECT email INTO actor_email
  FROM public.user_profiles
  WHERE id = auth.uid();

  IF actor_email IS NULL OR btrim(actor_email) = '' THEN
    SELECT email INTO actor_email
    FROM auth.users
    WHERE id = auth.uid();
  END IF;

  actor_email := lower(btrim(COALESCE(actor_email, '')));
  IF actor_email = '' THEN
    RETURN 0;
  END IF;

  FOR invite_row IN
    SELECT *
    FROM public.player_invites
    WHERE status = 'pending'
      AND lower(btrim(email)) = actor_email
    FOR UPDATE
  LOOP
    FOR linked_player IN
      SELECT player_id FROM public.player_invite_players WHERE invite_id = invite_row.id
    LOOP
      INSERT INTO public.player_users (player_id, user_id, relationship)
      VALUES (linked_player, auth.uid(), invite_row.relationship)
      ON CONFLICT (player_id, user_id) DO NOTHING;
    END LOOP;

    UPDATE public.user_profiles
    SET account_kind = 'player'
    WHERE id = auth.uid()
      AND account_kind = 'manager'
      AND NOT EXISTS (SELECT 1 FROM public.teams WHERE user_id = auth.uid())
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = auth.uid());

    UPDATE public.player_invites
    SET status = 'accepted',
        accepted_at = NOW(),
        accepted_by = auth.uid()
    WHERE id = invite_row.id;

    FOR linked_team IN
      SELECT DISTINCT tr.team_id
      FROM public.player_invite_players ip
      JOIN public.team_roster tr ON tr.player_id = ip.player_id
      WHERE ip.invite_id = invite_row.id
    LOOP
      PERFORM public.sync_team_group_members(linked_team);
    END LOOP;

    claimed := claimed + 1;
  END LOOP;

  RETURN claimed;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_pending_player_invites() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_pending_player_invites() TO authenticated;

-- ---------------------------------------------------------------------------
-- Roster player details and direct messaging (kept in sync with add_roster_messaging_migration.sql)
-- ---------------------------------------------------------------------------

-- Roster player details and direct messaging.
-- Additive only. Safe to re-run. Does not drop existing teams, roster, or messages.

-- ---------------------------------------------------------------------------
-- Direct conversations between users
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.direct_conversations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_low UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  user_high UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT direct_conversations_ordered_users CHECK (user_low < user_high),
  UNIQUE (user_low, user_high)
);

CREATE TABLE IF NOT EXISTS public.direct_conversation_members (
  conversation_id UUID REFERENCES public.direct_conversations(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  last_read_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.direct_messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID REFERENCES public.direct_conversations(id) ON DELETE CASCADE NOT NULL,
  sender_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  message TEXT NOT NULL,
  sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT direct_messages_present CHECK (length(btrim(message)) > 0)
);

CREATE INDEX IF NOT EXISTS idx_direct_conversations_low ON public.direct_conversations(user_low);
CREATE INDEX IF NOT EXISTS idx_direct_conversations_high ON public.direct_conversations(user_high);
CREATE INDEX IF NOT EXISTS idx_direct_members_user ON public.direct_conversation_members(user_id);
CREATE INDEX IF NOT EXISTS idx_direct_messages_conversation ON public.direct_messages(conversation_id);

DROP TRIGGER IF EXISTS update_direct_conversations_updated_at ON public.direct_conversations;
CREATE TRIGGER update_direct_conversations_updated_at
  BEFORE UPDATE ON public.direct_conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- Access helpers
-- ---------------------------------------------------------------------------

DROP FUNCTION IF EXISTS public.user_display_name(UUID);
CREATE OR REPLACE FUNCTION public.user_display_name(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(btrim(concat_ws(' ', up.first_name, up.last_name)), ''),
    up.email,
    'TeamTango user'
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.is_rostered_on_team_as(team_uuid UUID, user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = team_uuid
      AND pu.user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.users_share_team(user_a UUID, user_b UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.teams t
    WHERE t.user_id IN (user_a, user_b)
      AND (
        (t.user_id = user_a AND public.is_rostered_on_team_as(t.id, user_b))
        OR (t.user_id = user_b AND public.is_rostered_on_team_as(t.id, user_a))
      )
  )
  OR EXISTS (
    SELECT 1
    FROM public.team_roster tr_a
    JOIN public.player_users pu_a ON pu_a.player_id = tr_a.player_id
    JOIN public.team_roster tr_b ON tr_b.team_id = tr_a.team_id
    JOIN public.player_users pu_b ON pu_b.player_id = tr_b.player_id
    WHERE pu_a.user_id = user_a
      AND pu_b.user_id = user_b
  );
$$;

CREATE OR REPLACE FUNCTION public.user_owns_any_team(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.teams WHERE user_id = user_uuid);
$$;

CREATE OR REPLACE FUNCTION public.user_owns_any_tournament(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.tournaments WHERE user_id = user_uuid);
$$;

CREATE OR REPLACE FUNCTION public.users_can_direct_message(user_a UUID, user_b UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT user_a IS NOT NULL
    AND user_b IS NOT NULL
    AND user_a <> user_b
    AND (
      public.users_share_team(user_a, user_b)
      OR (
        public.user_owns_any_team(user_a)
        AND public.user_owns_any_tournament(user_b)
      )
      OR (
        public.user_owns_any_tournament(user_a)
        AND public.user_owns_any_team(user_b)
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.is_direct_member(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.direct_conversation_members
    WHERE conversation_id = conversation_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.supervised_user_ids()
RETURNS TABLE (user_id UUID, player_id UUID, player_name TEXT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH my_players AS (
    SELECT pu.player_id
    FROM public.player_users pu
    WHERE pu.user_id = auth.uid()
      AND pu.relationship IN ('parent', 'guardian')
  ),
  player_logins AS (
    SELECT mp.player_id, pu.user_id
    FROM my_players mp
    JOIN public.player_users pu ON pu.player_id = mp.player_id
    WHERE pu.relationship = 'player'
      AND pu.user_id <> auth.uid()
  ),
  household AS (
    SELECT mp.player_id, pu.user_id
    FROM my_players mp
    JOIN public.player_users pu ON pu.player_id = mp.player_id
    WHERE pu.user_id <> auth.uid()
      AND NOT EXISTS (
        SELECT 1 FROM player_logins pl WHERE pl.player_id = mp.player_id
      )
  )
  SELECT DISTINCT ON (src.user_id)
    src.user_id,
    src.player_id,
    btrim(p.first_name || ' ' || p.last_name)
  FROM (
    SELECT * FROM player_logins
    UNION ALL
    SELECT * FROM household
  ) src
  JOIN public.players p ON p.id = src.player_id
  ORDER BY src.user_id, p.last_name, p.first_name;
$$;

CREATE OR REPLACE FUNCTION public.can_supervise_user(target_user UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.supervised_user_ids() s WHERE s.user_id = target_user
  );
$$;

CREATE OR REPLACE FUNCTION public.can_read_direct_conversation(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_direct_member(conversation_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.direct_conversation_members m
      WHERE m.conversation_id = conversation_uuid
        AND public.can_supervise_user(m.user_id)
    );
$$;

CREATE OR REPLACE FUNCTION public.can_read_group_conversation(conversation_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_group_member(conversation_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.group_conversation_members m
      WHERE m.conversation_id = conversation_uuid
        AND public.can_supervise_user(m.user_id)
    );
$$;

-- Teammates can see linked contacts so they can message a rostered player.
DROP FUNCTION IF EXISTS public.get_roster_linked_users(UUID);
CREATE OR REPLACE FUNCTION public.get_roster_linked_users(player_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  relationship VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT pu.user_id, up.email, pu.relationship
  FROM public.player_users pu
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE pu.player_id = player_uuid
    AND (
      public.is_linked_to_player(player_uuid)
      OR public.manages_player(player_uuid)
      OR public.can_view_player(player_uuid)
    );
$$;

DROP FUNCTION IF EXISTS public.get_roster_player_details(UUID, UUID);
CREATE OR REPLACE FUNCTION public.get_roster_player_details(team_uuid UUID, player_uuid UUID)
RETURNS TABLE (
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  jersey_number VARCHAR,
  player_email VARCHAR,
  linked_users JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to view this roster';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster roster_row
    WHERE roster_row.team_id = team_uuid AND roster_row.player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this team';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    tr.jersey_number,
    CASE
      WHEN public.owns_team(team_uuid) OR public.is_linked_to_player(p.id) THEN p.email
      ELSE NULL
    END,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'phone', up.phone,
          'first_name', up.first_name,
          'last_name', up.last_name,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id)
        )
        ORDER BY pu.relationship, up.email
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb)
  FROM public.players p
  JOIN public.team_roster tr ON tr.player_id = p.id AND tr.team_id = team_uuid
  WHERE p.id = player_uuid;
END;
$$;

DROP FUNCTION IF EXISTS public.get_direct_message_recipients(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_message_recipients(team_uuid UUID DEFAULT NULL)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  display_name TEXT,
  role_label TEXT,
  team_id UUID,
  team_name VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH team_people AS (
    SELECT
      t.user_id,
      t.id AS team_id,
      t.name AS team_name,
      'Manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
    UNION
    SELECT
      pu.user_id,
      t.id,
      t.name,
      CASE pu.relationship
        WHEN 'player' THEN 'Player'
        WHEN 'parent' THEN 'Parent'
        ELSE 'Guardian'
      END
    FROM public.teams t
    JOIN public.team_roster tr ON tr.team_id = t.id
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
  ),
  directors AS (
    SELECT DISTINCT
      tn.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Tournament director'::TEXT AS role_label
    FROM public.tournaments tn
    WHERE public.user_owns_any_team(auth.uid())
  ),
  managers AS (
    SELECT DISTINCT
      t.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Team manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.user_owns_any_tournament(auth.uid())
  ),
  combined AS (
    SELECT * FROM team_people
    UNION
    SELECT * FROM directors
    UNION
    SELECT * FROM managers
  )
  SELECT DISTINCT ON (c.user_id)
    c.user_id,
    up.email,
    public.user_display_name(c.user_id),
    c.role_label,
    c.team_id,
    c.team_name
  FROM combined c
  JOIN public.user_profiles up ON up.id = c.user_id
  WHERE c.user_id <> auth.uid()
    AND public.users_can_direct_message(auth.uid(), c.user_id)
  ORDER BY c.user_id, c.role_label;
$$;

CREATE OR REPLACE FUNCTION public.start_direct_conversation(other_user_uuid UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_uuid UUID;
  low_id UUID;
  high_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to send a message';
  END IF;

  IF NOT public.users_can_direct_message(auth.uid(), other_user_uuid) THEN
    RAISE EXCEPTION 'You can only message people allowed by your team or tournament role';
  END IF;

  IF auth.uid() < other_user_uuid THEN
    low_id := auth.uid();
    high_id := other_user_uuid;
  ELSE
    low_id := other_user_uuid;
    high_id := auth.uid();
  END IF;

  SELECT id INTO conversation_uuid
  FROM public.direct_conversations
  WHERE user_low = low_id AND user_high = high_id;

  IF conversation_uuid IS NULL THEN
    INSERT INTO public.direct_conversations (user_low, user_high, created_by)
    VALUES (low_id, high_id, auth.uid())
    RETURNING id INTO conversation_uuid;
  END IF;

  INSERT INTO public.direct_conversation_members (conversation_id, user_id)
  VALUES (conversation_uuid, auth.uid()), (conversation_uuid, other_user_uuid)
  ON CONFLICT DO NOTHING;

  RETURN conversation_uuid;
END;
$$;

DROP FUNCTION IF EXISTS public.get_direct_conversation_list();
CREATE OR REPLACE FUNCTION public.get_direct_conversation_list()
RETURNS TABLE (
  id UUID,
  other_user_id UUID,
  other_email VARCHAR,
  other_display_name TEXT,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  unread_count BIGINT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    dc.id,
    CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END,
    up.email,
    public.user_display_name(up.id),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    (
      SELECT COUNT(*)
      FROM public.direct_messages dm
      WHERE dm.conversation_id = dc.id
        AND dm.sender_user_id <> auth.uid()
        AND (members.last_read_at IS NULL OR dm.sent_at > members.last_read_at)
    ),
    dc.created_at
  FROM public.direct_conversations dc
  JOIN public.direct_conversation_members members
    ON members.conversation_id = dc.id
   AND members.user_id = auth.uid()
  JOIN public.user_profiles up
    ON up.id = CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at) DESC;
$$;

DROP FUNCTION IF EXISTS public.get_direct_messages(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_messages(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_direct_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this conversation';
  END IF;

  RETURN QUERY
  SELECT
    dm.id,
    dm.conversation_id,
    dm.sender_user_id,
    public.user_display_name(dm.sender_user_id),
    dm.message,
    dm.sent_at
  FROM public.direct_messages dm
  WHERE dm.conversation_id = conversation_uuid
  ORDER BY dm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_group_messages_for_reader(UUID);
CREATE OR REPLACE FUNCTION public.get_group_messages_for_reader(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_group_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this group';
  END IF;

  RETURN QUERY
  SELECT
    gm.id,
    gm.conversation_id,
    gm.sender_user_id,
    public.user_display_name(gm.sender_user_id),
    gm.message,
    gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = conversation_uuid
  ORDER BY gm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_supervised_message_threads();
CREATE OR REPLACE FUNCTION public.get_supervised_message_threads()
RETURNS TABLE (
  kind TEXT,
  id UUID,
  team_id UUID,
  team_name VARCHAR,
  title TEXT,
  player_id UUID,
  player_name TEXT,
  supervised_user_id UUID,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  can_send BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    'group'::TEXT,
    gc.id,
    gc.team_id,
    t.name,
    gc.title,
    s.player_id,
    s.player_name,
    s.user_id,
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, gc.updated_at, gc.created_at),
    public.is_group_member(gc.id)
  FROM public.supervised_user_ids() s
  JOIN public.group_conversation_members gmbr ON gmbr.user_id = s.user_id
  JOIN public.group_conversations gc ON gc.id = gmbr.conversation_id
  JOIN public.teams t ON t.id = gc.team_id
  LEFT JOIN LATERAL (
    SELECT gm.message, gm.sent_at
    FROM public.group_messages gm
    WHERE gm.conversation_id = gc.id
    ORDER BY gm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE

  UNION ALL

  SELECT
    'direct'::TEXT,
    dc.id,
    NULL::UUID,
    NULL::VARCHAR,
    public.user_display_name(
      CASE WHEN dc.user_low = s.user_id THEN dc.user_high ELSE dc.user_low END
    ),
    s.player_id,
    s.player_name,
    s.user_id,
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    public.is_direct_member(dc.id)
  FROM public.supervised_user_ids() s
  JOIN public.direct_conversations dc
    ON dc.user_low = s.user_id OR dc.user_high = s.user_id
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY 10 DESC;
$$;

CREATE OR REPLACE FUNCTION public.mark_direct_conversation_read(conversation_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.direct_conversation_members
  SET last_read_at = NOW()
  WHERE conversation_id = conversation_uuid
    AND user_id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.send_direct_message(conversation_uuid UUID, message_text TEXT)
RETURNS public.direct_messages
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  other_user UUID;
  inserted public.direct_messages;
BEGIN
  IF NOT public.is_direct_member(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to send in this conversation';
  END IF;

  SELECT CASE WHEN user_low = auth.uid() THEN user_high ELSE user_low END
    INTO other_user
  FROM public.direct_conversations
  WHERE id = conversation_uuid;

  IF other_user IS NULL OR NOT public.users_can_direct_message(auth.uid(), other_user) THEN
    RAISE EXCEPTION 'You can no longer message this person';
  END IF;

  IF message_text IS NULL OR length(btrim(message_text)) = 0 THEN
    RAISE EXCEPTION 'Message is required';
  END IF;

  INSERT INTO public.direct_messages (conversation_id, sender_user_id, message)
  VALUES (conversation_uuid, auth.uid(), btrim(message_text))
  RETURNING * INTO inserted;

  UPDATE public.direct_conversations
  SET updated_at = NOW()
  WHERE id = conversation_uuid;

  UPDATE public.direct_conversation_members
  SET last_read_at = NOW()
  WHERE conversation_id = conversation_uuid
    AND user_id = auth.uid();

  RETURN inserted;
END;
$$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

ALTER TABLE public.direct_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.direct_conversation_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.direct_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Readers can view direct conversations" ON public.direct_conversations;
CREATE POLICY "Readers can view direct conversations" ON public.direct_conversations
  FOR SELECT USING (public.can_read_direct_conversation(id));

DROP POLICY IF EXISTS "Readers can view direct members" ON public.direct_conversation_members;
CREATE POLICY "Readers can view direct members" ON public.direct_conversation_members
  FOR SELECT USING (public.can_read_direct_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can update own direct membership" ON public.direct_conversation_members;
CREATE POLICY "Members can update own direct membership" ON public.direct_conversation_members
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Readers can view direct messages" ON public.direct_messages;
CREATE POLICY "Readers can view direct messages" ON public.direct_messages
  FOR SELECT USING (public.can_read_direct_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can send direct messages" ON public.direct_messages;
CREATE POLICY "Members can send direct messages" ON public.direct_messages
  FOR INSERT WITH CHECK (
    sender_user_id = auth.uid()
    AND public.is_direct_member(conversation_id)
  );

DROP POLICY IF EXISTS "Members can view group messages" ON public.group_messages;
CREATE POLICY "Members can view group messages" ON public.group_messages
  FOR SELECT USING (public.can_read_group_conversation(conversation_id));

DROP POLICY IF EXISTS "Members can view group conversations" ON public.group_conversations;
CREATE POLICY "Members can view group conversations" ON public.group_conversations
  FOR SELECT USING (
    public.can_read_group_conversation(id)
    OR public.can_access_team(team_id)
  );

GRANT SELECT ON public.direct_conversations TO authenticated;
GRANT SELECT, UPDATE ON public.direct_conversation_members TO authenticated;
GRANT SELECT, INSERT ON public.direct_messages TO authenticated;

REVOKE ALL ON FUNCTION public.user_display_name(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.users_share_team(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_rostered_on_team_as(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.user_owns_any_team(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.user_owns_any_tournament(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.users_can_direct_message(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_direct_member(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.supervised_user_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_supervise_user(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_direct_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_group_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_roster_player_details(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_message_recipients(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_direct_conversation(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_conversation_list() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_direct_messages(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_group_messages_for_reader(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_supervised_message_threads() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mark_direct_conversation_read(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.send_direct_message(UUID, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.user_display_name(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.users_share_team(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_rostered_on_team_as(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_owns_any_team(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_owns_any_tournament(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.users_can_direct_message(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_direct_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.supervised_user_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_supervise_user(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_direct_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_group_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_player_details(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_message_recipients(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_direct_conversation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_conversation_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_messages(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_group_messages_for_reader(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_supervised_message_threads() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_direct_conversation_read(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_direct_message(UUID, TEXT) TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'direct_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.direct_messages;
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- Names and profile pictures (kept in sync with add_profile_avatars_migration.sql)
-- ---------------------------------------------------------------------------

-- Names and profile pictures for players and users.
-- Additive only. Safe to re-run. Does not drop existing roster or message data.

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;

GRANT SELECT (
  id,
  email,
  first_name,
  last_name,
  phone,
  theme_preference,
  account_kind,
  avatar_url,
  created_at,
  updated_at
) ON public.user_profiles TO authenticated;

GRANT SELECT (
  id,
  first_name,
  last_name,
  avatar_url,
  created_by,
  created_at,
  updated_at
) ON public.players TO authenticated;

DROP FUNCTION IF EXISTS public.user_display_name(UUID);
CREATE OR REPLACE FUNCTION public.user_display_name(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(btrim(concat_ws(' ', up.first_name, up.last_name)), ''),
    (
      SELECT NULLIF(btrim(concat_ws(' ', p.first_name, p.last_name)), '')
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
        AND pu.relationship = 'player'
      ORDER BY p.last_name, p.first_name
      LIMIT 1
    ),
    (
      SELECT NULLIF(btrim(concat_ws(' ', p.first_name, p.last_name)), '') || ' ' || pu.relationship
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
      ORDER BY p.last_name, p.first_name
      LIMIT 1
    ),
    CASE
      WHEN EXISTS (SELECT 1 FROM public.teams t WHERE t.user_id = up.id) THEN 'Team manager'
      WHEN EXISTS (SELECT 1 FROM public.tournaments tn WHERE tn.user_id = up.id) THEN 'Tournament director'
      ELSE 'TeamTango user'
    END
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.user_avatar_url(profile_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(up.avatar_url, ''),
    (
      SELECT NULLIF(p.avatar_url, '')
      FROM public.player_users pu
      JOIN public.players p ON p.id = pu.player_id
      WHERE pu.user_id = up.id
        AND pu.relationship = 'player'
        AND p.avatar_url IS NOT NULL
      LIMIT 1
    )
  )
  FROM public.user_profiles up
  WHERE up.id = profile_id;
$$;

CREATE OR REPLACE FUNCTION public.can_edit_player_photo(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.manages_player(player_uuid) OR public.is_linked_to_player(player_uuid);
$$;

CREATE OR REPLACE FUNCTION public.update_own_profile(
  first_name_text TEXT,
  last_name_text TEXT,
  avatar_url_text TEXT DEFAULT NULL
)
RETURNS public.user_profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  updated public.user_profiles;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to update your profile';
  END IF;

  UPDATE public.user_profiles
  SET first_name = NULLIF(btrim(COALESCE(first_name_text, '')), ''),
      last_name = NULLIF(btrim(COALESCE(last_name_text, '')), ''),
      avatar_url = CASE
        WHEN avatar_url_text IS NULL THEN avatar_url
        ELSE NULLIF(btrim(avatar_url_text), '')
      END
  WHERE id = auth.uid()
  RETURNING * INTO updated;

  RETURN updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_player_avatar(player_uuid UUID, avatar_url_text TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_edit_player_photo(player_uuid) THEN
    RAISE EXCEPTION 'Not allowed to update this player photo';
  END IF;

  UPDATE public.players
  SET avatar_url = NULLIF(btrim(COALESCE(avatar_url_text, '')), '')
  WHERE id = player_uuid;

  RETURN avatar_url_text;
END;
$$;

DROP FUNCTION IF EXISTS public.get_roster_linked_users(UUID);
CREATE OR REPLACE FUNCTION public.get_roster_linked_users(player_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  relationship VARCHAR,
  display_name TEXT,
  avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    pu.user_id,
    up.email,
    pu.relationship,
    public.user_display_name(pu.user_id),
    public.user_avatar_url(pu.user_id)
  FROM public.player_users pu
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE pu.player_id = player_uuid
    AND (
      public.is_linked_to_player(player_uuid)
      OR public.manages_player(player_uuid)
      OR public.can_view_player(player_uuid)
    );
$$;

DROP FUNCTION IF EXISTS public.get_team_group_people(UUID);
CREATE OR REPLACE FUNCTION public.get_team_group_people(team_uuid UUID)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  role_label TEXT,
  display_name TEXT,
  avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.user_id, up.email, 'Manager'::TEXT, public.user_display_name(t.user_id), public.user_avatar_url(t.user_id)
  FROM public.teams t
  JOIN public.user_profiles up ON up.id = t.user_id
  WHERE t.id = team_uuid
    AND public.can_access_team(team_uuid)
  UNION
  SELECT
    pu.user_id,
    up.email,
    CASE pu.relationship
      WHEN 'player' THEN 'Player'
      WHEN 'parent' THEN 'Parent'
      ELSE 'Guardian'
    END,
    public.user_display_name(pu.user_id),
    public.user_avatar_url(pu.user_id)
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
  JOIN public.user_profiles up ON up.id = pu.user_id
  WHERE tr.team_id = team_uuid
    AND public.can_access_team(team_uuid);
$$;

DROP FUNCTION IF EXISTS public.get_manager_team_roster(UUID);
CREATE OR REPLACE FUNCTION public.get_manager_team_roster(team_uuid UUID)
RETURNS TABLE (
  roster_id UUID,
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  email VARCHAR,
  jersey_number VARCHAR,
  avatar_url TEXT,
  linked_users JSONB,
  pending_invites JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.owns_team(team_uuid) THEN
    RAISE EXCEPTION 'Only the team manager can open this roster';
  END IF;

  RETURN QUERY
  SELECT
    tr.id,
    p.id,
    p.first_name,
    p.last_name,
    p.email,
    tr.jersey_number,
    p.avatar_url,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id),
          'avatar_url', public.user_avatar_url(pu.user_id)
        )
        ORDER BY public.user_display_name(pu.user_id)
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb),
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', i.id,
          'token', i.token,
          'email', i.email,
          'relationship', i.relationship,
          'status', i.status
        )
        ORDER BY i.created_at DESC
      )
      FROM public.player_invite_players ip
      JOIN public.player_invites i ON i.id = ip.invite_id
      WHERE ip.player_id = p.id
        AND i.status = 'pending'
    ), '[]'::jsonb)
  FROM public.team_roster tr
  JOIN public.players p ON p.id = tr.player_id
  WHERE tr.team_id = team_uuid
  ORDER BY p.last_name, p.first_name, tr.created_at;
END;
$$;

DROP FUNCTION IF EXISTS public.get_roster_player_details(UUID, UUID);
CREATE OR REPLACE FUNCTION public.get_roster_player_details(team_uuid UUID, player_uuid UUID)
RETURNS TABLE (
  player_id UUID,
  first_name VARCHAR,
  last_name VARCHAR,
  jersey_number VARCHAR,
  player_email VARCHAR,
  avatar_url TEXT,
  linked_users JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'Not allowed to view this roster';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster roster_row
    WHERE roster_row.team_id = team_uuid AND roster_row.player_id = player_uuid
  ) THEN
    RAISE EXCEPTION 'Player is not on this team';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    tr.jersey_number,
    CASE
      WHEN public.owns_team(team_uuid) OR public.is_linked_to_player(p.id) THEN p.email
      ELSE NULL
    END,
    p.avatar_url,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'user_id', pu.user_id,
          'email', up.email,
          'phone', up.phone,
          'first_name', up.first_name,
          'last_name', up.last_name,
          'relationship', pu.relationship,
          'display_name', public.user_display_name(pu.user_id),
          'avatar_url', public.user_avatar_url(pu.user_id)
        )
        ORDER BY pu.relationship, public.user_display_name(pu.user_id)
      )
      FROM public.player_users pu
      JOIN public.user_profiles up ON up.id = pu.user_id
      WHERE pu.player_id = p.id
    ), '[]'::jsonb)
  FROM public.players p
  JOIN public.team_roster tr ON tr.player_id = p.id AND tr.team_id = team_uuid
  WHERE p.id = player_uuid;
END;
$$;

DROP FUNCTION IF EXISTS public.get_direct_message_recipients(UUID);
DROP FUNCTION IF EXISTS public.get_direct_message_recipients(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_message_recipients(team_uuid UUID DEFAULT NULL)
RETURNS TABLE (
  user_id UUID,
  email VARCHAR,
  display_name TEXT,
  avatar_url TEXT,
  role_label TEXT,
  team_id UUID,
  team_name VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH team_people AS (
    SELECT
      t.user_id,
      t.id AS team_id,
      t.name AS team_name,
      'Manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
    UNION
    SELECT
      pu.user_id,
      t.id,
      t.name,
      CASE pu.relationship
        WHEN 'player' THEN 'Player'
        WHEN 'parent' THEN 'Parent'
        ELSE 'Guardian'
      END
    FROM public.teams t
    JOIN public.team_roster tr ON tr.team_id = t.id
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE public.can_access_team(t.id)
      AND (team_uuid IS NULL OR t.id = team_uuid)
  ),
  directors AS (
    SELECT DISTINCT
      tn.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Tournament director'::TEXT AS role_label
    FROM public.tournaments tn
    WHERE public.user_owns_any_team(auth.uid())
  ),
  managers AS (
    SELECT DISTINCT
      t.user_id,
      NULL::UUID AS team_id,
      NULL::VARCHAR AS team_name,
      'Team manager'::TEXT AS role_label
    FROM public.teams t
    WHERE public.user_owns_any_tournament(auth.uid())
  ),
  combined AS (
    SELECT * FROM team_people
    UNION
    SELECT * FROM directors
    UNION
    SELECT * FROM managers
  )
  SELECT DISTINCT ON (c.user_id)
    c.user_id,
    up.email,
    public.user_display_name(c.user_id),
    public.user_avatar_url(c.user_id),
    c.role_label,
    c.team_id,
    c.team_name
  FROM combined c
  JOIN public.user_profiles up ON up.id = c.user_id
  WHERE c.user_id <> auth.uid()
    AND public.users_can_direct_message(auth.uid(), c.user_id)
  ORDER BY c.user_id, c.role_label;
$$;

DROP FUNCTION IF EXISTS public.get_direct_conversation_list();
CREATE OR REPLACE FUNCTION public.get_direct_conversation_list()
RETURNS TABLE (
  id UUID,
  other_user_id UUID,
  other_email VARCHAR,
  other_display_name TEXT,
  other_avatar_url TEXT,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  unread_count BIGINT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    dc.id,
    CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END,
    up.email,
    public.user_display_name(up.id),
    public.user_avatar_url(up.id),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    (
      SELECT COUNT(*)
      FROM public.direct_messages dm
      WHERE dm.conversation_id = dc.id
        AND dm.sender_user_id <> auth.uid()
        AND (members.last_read_at IS NULL OR dm.sent_at > members.last_read_at)
    ),
    dc.created_at
  FROM public.direct_conversations dc
  JOIN public.direct_conversation_members members
    ON members.conversation_id = dc.id
   AND members.user_id = auth.uid()
  JOIN public.user_profiles up
    ON up.id = CASE WHEN dc.user_low = auth.uid() THEN dc.user_high ELSE dc.user_low END
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at) DESC;
$$;

DROP FUNCTION IF EXISTS public.get_direct_messages(UUID);
DROP FUNCTION IF EXISTS public.get_direct_messages(UUID);
CREATE OR REPLACE FUNCTION public.get_direct_messages(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  sender_avatar_url TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_direct_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this conversation';
  END IF;

  RETURN QUERY
  SELECT
    dm.id,
    dm.conversation_id,
    dm.sender_user_id,
    public.user_display_name(dm.sender_user_id),
    public.user_avatar_url(dm.sender_user_id),
    dm.message,
    dm.sent_at
  FROM public.direct_messages dm
  WHERE dm.conversation_id = conversation_uuid
  ORDER BY dm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_group_messages_for_reader(UUID);
DROP FUNCTION IF EXISTS public.get_group_messages_for_reader(UUID);
CREATE OR REPLACE FUNCTION public.get_group_messages_for_reader(conversation_uuid UUID)
RETURNS TABLE (
  id UUID,
  conversation_id UUID,
  sender_user_id UUID,
  sender_display_name TEXT,
  sender_avatar_url TEXT,
  message TEXT,
  sent_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_read_group_conversation(conversation_uuid) THEN
    RAISE EXCEPTION 'Not allowed to read this group';
  END IF;

  RETURN QUERY
  SELECT
    gm.id,
    gm.conversation_id,
    gm.sender_user_id,
    public.user_display_name(gm.sender_user_id),
    public.user_avatar_url(gm.sender_user_id),
    gm.message,
    gm.sent_at
  FROM public.group_messages gm
  WHERE gm.conversation_id = conversation_uuid
  ORDER BY gm.sent_at ASC;
END;
$$;

DROP FUNCTION IF EXISTS public.get_supervised_message_threads();
DROP FUNCTION IF EXISTS public.get_supervised_message_threads();
CREATE OR REPLACE FUNCTION public.get_supervised_message_threads()
RETURNS TABLE (
  kind TEXT,
  id UUID,
  team_id UUID,
  team_name VARCHAR,
  title TEXT,
  player_id UUID,
  player_name TEXT,
  supervised_user_id UUID,
  avatar_url TEXT,
  last_message TEXT,
  last_activity_at TIMESTAMPTZ,
  can_send BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    'group'::TEXT,
    gc.id,
    gc.team_id,
    t.name,
    gc.title,
    s.player_id,
    s.player_name,
    s.user_id,
    (
      SELECT p.avatar_url FROM public.players p WHERE p.id = s.player_id
    ),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, gc.updated_at, gc.created_at),
    public.is_group_member(gc.id)
  FROM public.supervised_user_ids() s
  JOIN public.group_conversation_members gmbr ON gmbr.user_id = s.user_id
  JOIN public.group_conversations gc ON gc.id = gmbr.conversation_id
  JOIN public.teams t ON t.id = gc.team_id
  LEFT JOIN LATERAL (
    SELECT gm.message, gm.sent_at
    FROM public.group_messages gm
    WHERE gm.conversation_id = gc.id
    ORDER BY gm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE

  UNION ALL

  SELECT
    'direct'::TEXT,
    dc.id,
    NULL::UUID,
    NULL::VARCHAR,
    public.user_display_name(
      CASE WHEN dc.user_low = s.user_id THEN dc.user_high ELSE dc.user_low END
    ),
    s.player_id,
    s.player_name,
    s.user_id,
    public.user_avatar_url(
      CASE WHEN dc.user_low = s.user_id THEN dc.user_high ELSE dc.user_low END
    ),
    COALESCE(last_msg.message, ''),
    COALESCE(last_msg.sent_at, dc.updated_at, dc.created_at),
    public.is_direct_member(dc.id)
  FROM public.supervised_user_ids() s
  JOIN public.direct_conversations dc
    ON dc.user_low = s.user_id OR dc.user_high = s.user_id
  LEFT JOIN LATERAL (
    SELECT dm.message, dm.sent_at
    FROM public.direct_messages dm
    WHERE dm.conversation_id = dc.id
    ORDER BY dm.sent_at DESC
    LIMIT 1
  ) last_msg ON TRUE
  ORDER BY 11 DESC;
$$;

INSERT INTO storage.buckets (id, name, public)
VALUES ('profile-avatars', 'profile-avatars', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Anyone can view profile avatars" ON storage.objects;
CREATE POLICY "Anyone can view profile avatars"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'profile-avatars');

DROP POLICY IF EXISTS "Users can upload own profile avatar" ON storage.objects;
CREATE POLICY "Users can upload own profile avatar"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'users'
  AND (storage.foldername(name))[2] = auth.uid()::text
);

DROP POLICY IF EXISTS "Users can update own profile avatar" ON storage.objects;
CREATE POLICY "Users can update own profile avatar"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'users'
  AND (storage.foldername(name))[2] = auth.uid()::text
);

DROP POLICY IF EXISTS "Users can upload player avatars they can edit" ON storage.objects;
CREATE POLICY "Users can upload player avatars they can edit"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'players'
  AND public.can_edit_player_photo(((storage.foldername(name))[2])::uuid)
);

DROP POLICY IF EXISTS "Users can update player avatars they can edit" ON storage.objects;
CREATE POLICY "Users can update player avatars they can edit"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'profile-avatars'
  AND (storage.foldername(name))[1] = 'players'
  AND public.can_edit_player_photo(((storage.foldername(name))[2])::uuid)
);

REVOKE ALL ON FUNCTION public.user_avatar_url(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_edit_player_photo(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_own_profile(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_player_avatar(UUID, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.user_display_name(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_avatar_url(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_edit_player_photo(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_own_profile(TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_player_avatar(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_linked_users(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_group_people(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_manager_team_roster(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_roster_player_details(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_message_recipients(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_conversation_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_direct_messages(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_group_messages_for_reader(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_supervised_message_threads() TO authenticated;
-- Assignment roles, staff, join codes, guardian flag, and personal hide.
-- Safe to re-run.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS join_code VARCHAR(12),
  ADD COLUMN IF NOT EXISTS requires_guardian BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS requires_guardian_confirmed BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.tournaments
  ADD COLUMN IF NOT EXISTS join_code VARCHAR(12);

ALTER TABLE public.tournaments
  ADD COLUMN IF NOT EXISTS event_kind VARCHAR(20) NOT NULL DEFAULT 'tournament';

ALTER TABLE public.tournaments
  DROP CONSTRAINT IF EXISTS tournaments_event_kind;

ALTER TABLE public.tournaments
  ADD CONSTRAINT tournaments_event_kind CHECK (event_kind IN ('tournament', 'training'));

CREATE TABLE IF NOT EXISTS public.team_staff (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  role VARCHAR(20) NOT NULL CHECK (role IN ('director', 'manager', 'coach')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.tournament_staff (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  role VARCHAR(20) NOT NULL CHECK (role IN ('director', 'staff')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (tournament_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.staff_invites (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE,
  email VARCHAR(255) NOT NULL,
  role VARCHAR(20) NOT NULL,
  token UUID DEFAULT gen_random_uuid() NOT NULL UNIQUE,
  invited_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'cancelled')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT staff_invite_target CHECK (
    (team_id IS NOT NULL AND tournament_id IS NULL AND role IN ('director', 'manager', 'coach'))
    OR (tournament_id IS NOT NULL AND team_id IS NULL AND role IN ('director', 'staff'))
  )
);

CREATE TABLE IF NOT EXISTS public.team_join_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  requested_role VARCHAR(20) NOT NULL CHECK (requested_role IN ('player', 'guardian')),
  player_first_name VARCHAR(100),
  player_last_name VARCHAR(100),
  status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'declined')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.assignment_hides (
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  assignment_kind VARCHAR(20) NOT NULL CHECK (assignment_kind IN ('team', 'tournament')),
  assignment_id UUID NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (user_id, assignment_kind, assignment_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_teams_join_code ON public.teams(join_code);
CREATE UNIQUE INDEX IF NOT EXISTS idx_tournaments_join_code ON public.tournaments(join_code);
CREATE INDEX IF NOT EXISTS idx_team_staff_user ON public.team_staff(user_id);
CREATE INDEX IF NOT EXISTS idx_tournament_staff_user ON public.tournament_staff(user_id);

DO $$
DECLARE
  constraint_name TEXT;
BEGIN
  FOR constraint_name IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'team_staff'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%role%'
  LOOP
    EXECUTE format('ALTER TABLE public.team_staff DROP CONSTRAINT %I', constraint_name);
  END LOOP;
END $$;
ALTER TABLE public.team_staff
  ADD CONSTRAINT team_staff_role_check CHECK (role IN ('director', 'manager', 'coach'));

CREATE OR REPLACE FUNCTION public.generate_join_code()
RETURNS VARCHAR
LANGUAGE plpgsql
AS $$
DECLARE
  candidate VARCHAR(8);
BEGIN
  LOOP
    candidate := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.teams WHERE join_code = candidate)
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE join_code = candidate);
  END LOOP;
  RETURN candidate;
END;
$$;

UPDATE public.teams
SET join_code = public.generate_join_code()
WHERE join_code IS NULL;

UPDATE public.tournaments
SET join_code = public.generate_join_code()
WHERE join_code IS NULL;

UPDATE public.teams
SET requires_guardian = CASE
  WHEN age_group ~* '(18\+|u21|senior|varsity)' THEN FALSE
  ELSE TRUE
END
WHERE requires_guardian_confirmed = FALSE;

INSERT INTO public.team_staff (team_id, user_id, role)
SELECT id, user_id, 'manager'
FROM public.teams
WHERE user_id IS NOT NULL
ON CONFLICT (team_id, user_id) DO NOTHING;

INSERT INTO public.tournament_staff (tournament_id, user_id, role)
SELECT id, user_id, 'director'
FROM public.tournaments
ON CONFLICT (tournament_id, user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.ensure_team_assignment_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.join_code IS NULL THEN
    NEW.join_code := public.generate_join_code();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS teams_assignment_defaults ON public.teams;
CREATE TRIGGER teams_assignment_defaults
BEFORE INSERT ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.ensure_team_assignment_defaults();

CREATE OR REPLACE FUNCTION public.ensure_tournament_assignment_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.join_code IS NULL THEN
    NEW.join_code := public.generate_join_code();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournaments_assignment_defaults ON public.tournaments;
CREATE TRIGGER tournaments_assignment_defaults
BEFORE INSERT ON public.tournaments
FOR EACH ROW
EXECUTE FUNCTION public.ensure_tournament_assignment_defaults();

CREATE OR REPLACE FUNCTION public.add_creator_as_team_manager()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.user_id IS NOT NULL THEN
    INSERT INTO public.team_staff (team_id, user_id, role)
    VALUES (NEW.id, NEW.user_id, 'director')
    ON CONFLICT (team_id, user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS teams_add_creator_staff ON public.teams;
CREATE TRIGGER teams_add_creator_staff
AFTER INSERT ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.add_creator_as_team_manager();

CREATE OR REPLACE FUNCTION public.add_creator_as_tournament_director()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.tournament_staff (tournament_id, user_id, role)
  VALUES (NEW.id, NEW.user_id, 'director')
  ON CONFLICT (tournament_id, user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournaments_add_creator_staff ON public.tournaments;
CREATE TRIGGER tournaments_add_creator_staff
AFTER INSERT ON public.tournaments
FOR EACH ROW
EXECUTE FUNCTION public.add_creator_as_tournament_director();

CREATE OR REPLACE FUNCTION public.is_team_manager(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE team_id = team_uuid
      AND user_id = auth.uid()
      AND role IN ('director', 'manager')
  ) OR EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_team_staff(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_team_manager(team_uuid) OR EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE team_id = team_uuid
      AND user_id = auth.uid()
      AND role = 'coach'
  );
$$;

CREATE OR REPLACE FUNCTION public.owns_team(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_team_staff(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.is_tournament_director(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_staff
    WHERE tournament_id = tournament_uuid
      AND user_id = auth.uid()
      AND role = 'director'
  ) OR EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_tournament_staff(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_tournament_director(tournament_uuid) OR EXISTS (
    SELECT 1 FROM public.tournament_staff
    WHERE tournament_id = tournament_uuid
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_tournament_owner(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_tournament_staff(tournament_uuid);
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
  WHERE public.is_team_staff(t.id);
$$;

DROP POLICY IF EXISTS "Users can manage own teams" ON public.teams;
CREATE POLICY "Users can manage own teams" ON public.teams
  FOR ALL USING (public.is_team_staff(id))
  WITH CHECK (public.is_team_staff(id) OR auth.uid() = user_id);

DROP POLICY IF EXISTS "Team owners can manage availability" ON public.team_availability;
CREATE POLICY "Team owners can manage availability" ON public.team_availability
  FOR ALL USING (public.is_team_staff(team_id))
  WITH CHECK (public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Team owners can manage games" ON public.team_games;
CREATE POLICY "Team owners can manage games" ON public.team_games
  FOR ALL USING (public.is_team_staff(team_id))
  WITH CHECK (public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Owners can view own tournaments" ON public.tournaments;
CREATE POLICY "Owners can view own tournaments" ON public.tournaments
  FOR SELECT USING (public.is_tournament_staff(id));

DROP POLICY IF EXISTS "Owners can manage tournaments" ON public.tournaments;
CREATE POLICY "Owners can manage tournaments" ON public.tournaments
  FOR ALL USING (public.is_tournament_staff(id))
  WITH CHECK (public.is_tournament_staff(id) OR auth.uid() = user_id);

ALTER TABLE public.team_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_join_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assignment_hides ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Team members can view staff" ON public.team_staff;
CREATE POLICY "Team members can view staff" ON public.team_staff
  FOR SELECT USING (public.can_access_team(team_id) OR public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Team staff can manage staff" ON public.team_staff;
CREATE POLICY "Team staff can manage staff" ON public.team_staff
  FOR ALL USING (public.is_team_staff(team_id))
  WITH CHECK (public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Tournament staff can view staff" ON public.tournament_staff;
CREATE POLICY "Tournament staff can view staff" ON public.tournament_staff
  FOR SELECT USING (public.is_tournament_staff(tournament_id));

DROP POLICY IF EXISTS "Tournament staff can manage staff" ON public.tournament_staff;
CREATE POLICY "Tournament staff can manage staff" ON public.tournament_staff
  FOR ALL USING (public.is_tournament_staff(tournament_id))
  WITH CHECK (public.is_tournament_staff(tournament_id));

DROP POLICY IF EXISTS "Staff can view invites" ON public.staff_invites;
CREATE POLICY "Staff can view invites" ON public.staff_invites
  FOR SELECT USING (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
    OR email = lower(auth.jwt() ->> 'email')
  );

DROP POLICY IF EXISTS "Staff can create invites" ON public.staff_invites;
CREATE POLICY "Staff can create invites" ON public.staff_invites
  FOR INSERT WITH CHECK (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
  );

DROP POLICY IF EXISTS "Staff can update invites" ON public.staff_invites;
CREATE POLICY "Staff can update invites" ON public.staff_invites
  FOR UPDATE USING (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
  );

DROP POLICY IF EXISTS "Users can view own join requests" ON public.team_join_requests;
CREATE POLICY "Users can view own join requests" ON public.team_join_requests
  FOR SELECT USING (user_id = auth.uid() OR public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Users can create own join requests" ON public.team_join_requests;
CREATE POLICY "Users can create own join requests" ON public.team_join_requests
  FOR INSERT WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Staff can update join requests" ON public.team_join_requests;
CREATE POLICY "Staff can update join requests" ON public.team_join_requests
  FOR UPDATE USING (public.is_team_staff(team_id));

DROP POLICY IF EXISTS "Users manage own assignment hides" ON public.assignment_hides;
CREATE POLICY "Users manage own assignment hides" ON public.assignment_hides
  FOR ALL USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.prevent_non_manager_team_deactivate()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF (NEW.active IS DISTINCT FROM OLD.active OR NEW.status IS DISTINCT FROM OLD.status)
     AND NOT public.is_team_staff(NEW.id) THEN
    RAISE EXCEPTION 'Only team staff can deactivate or reactivate this team';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS teams_manager_deactivate ON public.teams;
CREATE TRIGGER teams_manager_deactivate
BEFORE UPDATE ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.prevent_non_manager_team_deactivate();

CREATE OR REPLACE FUNCTION public.prevent_removing_last_or_other_manager()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Service-role cleanup and team deletion have no signed-in manager.
  -- App users still cannot remove the last director, or a director or manager
  -- unless they have manager permissions. A director has those permissions.
  IF auth.uid() IS NULL THEN
    RETURN OLD;
  END IF;
  IF OLD.role = 'director' AND NOT EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE team_id = OLD.team_id
      AND user_id = auth.uid()
      AND role = 'director'
  ) AND NOT EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = OLD.team_id
      AND user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Only a team director can remove another director';
  END IF;
  IF OLD.role = 'director' AND (
    SELECT count(*) FROM public.team_staff
    WHERE team_id = OLD.team_id AND role = 'director'
  ) <= 1 THEN
    RAISE EXCEPTION 'A team needs at least one director';
  END IF;
  IF OLD.role = 'manager' AND NOT public.is_team_manager(OLD.team_id) THEN
    RAISE EXCEPTION 'Only a team manager can remove another manager';
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS team_staff_protect_managers ON public.team_staff;
CREATE TRIGGER team_staff_protect_managers
BEFORE DELETE ON public.team_staff
FOR EACH ROW
EXECUTE FUNCTION public.prevent_removing_last_or_other_manager();

CREATE OR REPLACE FUNCTION public.lookup_team_by_join_code(code_text TEXT)
RETURNS TABLE (
  id UUID,
  name VARCHAR,
  sport_name VARCHAR,
  age_group VARCHAR,
  skill_level VARCHAR,
  city VARCHAR,
  state VARCHAR,
  requires_guardian BOOLEAN,
  logo_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.id, t.name, s.name, t.age_group, t.skill_level, t.city, t.state, t.requires_guardian, t.logo_url
  FROM public.teams t
  LEFT JOIN public.sports s ON s.id = t.sport_id
  WHERE t.join_code = upper(trim(code_text))
    AND t.active = TRUE
    AND t.listing_status = 'official';
$$;

CREATE OR REPLACE FUNCTION public.request_team_join(
  code_text TEXT,
  role_text TEXT,
  first_name_text TEXT DEFAULT NULL,
  last_name_text TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row public.teams%ROWTYPE;
  request_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to join a team';
  END IF;
  IF role_text NOT IN ('player', 'guardian') THEN
    RAISE EXCEPTION 'Join as a player or guardian';
  END IF;

  SELECT * INTO team_row
  FROM public.teams
  WHERE join_code = upper(trim(code_text))
    AND active = TRUE
    AND listing_status = 'official';

  IF team_row.id IS NULL THEN
    RAISE EXCEPTION 'No active team uses that ID';
  END IF;
  IF public.is_team_staff(team_row.id) OR public.is_rostered_on_team(team_row.id) THEN
    RAISE EXCEPTION 'You already belong to this team';
  END IF;
  IF team_row.requires_guardian AND role_text = 'player' THEN
    RAISE EXCEPTION 'This team requires a guardian to join';
  END IF;

  INSERT INTO public.team_join_requests (
    team_id, user_id, requested_role, player_first_name, player_last_name, status
  ) VALUES (
    team_row.id, auth.uid(), role_text, nullif(trim(first_name_text), ''), nullif(trim(last_name_text), ''), 'pending'
  )
  ON CONFLICT (team_id, user_id) DO UPDATE
    SET requested_role = EXCLUDED.requested_role,
        player_first_name = EXCLUDED.player_first_name,
        player_last_name = EXCLUDED.player_last_name,
        status = 'pending'
  RETURNING id INTO request_id;

  RETURN request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.review_team_join_request(request_uuid UUID, approve BOOLEAN)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  request_row public.team_join_requests%ROWTYPE;
  new_player_id UUID;
  profile_row public.user_profiles%ROWTYPE;
BEGIN
  SELECT * INTO request_row FROM public.team_join_requests WHERE id = request_uuid;
  IF request_row.id IS NULL THEN
    RAISE EXCEPTION 'Join request not found';
  END IF;
  IF NOT public.is_team_staff(request_row.team_id) THEN
    RAISE EXCEPTION 'Only team staff can review join requests';
  END IF;

  IF NOT approve THEN
    UPDATE public.team_join_requests SET status = 'declined' WHERE id = request_uuid;
    RETURN;
  END IF;

  SELECT * INTO profile_row FROM public.user_profiles WHERE id = request_row.user_id;

  INSERT INTO public.players (first_name, last_name, created_by)
  VALUES (
    COALESCE(request_row.player_first_name, profile_row.first_name, 'Player'),
    COALESCE(request_row.player_last_name, profile_row.last_name, 'Roster'),
    request_row.user_id
  )
  RETURNING id INTO new_player_id;

  INSERT INTO public.team_roster (team_id, player_id)
  VALUES (request_row.team_id, new_player_id);

  INSERT INTO public.player_users (player_id, user_id, relationship)
  VALUES (
    new_player_id,
    request_row.user_id,
    CASE WHEN request_row.requested_role = 'guardian' THEN 'guardian' ELSE 'player' END
  )
  ON CONFLICT DO NOTHING;

  UPDATE public.team_join_requests SET status = 'approved' WHERE id = request_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_pending_staff_invites()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  invite_row public.staff_invites%ROWTYPE;
  claimed INTEGER := 0;
  user_email TEXT;
BEGIN
  SELECT email INTO user_email FROM public.user_profiles WHERE id = auth.uid();
  IF user_email IS NULL THEN
    RETURN 0;
  END IF;

  FOR invite_row IN
    SELECT * FROM public.staff_invites
    WHERE status = 'pending'
      AND lower(email) = lower(user_email)
  LOOP
    IF invite_row.team_id IS NOT NULL THEN
      INSERT INTO public.team_staff (team_id, user_id, role)
      VALUES (invite_row.team_id, auth.uid(), invite_row.role)
      ON CONFLICT (team_id, user_id) DO UPDATE SET role = EXCLUDED.role;
    ELSE
      INSERT INTO public.tournament_staff (tournament_id, user_id, role)
      VALUES (invite_row.tournament_id, auth.uid(), invite_row.role)
      ON CONFLICT (tournament_id, user_id) DO UPDATE SET role = EXCLUDED.role;
    END IF;
    UPDATE public.staff_invites SET status = 'accepted' WHERE id = invite_row.id;
    claimed := claimed + 1;
  END LOOP;

  RETURN claimed;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_assignment_roles()
RETURNS TABLE (
  assignment_kind TEXT,
  assignment_id UUID,
  role TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT 'team'::TEXT, team_id, role FROM public.team_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT 'tournament'::TEXT, tournament_id, role FROM public.tournament_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT DISTINCT 'team'::TEXT, tr.team_id,
    CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END
  FROM public.player_users pu
  JOIN public.team_roster tr ON tr.player_id = pu.player_id
  WHERE pu.user_id = auth.uid()
    AND NOT EXISTS (
      SELECT 1 FROM public.team_staff ts
      WHERE ts.team_id = tr.team_id AND ts.user_id = auth.uid()
    );
$$;

GRANT SELECT (join_code, requires_guardian, requires_guardian_confirmed) ON public.teams TO anon, authenticated;
GRANT SELECT (join_code) ON public.tournaments TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.team_staff TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tournament_staff TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.staff_invites TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.team_join_requests TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.assignment_hides TO authenticated;

REVOKE ALL ON FUNCTION public.lookup_team_by_join_code(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_team_join(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_team_join_request(UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.claim_pending_staff_invites() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_assignment_roles() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_team_by_join_code(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_team_join(TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_team_join_request(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_staff_invites() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_assignment_roles() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_team_manager(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_team_staff(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_tournament_staff(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.manages_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_roster tr
    WHERE tr.player_id = player_uuid
      AND public.is_team_staff(tr.team_id)
  )
  OR EXISTS (
    SELECT 1
    FROM public.players p
    WHERE p.id = player_uuid
      AND p.created_by = auth.uid()
  );
$$;
-- Personal follows and in-app notifications.
-- Safe to re-run.

CREATE TABLE IF NOT EXISTS public.follows (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  target_kind VARCHAR(20) NOT NULL CHECK (target_kind IN ('team', 'tournament')),
  target_id UUID NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (user_id, target_kind, target_id)
);

CREATE TABLE IF NOT EXISTS public.notifications (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  kind VARCHAR(30) NOT NULL CHECK (kind IN ('score', 'availability', 'follow', 'message')),
  title VARCHAR(160) NOT NULL,
  body TEXT,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE,
  game_id UUID REFERENCES public.team_games(id) ON DELETE SET NULL,
  availability_id UUID REFERENCES public.team_availability(id) ON DELETE SET NULL,
  conversation_kind VARCHAR(30),
  conversation_id UUID,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_follows_user ON public.follows(user_id);
CREATE INDEX IF NOT EXISTS idx_follows_target ON public.follows(target_kind, target_id);
CREATE INDEX IF NOT EXISTS idx_notifications_user_created ON public.notifications(user_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.user_belongs_to_team(user_uuid UUID, team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE team_id = team_uuid AND user_id = user_uuid
  ) OR EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid AND user_id = user_uuid
  ) OR EXISTS (
    SELECT 1
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = team_uuid
      AND pu.user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.user_belongs_to_tournament(user_uuid UUID, tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_staff
    WHERE tournament_id = tournament_uuid AND user_id = user_uuid
  ) OR EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid AND user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.user_is_follow_staff(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE user_id = user_uuid
      AND role IN ('director', 'manager', 'coach')
  ) OR EXISTS (
    SELECT 1 FROM public.tournament_staff
    WHERE user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.reject_follow_of_own_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.target_kind = 'team' AND public.user_belongs_to_team(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this team';
  END IF;
  IF NEW.target_kind = 'tournament' AND public.user_belongs_to_tournament(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this tournament';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS follows_reject_own_assignment ON public.follows;
CREATE TRIGGER follows_reject_own_assignment
BEFORE INSERT ON public.follows
FOR EACH ROW
EXECUTE FUNCTION public.reject_follow_of_own_assignment();

CREATE OR REPLACE FUNCTION public.notify_follow_created()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  follower_name TEXT;
  target_name TEXT;
BEGIN
  follower_name := COALESCE(public.user_display_name(NEW.user_id), 'TeamTango user');

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'team', 'target_id', NEW.target_id)
    FROM public.team_staff staff
    WHERE staff.team_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSE
    SELECT name INTO target_name FROM public.tournaments WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your tournament'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'tournament', 'target_id', NEW.target_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS follows_notify_staff ON public.follows;
CREATE TRIGGER follows_notify_staff
AFTER INSERT ON public.follows
FOR EACH ROW
EXECUTE FUNCTION public.notify_follow_created();

CREATE OR REPLACE FUNCTION public.notify_team_score()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_name TEXT;
  score_changed BOOLEAN;
BEGIN
  IF NEW.event_type <> 'game' THEN
    RETURN NEW;
  END IF;

  score_changed := NEW.outcome IS NOT NULL OR NEW.team_score IS NOT NULL OR NEW.opponent_score IS NOT NULL;
  IF NOT score_changed THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE'
     AND NEW.outcome IS NOT DISTINCT FROM OLD.outcome
     AND NEW.team_score IS NOT DISTINCT FROM OLD.team_score
     AND NEW.opponent_score IS NOT DISTINCT FROM OLD.opponent_score THEN
    RETURN NEW;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = NEW.team_id;

  INSERT INTO public.notifications (user_id, kind, title, body, team_id, game_id, payload)
  SELECT follows.user_id,
         'score',
         COALESCE(team_name, 'A team') || ' posted a score',
         COALESCE(NEW.opponent_name, 'Opponent') || ': ' ||
           COALESCE(NEW.team_score::text, '-') || '-' || COALESCE(NEW.opponent_score::text, '-') ||
           COALESCE(' · ' || NEW.outcome, ''),
         NEW.team_id,
         NEW.id,
         jsonb_build_object(
           'opponent_name', NEW.opponent_name,
           'team_score', NEW.team_score,
           'opponent_score', NEW.opponent_score,
           'outcome', NEW.outcome,
           'date', NEW.date,
           'location', NEW.location,
           'home_or_away', NEW.home_or_away
         )
  FROM public.follows
  WHERE follows.target_kind = 'team'
    AND follows.target_id = NEW.team_id
    AND follows.user_id IS DISTINCT FROM auth.uid();

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_games_notify_score ON public.team_games;
CREATE TRIGGER team_games_notify_score
AFTER INSERT OR UPDATE ON public.team_games
FOR EACH ROW
EXECUTE FUNCTION public.notify_team_score();

CREATE OR REPLACE FUNCTION public.notify_team_availability()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_name TEXT;
BEGIN
  SELECT name INTO team_name FROM public.teams WHERE id = NEW.team_id;

  INSERT INTO public.notifications (user_id, kind, title, body, team_id, availability_id, payload)
  SELECT follows.user_id,
         'availability',
         COALESCE(team_name, 'A team') || ' added availability',
         NEW.date::text || ' · ' || NEW.type,
         NEW.team_id,
         NEW.id,
         jsonb_build_object(
           'date', NEW.date,
           'type', NEW.type,
           'time', NEW.time,
           'notes', NEW.notes,
           'all_day', NEW.all_day
         )
  FROM public.follows
  WHERE follows.target_kind = 'team'
    AND follows.target_id = NEW.team_id
    AND follows.user_id IS DISTINCT FROM auth.uid()
    AND public.user_is_follow_staff(follows.user_id);

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_availability_notify ON public.team_availability;
CREATE TRIGGER team_availability_notify
AFTER INSERT ON public.team_availability
FOR EACH ROW
EXECUTE FUNCTION public.notify_team_availability();

CREATE OR REPLACE FUNCTION public.notify_team_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  sender_name TEXT;
BEGIN
  SELECT name INTO sender_name FROM public.teams WHERE id = NEW.sender_team_id;
  INSERT INTO public.notifications (user_id, kind, title, body, team_id, conversation_kind, conversation_id, payload)
  SELECT staff.user_id,
         'message',
         COALESCE(sender_name, 'A team') || ' sent a message',
         left(NEW.message, 140),
         NEW.receiver_team_id,
         'team',
         NEW.match_request_id,
         jsonb_build_object('match_request_id', NEW.match_request_id)
  FROM public.team_staff staff
  WHERE staff.team_id = NEW.receiver_team_id
    AND staff.user_id IS DISTINCT FROM auth.uid();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_messages_notify ON public.team_messages;
CREATE TRIGGER team_messages_notify
AFTER INSERT ON public.team_messages
FOR EACH ROW
EXECUTE FUNCTION public.notify_team_message();

CREATE OR REPLACE FUNCTION public.notify_direct_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.notifications (user_id, kind, title, body, conversation_kind, conversation_id, payload)
  SELECT members.user_id,
         'message',
         'New direct message',
         left(NEW.message, 140),
         'direct',
         NEW.conversation_id,
         jsonb_build_object('conversation_id', NEW.conversation_id)
  FROM public.direct_conversation_members members
  WHERE members.conversation_id = NEW.conversation_id
    AND members.user_id <> NEW.sender_user_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS direct_messages_notify ON public.direct_messages;
CREATE TRIGGER direct_messages_notify
AFTER INSERT ON public.direct_messages
FOR EACH ROW
EXECUTE FUNCTION public.notify_direct_message();

CREATE OR REPLACE FUNCTION public.notify_group_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.notifications (user_id, kind, title, body, conversation_kind, conversation_id, payload)
  SELECT members.user_id,
         'message',
         'New group message',
         left(NEW.message, 140),
         'group',
         NEW.conversation_id,
         jsonb_build_object('conversation_id', NEW.conversation_id)
  FROM public.group_conversation_members members
  WHERE members.conversation_id = NEW.conversation_id
    AND members.user_id <> NEW.sender_user_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS group_messages_notify ON public.group_messages;
CREATE TRIGGER group_messages_notify
AFTER INSERT ON public.group_messages
FOR EACH ROW
EXECUTE FUNCTION public.notify_group_message();

CREATE OR REPLACE FUNCTION public.notify_tournament_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  conversation_row public.tournament_conversations%ROWTYPE;
BEGIN
  SELECT * INTO conversation_row
  FROM public.tournament_conversations
  WHERE id = NEW.conversation_id;

  IF NEW.sender_side = 'team' THEN
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, conversation_kind, conversation_id, payload)
    SELECT staff.user_id,
           'message',
           'New tournament message',
           left(NEW.message, 140),
           conversation_row.tournament_id,
           'tournament',
           NEW.conversation_id,
           jsonb_build_object('conversation_id', NEW.conversation_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = conversation_row.tournament_id
      AND staff.user_id IS DISTINCT FROM auth.uid();
  ELSE
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, tournament_id, conversation_kind, conversation_id, payload)
    SELECT staff.user_id,
           'message',
           'New tournament message',
           left(NEW.message, 140),
           conversation_row.team_id,
           conversation_row.tournament_id,
           'tournament',
           NEW.conversation_id,
           jsonb_build_object('conversation_id', NEW.conversation_id)
    FROM public.team_staff staff
    WHERE staff.team_id = conversation_row.team_id
      AND staff.user_id IS DISTINCT FROM auth.uid();
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournament_messages_notify ON public.tournament_messages;
CREATE TRIGGER tournament_messages_notify
AFTER INSERT ON public.tournament_messages
FOR EACH ROW
EXECUTE FUNCTION public.notify_tournament_message();

ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users manage own follows" ON public.follows;
CREATE POLICY "Users manage own follows" ON public.follows
  FOR ALL USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Users read own notifications" ON public.notifications;
CREATE POLICY "Users read own notifications" ON public.notifications
  FOR SELECT USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Users update own notifications" ON public.notifications;
CREATE POLICY "Users update own notifications" ON public.notifications
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

GRANT SELECT, INSERT, DELETE ON public.follows TO authenticated;
GRANT SELECT, UPDATE ON public.notifications TO authenticated;

-- Public follower counts. Returns totals only, not who follows.
DROP FUNCTION IF EXISTS public.follow_counts(TEXT, UUID[]);
CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id, COUNT(follows.id) AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.follows
    ON follows.target_kind = p_kind
   AND follows.target_id = ids.id
  WHERE p_kind IN ('team', 'tournament')
  GROUP BY ids.id;
$$;

REVOKE ALL ON FUNCTION public.follow_counts(TEXT, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.follow_counts(TEXT, UUID[]) TO anon, authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'notifications'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_follower_summary(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  summary JSONB;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION 'Sign in to view this follower.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.notifications
    WHERE user_id = auth.uid()
      AND kind = 'follow'
      AND payload ->> 'follower_id' = p_user_id::text
  ) AND NOT EXISTS (
    SELECT 1
    FROM public.follows f
    WHERE f.user_id = p_user_id
      AND f.target_kind = 'team'
      AND f.is_assignment = FALSE
      AND public.is_team_staff(f.target_id)
  ) THEN
    RAISE EXCEPTION 'You can only view followers of teams you staff.';
  END IF;

  SELECT jsonb_build_object(
    'display_name', COALESCE(public.user_display_name(p_user_id), 'TeamTango user'),
    'assignments', COALESCE((
      SELECT jsonb_agg(item ORDER BY item ->> 'name')
      FROM (
        SELECT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', ts.role,
          'season', t.season,
          'season_year', t.season_year
        ) AS item
        FROM public.team_staff ts
        JOIN public.teams t ON t.id = ts.team_id
        WHERE ts.user_id = p_user_id

        UNION ALL

        SELECT jsonb_build_object(
          'kind', 'tournament',
          'name', tn.name,
          'role', tns.role,
          'season', NULL,
          'season_year', NULL
        )
        FROM public.tournament_staff tns
        JOIN public.tournaments tn ON tn.id = tns.tournament_id
        WHERE tns.user_id = p_user_id

        UNION ALL

        SELECT DISTINCT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END,
          'season', t.season,
          'season_year', t.season_year
        )
        FROM public.player_users pu
        JOIN public.team_roster tr ON tr.player_id = pu.player_id
        JOIN public.teams t ON t.id = tr.team_id
        WHERE pu.user_id = p_user_id
          AND NOT EXISTS (
            SELECT 1 FROM public.team_staff ts
            WHERE ts.team_id = tr.team_id AND ts.user_id = p_user_id
          )
      ) assignments
    ), '[]'::jsonb)
  )
  INTO summary;

  RETURN summary;
END;
$$;

REVOKE ALL ON FUNCTION public.get_follower_summary(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_follower_summary(UUID) TO authenticated;


-- Store each team's follower count and follower rank so Rankings can read an ordered pool.
-- Follows stay the source of the count. Likes are not used.
-- Safe to re-run.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS follower_count INTEGER NOT NULL DEFAULT 0;

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS follower_rank INTEGER;

CREATE OR REPLACE FUNCTION public.refresh_team_follower_ranks(p_sport_id UUID, p_age_group TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_sport_id IS NULL OR p_age_group IS NULL OR p_age_group = '' THEN
    RETURN;
  END IF;

  UPDATE public.teams
  SET follower_rank = NULL
  WHERE sport_id = p_sport_id
    AND age_group = p_age_group
    AND (
      active IS DISTINCT FROM TRUE
      OR status IS DISTINCT FROM 'Active'
      OR listing_status IS DISTINCT FROM 'official'
    )
    AND follower_rank IS NOT NULL;

  WITH ranked AS (
    SELECT
      id,
      ROW_NUMBER() OVER (
        ORDER BY follower_count DESC, name ASC, id ASC
      ) AS next_rank
    FROM public.teams
    WHERE sport_id = p_sport_id
      AND age_group = p_age_group
      AND active = TRUE
      AND status = 'Active'
      AND listing_status = 'official'
  )
  UPDATE public.teams AS teams
  SET follower_rank = ranked.next_rank
  FROM ranked
  WHERE teams.id = ranked.id
    AND teams.follower_rank IS DISTINCT FROM ranked.next_rank;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_all_team_follower_ranks()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  pool RECORD;
BEGIN
  UPDATE public.teams
  SET follower_rank = NULL
  WHERE follower_rank IS NOT NULL
    AND (
      active IS DISTINCT FROM TRUE
      OR status IS DISTINCT FROM 'Active'
      OR listing_status IS DISTINCT FROM 'official'
      OR sport_id IS NULL
      OR age_group IS NULL
      OR age_group = ''
    );

  FOR pool IN
    SELECT DISTINCT sport_id, age_group
    FROM public.teams
    WHERE sport_id IS NOT NULL
      AND age_group IS NOT NULL
      AND age_group <> ''
  LOOP
    PERFORM public.refresh_team_follower_ranks(pool.sport_id, pool.age_group);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.target_kind = 'team' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = OLD.target_id
    )
    WHERE id = OLD.target_id;

    SELECT sport_id, age_group INTO team_row
    FROM public.teams
    WHERE id = OLD.target_id;

    IF FOUND THEN
      PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.target_kind = 'team' THEN
    IF TG_OP = 'INSERT'
       OR OLD.target_kind IS DISTINCT FROM NEW.target_kind
       OR OLD.target_id IS DISTINCT FROM NEW.target_id THEN
      UPDATE public.teams
      SET follower_count = (
        SELECT COUNT(*)::INTEGER
        FROM public.follows
        WHERE target_kind = 'team'
          AND target_id = NEW.target_id
      )
      WHERE id = NEW.target_id;

      SELECT sport_id, age_group INTO team_row
      FROM public.teams
      WHERE id = NEW.target_id;

      IF FOUND THEN
        PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
      END IF;
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_rank_pool()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = NEW.id
    )
    WHERE id = NEW.id;
    PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group);
    RETURN NEW;
  END IF;

  IF OLD.sport_id IS DISTINCT FROM NEW.sport_id
     OR OLD.age_group IS DISTINCT FROM NEW.age_group
     OR OLD.name IS DISTINCT FROM NEW.name
     OR OLD.status IS DISTINCT FROM NEW.status
     OR OLD.active IS DISTINCT FROM NEW.active
     OR OLD.listing_status IS DISTINCT FROM NEW.listing_status THEN
    PERFORM public.refresh_team_follower_ranks(OLD.sport_id, OLD.age_group);
    IF NEW.sport_id IS DISTINCT FROM OLD.sport_id
       OR NEW.age_group IS DISTINCT FROM OLD.age_group THEN
      PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group);
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS follows_sync_team_follower_count ON public.follows;
CREATE TRIGGER follows_sync_team_follower_count
AFTER INSERT OR UPDATE OR DELETE ON public.follows
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_follower_count();

DROP TRIGGER IF EXISTS teams_sync_follower_rank_pool ON public.teams;
CREATE TRIGGER teams_sync_follower_rank_pool
AFTER INSERT OR UPDATE OF name, sport_id, age_group, status, active, listing_status ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_follower_rank_pool();

UPDATE public.teams AS teams
SET follower_count = counts.follower_count
FROM (
  SELECT teams.id, COUNT(follows.id)::INTEGER AS follower_count
  FROM public.teams
  LEFT JOIN public.follows
    ON follows.target_kind = 'team'
   AND follows.target_id = teams.id
  GROUP BY teams.id
) AS counts
WHERE teams.id = counts.id
  AND teams.follower_count IS DISTINCT FROM counts.follower_count;

SELECT public.refresh_all_team_follower_ranks();

CREATE INDEX IF NOT EXISTS idx_teams_follower_rank
  ON public.teams (sport_id, age_group, follower_rank)
  WHERE active = TRUE AND status = 'Active';

CREATE INDEX IF NOT EXISTS idx_teams_follower_count
  ON public.teams (sport_id, follower_count DESC, name)
  WHERE active = TRUE AND status = 'Active';

GRANT SELECT (follower_count, follower_rank) ON public.teams TO anon, authenticated;

REVOKE ALL ON FUNCTION public.refresh_team_follower_ranks(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.refresh_all_team_follower_ranks() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_team_follower_count() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_team_follower_rank_pool() FROM PUBLIC, anon, authenticated;

-- Team follower totals come from the stored count. Tournament totals still count follows.
DROP FUNCTION IF EXISTS public.follow_counts(TEXT, UUID[]);
CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id,
         CASE
           WHEN p_kind = 'team' THEN COALESCE(teams.follower_count, 0)::BIGINT
           ELSE COUNT(follows.id)
         END AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.teams
    ON p_kind = 'team'
   AND teams.id = ids.id
  LEFT JOIN public.follows
    ON p_kind = 'tournament'
   AND follows.target_kind = 'tournament'
   AND follows.target_id = ids.id
  WHERE p_kind IN ('team', 'tournament')
  GROUP BY ids.id, teams.follower_count;
$$;

REVOKE ALL ON FUNCTION public.follow_counts(TEXT, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.follow_counts(TEXT, UUID[]) TO anon, authenticated;

ALTER TABLE public.teams REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'teams'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.teams;
  END IF;
END;
$$;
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

-- ---------------------------------------------------------------------------
-- Discover speed: stored tournament coordinates and one-call Discover RPCs
-- ---------------------------------------------------------------------------

ALTER TABLE public.tournaments
  ADD COLUMN IF NOT EXISTS latitude DECIMAL(10, 8),
  ADD COLUMN IF NOT EXISTS longitude DECIMAL(11, 8),
  ADD COLUMN IF NOT EXISTS geocoded_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS geocoding_failed BOOLEAN DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_teams_sport_active_status ON public.teams(sport_id, active, status);
CREATE INDEX IF NOT EXISTS idx_team_availability_date_type_team ON public.team_availability(date, type, team_id);
CREATE INDEX IF NOT EXISTS idx_tournaments_published_end_sport ON public.tournaments(published, end_date, sport_id);

CREATE OR REPLACE FUNCTION public.discover_miles(
  lat1 DOUBLE PRECISION,
  lng1 DOUBLE PRECISION,
  lat2 DOUBLE PRECISION,
  lng2 DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN lat1 IS NULL OR lng1 IS NULL OR lat2 IS NULL OR lng2 IS NULL THEN NULL
    ELSE 3959 * ACOS(
      LEAST(1, GREATEST(-1,
        COS(RADIANS(lat1)) * COS(RADIANS(lat2)) *
        COS(RADIANS(lng2) - RADIANS(lng1)) +
        SIN(RADIANS(lat1)) * SIN(RADIANS(lat2))
      ))
    )
  END;
$$;

CREATE OR REPLACE FUNCTION public.team_matches_availability(
  team_uuid UUID,
  availability_filter TEXT
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
AS $$
  SELECT
    availability_filter IS NULL
    OR availability_filter = ''
    OR (
      availability_filter = 'host'
      AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = team_uuid
          AND a.type = 'available'
          AND a.date >= CURRENT_DATE
      )
    )
    OR (
      availability_filter = 'travel'
      AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = team_uuid
          AND a.type = 'travel'
          AND a.date >= CURRENT_DATE
      )
    )
    OR (
      availability_filter = 'both'
      AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = team_uuid
          AND a.type = 'available'
          AND a.date >= CURRENT_DATE
      )
      AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = team_uuid
          AND a.type = 'travel'
          AND a.date >= CURRENT_DATE
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.discover_for_team(
  p_team_id UUID,
  p_age_group TEXT DEFAULT NULL,
  p_skill_level TEXT DEFAULT NULL,
  p_distance_miles DOUBLE PRECISION DEFAULT NULL,
  p_availability TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  has_open BOOLEAN := FALSE;
  overlap_ids UUID[];
  team_rows JSONB := '[]'::JSONB;
  tournament_rows JSONB := '[]'::JSONB;
  use_distance BOOLEAN := FALSE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Discover requires a team staff assignment';
  END IF;

  SELECT * INTO viewing
  FROM public.teams
  WHERE id = p_team_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;
  IF viewing.listing_status IS DISTINCT FROM 'official' THEN
    RAISE EXCEPTION 'Unofficial teams are not listed in Discover';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.team_availability a
    WHERE a.team_id = p_team_id
      AND a.date >= CURRENT_DATE
      AND a.type IN ('available', 'travel')
  ) INTO has_open;

  IF has_open THEN
    SELECT COALESCE(array_agg(DISTINCT other.team_id), ARRAY[]::UUID[])
    INTO overlap_ids
    FROM public.team_availability viewer
    JOIN public.team_availability other
      ON other.date = viewer.date
     AND other.team_id <> p_team_id
     AND other.type IN ('available', 'travel')
    JOIN public.teams other_team
      ON other_team.id = other.team_id
    WHERE viewer.team_id = p_team_id
      AND viewer.date >= CURRENT_DATE
      AND viewer.type IN ('available', 'travel')
      AND (
        (viewer.type = 'available' AND other.type = 'travel')
        OR (viewer.type = 'travel' AND other.type = 'available')
      );
  END IF;

  use_distance := p_distance_miles IS NOT NULL
    AND viewing.latitude IS NOT NULL
    AND viewing.longitude IS NOT NULL;

  IF use_distance THEN
    SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
    INTO team_rows
    FROM (
      SELECT jsonb_build_object(
        'id', d.id,
        'user_id', d.user_id,
        'name', d.name,
        'sport_id', d.sport_id,
        'age_group', d.age_group,
        'skill_level', d.skill_level,
        'city', d.city,
        'state', d.state,
        'zip', d.zip,
        'home_venue', d.home_venue,
        'description', d.description,
        'logo_url', d.logo_url,
        'status', d.status,
        'active', d.active,
        'latitude', d.latitude,
        'longitude', d.longitude,
        'geocoded_at', d.geocoded_at,
        'geocoding_failed', d.geocoding_failed,
        'created_at', d.created_at,
        'updated_at', d.updated_at,
        'season', d.season,
        'season_year', d.season_year,
        'sport', jsonb_build_object('name', COALESCE(d.sport_name, 'Unknown')),
        'distance', d.distance,
        'overlapCount', COALESCE(overlap.overlap_count, 0),
        'sharedDate', COALESCE(overlap.shared_date::TEXT, '')
      ) AS team_json
      FROM public.teams_within_distance(
        viewing.latitude::DOUBLE PRECISION,
        viewing.longitude::DOUBLE PRECISION,
        p_distance_miles,
        CASE WHEN viewing.sport_id IS NULL THEN NULL ELSE ARRAY[viewing.sport_id] END,
        auth.uid(),
        NULLIF(p_age_group, ''),
        NULLIF(p_skill_level, ''),
        NULL,
        NULL,
        NULL,
        NULLIF(p_availability, ''),
        CASE WHEN has_open THEN overlap_ids ELSE NULL END
      ) d
      LEFT JOIN LATERAL (
        SELECT
          COUNT(*)::INTEGER AS overlap_count,
          MIN(other.date) AS shared_date
        FROM public.team_availability viewer
        JOIN public.team_availability other
          ON other.date = viewer.date
         AND other.team_id = d.id
         AND other.type IN ('available', 'travel')
        WHERE viewer.team_id = p_team_id
          AND viewer.date >= CURRENT_DATE
          AND viewer.type IN ('available', 'travel')
          AND (
            (viewer.type = 'available' AND other.type = 'travel')
            OR (viewer.type = 'travel' AND other.type = 'available')
          )
      ) overlap ON TRUE
    ) listed;
  ELSE
    SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
    INTO team_rows
    FROM (
      SELECT jsonb_build_object(
        'id', t.id,
        'user_id', t.user_id,
        'name', t.name,
        'sport_id', t.sport_id,
        'age_group', t.age_group,
        'skill_level', t.skill_level,
        'city', t.city,
        'state', t.state,
        'zip', t.zip,
        'home_venue', t.home_venue,
        'description', t.description,
        'logo_url', t.logo_url,
        'status', t.status,
        'active', t.active,
        'latitude', t.latitude,
        'longitude', t.longitude,
        'geocoded_at', t.geocoded_at,
        'geocoding_failed', t.geocoding_failed,
        'created_at', t.created_at,
        'updated_at', t.updated_at,
        'season', t.season,
        'season_year', t.season_year,
        'sport', jsonb_build_object('name', COALESCE(s.name, 'Sport not set')),
        'sport_details', t.sport_details,
        'rating', t.rating,
        'distance', public.discover_miles(
          viewing.latitude::DOUBLE PRECISION,
          viewing.longitude::DOUBLE PRECISION,
          t.latitude::DOUBLE PRECISION,
          t.longitude::DOUBLE PRECISION
        ),
        'overlapCount', COALESCE(overlap.overlap_count, 0),
        'sharedDate', COALESCE(overlap.shared_date::TEXT, '')
      ) AS team_json
      FROM public.teams t
      LEFT JOIN public.sports s ON s.id = t.sport_id
      LEFT JOIN LATERAL (
        SELECT
          COUNT(*)::INTEGER AS overlap_count,
          MIN(other.date) AS shared_date
        FROM public.team_availability viewer
        JOIN public.team_availability other
          ON other.date = viewer.date
         AND other.team_id = t.id
         AND other.type IN ('available', 'travel')
        WHERE viewer.team_id = p_team_id
          AND viewer.date >= CURRENT_DATE
          AND viewer.type IN ('available', 'travel')
          AND (
            (viewer.type = 'available' AND other.type = 'travel')
            OR (viewer.type = 'travel' AND other.type = 'available')
          )
      ) overlap ON TRUE
      WHERE t.active = TRUE
        AND t.status = 'Active'
        AND t.listing_status = 'official'
        AND t.user_id <> auth.uid()
        AND (viewing.sport_id IS NULL OR t.sport_id = viewing.sport_id)
        AND (NULLIF(p_age_group, '') IS NULL OR t.age_group = p_age_group)
        AND (NULLIF(p_skill_level, '') IS NULL OR t.skill_level = p_skill_level)
        AND public.team_matches_availability(t.id, NULLIF(p_availability, ''))
        AND (NOT has_open OR t.id = ANY (overlap_ids))
      LIMIT 50
    ) listed;
  END IF;

  SELECT COALESCE(jsonb_agg(tournament_json), '[]'::JSONB)
  INTO tournament_rows
  FROM (
    SELECT jsonb_build_object(
      'id', tr.id,
      'user_id', tr.user_id,
      'name', tr.name,
      'sport_id', tr.sport_id,
      'start_date', tr.start_date,
      'end_date', tr.end_date,
      'city', tr.city,
      'state', tr.state,
      'venue', tr.venue,
      'registration', tr.registration,
      'details', tr.details,
      'published', tr.published,
      'latitude', tr.latitude,
      'longitude', tr.longitude,
      'created_at', tr.created_at,
      'updated_at', tr.updated_at,
      'sports', jsonb_build_object('name', s.name),
      'distance', public.discover_miles(
        viewing.latitude::DOUBLE PRECISION,
        viewing.longitude::DOUBLE PRECISION,
        tr.latitude::DOUBLE PRECISION,
        tr.longitude::DOUBLE PRECISION
      ),
      'overlappingDates', CASE
        WHEN has_open THEN COALESCE(overlap_dates.dates, '[]'::JSONB)
        ELSE NULL
      END
    ) AS tournament_json
    FROM public.tournaments tr
    LEFT JOIN public.sports s ON s.id = tr.sport_id
    LEFT JOIN LATERAL (
      SELECT jsonb_agg(viewer.date ORDER BY viewer.date) AS dates
      FROM public.team_availability viewer
      WHERE viewer.team_id = p_team_id
        AND viewer.date >= CURRENT_DATE
        AND viewer.type IN ('available', 'travel')
        AND viewer.date BETWEEN tr.start_date AND tr.end_date
    ) overlap_dates ON TRUE
    WHERE tr.published = TRUE
      AND COALESCE(tr.event_kind, 'tournament') = 'tournament'
      AND tr.user_id <> auth.uid()
      AND tr.end_date >= CURRENT_DATE
      AND (viewing.sport_id IS NULL OR tr.sport_id = viewing.sport_id OR tr.sport_id IS NULL)
      AND (
        NOT has_open
        OR EXISTS (
          SELECT 1
          FROM public.team_availability viewer
          WHERE viewer.team_id = p_team_id
            AND viewer.date >= CURRENT_DATE
            AND viewer.type IN ('available', 'travel')
            AND viewer.date BETWEEN tr.start_date AND tr.end_date
        )
      )
      AND (
        p_distance_miles IS NULL
        OR viewing.latitude IS NULL
        OR viewing.longitude IS NULL
        OR (
          public.discover_miles(
            viewing.latitude::DOUBLE PRECISION,
            viewing.longitude::DOUBLE PRECISION,
            tr.latitude::DOUBLE PRECISION,
            tr.longitude::DOUBLE PRECISION
          ) IS NOT NULL
          AND public.discover_miles(
            viewing.latitude::DOUBLE PRECISION,
            viewing.longitude::DOUBLE PRECISION,
            tr.latitude::DOUBLE PRECISION,
            tr.longitude::DOUBLE PRECISION
          ) <= p_distance_miles
        )
      )
    ORDER BY tr.start_date
    LIMIT 50
  ) listed;

  RETURN jsonb_build_object(
    'hasOpenDates', has_open,
    'teams', team_rows,
    'tournaments', tournament_rows
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.discover_for_tournament(
  p_tournament_id UUID,
  p_age_group TEXT DEFAULT NULL,
  p_skill_level TEXT DEFAULT NULL,
  p_distance_miles DOUBLE PRECISION DEFAULT NULL,
  p_availability TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.tournaments%ROWTYPE;
  team_rows JSONB := '[]'::JSONB;
  types TEXT[];
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Discover requires a tournament staff assignment';
  END IF;

  SELECT * INTO viewing
  FROM public.tournaments
  WHERE id = p_tournament_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tournament not found';
  END IF;

  IF viewing.start_date IS NULL OR viewing.end_date IS NULL THEN
    RETURN jsonb_build_object('teams', '[]'::JSONB);
  END IF;

  types := CASE
    WHEN p_availability = 'host' THEN ARRAY['available']
    WHEN p_availability = 'travel' THEN ARRAY['travel']
    ELSE ARRAY['available', 'travel']
  END;

  SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
  INTO team_rows
  FROM (
    SELECT jsonb_build_object(
      'id', t.id,
      'user_id', t.user_id,
      'name', t.name,
      'sport_id', t.sport_id,
      'age_group', t.age_group,
      'skill_level', t.skill_level,
      'city', t.city,
      'state', t.state,
      'zip', t.zip,
      'home_venue', t.home_venue,
      'description', t.description,
      'logo_url', t.logo_url,
      'status', t.status,
      'active', t.active,
      'latitude', t.latitude,
      'longitude', t.longitude,
      'created_at', t.created_at,
      'updated_at', t.updated_at,
      'season', t.season,
      'season_year', t.season_year,
      'sport', jsonb_build_object('name', COALESCE(s.name, 'Sport not set')),
      'distance', public.discover_miles(
        viewing.latitude::DOUBLE PRECISION,
        viewing.longitude::DOUBLE PRECISION,
        t.latitude::DOUBLE PRECISION,
        t.longitude::DOUBLE PRECISION
      ),
      'availableDates', dates.available_dates
    ) AS team_json
    FROM public.teams t
    LEFT JOIN public.sports s ON s.id = t.sport_id
    JOIN LATERAL (
      SELECT jsonb_agg(
        jsonb_build_object('date', a.date, 'type', a.type)
        ORDER BY a.date
      ) AS available_dates,
      BOOL_OR(a.type = 'available') AS has_host,
      BOOL_OR(a.type = 'travel') AS has_travel
      FROM public.team_availability a
      WHERE a.team_id = t.id
        AND a.date >= viewing.start_date
        AND a.date <= viewing.end_date
        AND a.type = ANY (types)
    ) dates ON dates.available_dates IS NOT NULL
    WHERE t.active = TRUE
      AND t.status = 'Active'
      AND t.listing_status = 'official'
      AND t.user_id <> auth.uid()
      AND (viewing.sport_id IS NULL OR t.sport_id = viewing.sport_id)
      AND (NULLIF(p_age_group, '') IS NULL OR t.age_group = p_age_group)
      AND (NULLIF(p_skill_level, '') IS NULL OR t.skill_level = p_skill_level)
      AND (
        p_availability IS DISTINCT FROM 'both'
        OR (dates.has_host AND dates.has_travel)
      )
      AND (
        p_distance_miles IS NULL
        OR viewing.latitude IS NULL
        OR viewing.longitude IS NULL
        OR (
          public.discover_miles(
            viewing.latitude::DOUBLE PRECISION,
            viewing.longitude::DOUBLE PRECISION,
            t.latitude::DOUBLE PRECISION,
            t.longitude::DOUBLE PRECISION
          ) IS NOT NULL
          AND public.discover_miles(
            viewing.latitude::DOUBLE PRECISION,
            viewing.longitude::DOUBLE PRECISION,
            t.latitude::DOUBLE PRECISION,
            t.longitude::DOUBLE PRECISION
          ) <= p_distance_miles
        )
      )
    LIMIT 50
  ) listed;

  RETURN jsonb_build_object('teams', team_rows);
END;
$$;

REVOKE ALL ON FUNCTION public.discover_miles(DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.discover_miles(DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;

REVOKE ALL ON FUNCTION public.team_matches_availability(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.team_matches_availability(UUID, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT) TO authenticated;

-- ---------------------------------------------------------------------------
-- Opponent team mapping: unofficial teams, shared games, invites, resolve.
-- Safe to re-run. Does not wipe team, tournament, or account data.
-- ---------------------------------------------------------------------------

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS opponent_team_id UUID REFERENCES public.teams(id) ON DELETE SET NULL;

ALTER TABLE public.team_games
  ADD COLUMN IF NOT EXISTS game_id UUID;

CREATE TABLE IF NOT EXISTS public.games (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  sport_id UUID REFERENCES public.sports(id) NOT NULL,
  season VARCHAR(80) NOT NULL,
  season_year INTEGER NOT NULL CHECK (season_year BETWEEN 2000 AND 2100),
  team_a_id UUID REFERENCES public.teams(id) ON DELETE RESTRICT NOT NULL,
  team_b_id UUID REFERENCES public.teams(id) ON DELETE RESTRICT NOT NULL,
  game_date DATE NOT NULL,
  game_time TIME,
  home_team_id UUID REFERENCES public.teams(id) ON DELETE SET NULL,
  team_a_score INTEGER CHECK (team_a_score IS NULL OR team_a_score >= 0),
  team_b_score INTEGER CHECK (team_b_score IS NULL OR team_b_score >= 0),
  result VARCHAR(10) CHECK (result IS NULL OR result IN ('team_a', 'team_b', 'tie')),
  result_status VARCHAR(20) NOT NULL DEFAULT 'none'
    CHECK (result_status IN ('none', 'recorded', 'disputed')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT games_distinct_teams CHECK (team_a_id <> team_b_id),
  CONSTRAINT games_ordered_teams CHECK (team_a_id < team_b_id)
);

CREATE TABLE IF NOT EXISTS public.opponent_invites (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  email VARCHAR(255) NOT NULL,
  token UUID DEFAULT gen_random_uuid() NOT NULL UNIQUE,
  invited_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  scheduling_team_id UUID REFERENCES public.teams(id) ON DELETE SET NULL,
  game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'cancelled')),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'team_games_game_id_fkey'
  ) THEN
    ALTER TABLE public.team_games
      ADD CONSTRAINT team_games_game_id_fkey
      FOREIGN KEY (game_id) REFERENCES public.games(id) ON DELETE SET NULL;
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_team_games_opponent_team_id ON public.team_games(opponent_team_id);
CREATE INDEX IF NOT EXISTS idx_team_games_game_id ON public.team_games(game_id);
CREATE INDEX IF NOT EXISTS idx_games_pair_date ON public.games(team_a_id, team_b_id, game_date);
CREATE INDEX IF NOT EXISTS idx_games_sport_season ON public.games(sport_id, season, season_year);
CREATE INDEX IF NOT EXISTS idx_opponent_invites_email ON public.opponent_invites (lower(email));
CREATE INDEX IF NOT EXISTS idx_opponent_invites_team ON public.opponent_invites(team_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_opponent_invites_pending_team
  ON public.opponent_invites(team_id)
  WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_teams_lookup_scope
  ON public.teams (sport_id, season, season_year, age_group, listing_status);

DROP TRIGGER IF EXISTS update_games_updated_at ON public.games;
CREATE TRIGGER update_games_updated_at
BEFORE UPDATE ON public.games
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.normalize_team_name(p_name TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT lower(btrim(COALESCE(p_name, '')));
$$;

CREATE OR REPLACE FUNCTION public.ordered_team_ids(p_left UUID, p_right UUID, OUT team_a UUID, OUT team_b UUID)
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  IF p_left < p_right THEN
    team_a := p_left;
    team_b := p_right;
  ELSE
    team_a := p_right;
    team_b := p_left;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.lookup_opponents(
  p_team_id UUID,
  p_query TEXT DEFAULT '',
  p_all_ages BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
  id UUID,
  name VARCHAR,
  age_group VARCHAR,
  skill_level VARCHAR,
  season VARCHAR,
  season_year INTEGER,
  sport VARCHAR,
  listing_status VARCHAR
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  query_text TEXT := btrim(COALESCE(p_query, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to look up opponents';
  END IF;
  IF NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can look up opponents';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE teams.id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  RETURN QUERY
  SELECT
    t.id,
    t.name,
    t.age_group,
    t.skill_level,
    t.season,
    t.season_year,
    s.name,
    t.listing_status
  FROM public.teams t
  LEFT JOIN public.sports s ON s.id = t.sport_id
  WHERE t.id <> viewing.id
    AND t.active = TRUE
    AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
    AND t.season IS NOT DISTINCT FROM viewing.season
    AND t.season_year IS NOT DISTINCT FROM viewing.season_year
    AND (p_all_ages OR t.age_group IS NOT DISTINCT FROM viewing.age_group)
    AND (
      query_text = ''
      OR t.name ILIKE '%' || query_text || '%'
    )
  ORDER BY
    CASE WHEN public.normalize_team_name(t.name) = public.normalize_team_name(query_text) THEN 0 ELSE 1 END,
    t.listing_status ASC,
    t.name ASC
  LIMIT 25;
END;
$$;

CREATE OR REPLACE FUNCTION public.find_or_create_unofficial_opponent(
  p_scheduler_id UUID,
  p_name TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  existing_id UUID;
  created_id UUID;
  clean_name TEXT := btrim(COALESCE(p_name, ''));
BEGIN
  IF clean_name = '' THEN
    RAISE EXCEPTION 'Opponent name is required';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_scheduler_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  SELECT t.id INTO existing_id
  FROM public.teams t
  WHERE t.active = TRUE
    AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
    AND t.season IS NOT DISTINCT FROM viewing.season
    AND t.season_year IS NOT DISTINCT FROM viewing.season_year
    AND t.age_group IS NOT DISTINCT FROM viewing.age_group
    AND public.normalize_team_name(t.name) = public.normalize_team_name(clean_name)
  ORDER BY CASE WHEN t.listing_status = 'official' THEN 0 ELSE 1 END, t.created_at ASC
  LIMIT 1;

  IF existing_id IS NOT NULL THEN
    RETURN existing_id;
  END IF;

  INSERT INTO public.teams (
    user_id,
    name,
    sport_id,
    age_group,
    skill_level,
    listing_status,
    created_by,
    season,
    season_year,
    status,
    active
  ) VALUES (
    NULL,
    clean_name,
    viewing.sport_id,
    viewing.age_group,
    NULL,
    'unofficial',
    auth.uid(),
    viewing.season,
    viewing.season_year,
    'Active',
    TRUE
  )
  RETURNING id INTO created_id;

  RETURN created_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_shared_game_result(p_game_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  game_row public.games%ROWTYPE;
  side RECORD;
  recorded_count INTEGER := 0;
  first_a INTEGER;
  first_b INTEGER;
  first_result TEXT;
  disagree BOOLEAN := FALSE;
  a_score INTEGER;
  b_score INTEGER;
  mapped_result TEXT;
BEGIN
  SELECT * INTO game_row FROM public.games WHERE id = p_game_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.team_games WHERE game_id = p_game_id) THEN
    DELETE FROM public.games WHERE id = p_game_id;
    RETURN;
  END IF;

  FOR side IN
    SELECT *
    FROM public.team_games
    WHERE game_id = p_game_id
      AND event_type = 'game'
  LOOP
    IF side.outcome IS NULL AND side.team_score IS NULL AND side.opponent_score IS NULL THEN
      CONTINUE;
    END IF;

    IF side.team_id = game_row.team_a_id THEN
      a_score := side.team_score;
      b_score := side.opponent_score;
      mapped_result := CASE side.outcome
        WHEN 'win' THEN 'team_a'
        WHEN 'loss' THEN 'team_b'
        WHEN 'tie' THEN 'tie'
        ELSE NULL
      END;
    ELSE
      a_score := side.opponent_score;
      b_score := side.team_score;
      mapped_result := CASE side.outcome
        WHEN 'win' THEN 'team_b'
        WHEN 'loss' THEN 'team_a'
        WHEN 'tie' THEN 'tie'
        ELSE NULL
      END;
    END IF;

    IF mapped_result IS NULL AND a_score IS NOT NULL AND b_score IS NOT NULL THEN
      mapped_result := CASE
        WHEN a_score > b_score THEN 'team_a'
        WHEN a_score < b_score THEN 'team_b'
        ELSE 'tie'
      END;
    END IF;

    recorded_count := recorded_count + 1;
    IF recorded_count = 1 THEN
      first_a := a_score;
      first_b := b_score;
      first_result := mapped_result;
    ELSIF first_a IS DISTINCT FROM a_score
       OR first_b IS DISTINCT FROM b_score
       OR first_result IS DISTINCT FROM mapped_result THEN
      disagree := TRUE;
    END IF;
  END LOOP;

  IF recorded_count = 0 THEN
    UPDATE public.games
    SET team_a_score = NULL,
        team_b_score = NULL,
        result = NULL,
        result_status = 'none'
    WHERE id = p_game_id;
  ELSIF disagree THEN
    UPDATE public.games
    SET result_status = 'disputed'
    WHERE id = p_game_id;
  ELSE
    UPDATE public.games
    SET team_a_score = first_a,
        team_b_score = first_b,
        result = first_result,
        result_status = 'recorded'
    WHERE id = p_game_id;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_shared_game_home(
  p_game_id UUID,
  p_team_id UUID,
  p_home_or_away TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  game_row public.games%ROWTYPE;
  proposed UUID;
BEGIN
  SELECT * INTO game_row FROM public.games WHERE id = p_game_id;
  IF NOT FOUND OR p_home_or_away IS NULL THEN
    RETURN;
  END IF;

  proposed := CASE
    WHEN p_home_or_away = 'home' THEN p_team_id
    WHEN p_home_or_away = 'away' AND p_team_id = game_row.team_a_id THEN game_row.team_b_id
    WHEN p_home_or_away = 'away' THEN game_row.team_a_id
    ELSE NULL
  END;

  IF proposed IS NULL THEN
    RETURN;
  END IF;

  IF game_row.home_team_id IS NULL THEN
    UPDATE public.games SET home_team_id = proposed WHERE id = p_game_id;
  ELSIF game_row.home_team_id IS DISTINCT FROM proposed THEN
    UPDATE public.games SET home_team_id = NULL WHERE id = p_game_id;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.match_calendar_game(p_team_game_id UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal public.team_games%ROWTYPE;
  viewing public.teams%ROWTYPE;
  pair_a UUID;
  pair_b UUID;
  matched_id UUID;
  game_count INTEGER;
  other_row public.team_games%ROWTYPE;
  created_id UUID;
BEGIN
  SELECT * INTO cal FROM public.team_games WHERE id = p_team_game_id;
  IF NOT FOUND OR cal.event_type <> 'game' OR cal.opponent_team_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = cal.team_id;
  SELECT o.team_a, o.team_b INTO pair_a, pair_b
  FROM public.ordered_team_ids(cal.team_id, cal.opponent_team_id) o;

  SELECT COUNT(*) INTO game_count
  FROM public.games g
  WHERE g.team_a_id = pair_a
    AND g.team_b_id = pair_b
    AND g.game_date = cal.date
    AND g.sport_id IS NOT DISTINCT FROM viewing.sport_id
    AND g.season IS NOT DISTINCT FROM viewing.season
    AND g.season_year IS NOT DISTINCT FROM viewing.season_year;

  IF cal.time IS NOT NULL THEN
    SELECT g.id INTO matched_id
    FROM public.games g
    WHERE g.team_a_id = pair_a
      AND g.team_b_id = pair_b
      AND g.game_date = cal.date
      AND g.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND (g.game_time IS NULL OR g.game_time = cal.time)
    ORDER BY CASE WHEN g.game_time = cal.time THEN 0 ELSE 1 END, g.created_at
    LIMIT 1;
  ELSIF game_count = 1 THEN
    SELECT g.id INTO matched_id
    FROM public.games g
    WHERE g.team_a_id = pair_a
      AND g.team_b_id = pair_b
      AND g.game_date = cal.date
      AND g.sport_id IS NOT DISTINCT FROM viewing.sport_id
    LIMIT 1;
  END IF;

  IF matched_id IS NULL THEN
    SELECT tg.* INTO other_row
    FROM public.team_games tg
    WHERE tg.team_id = cal.opponent_team_id
      AND tg.opponent_team_id = cal.team_id
      AND tg.event_type = 'game'
      AND tg.date = cal.date
      AND tg.id <> cal.id
      AND (
        cal.time IS NULL
        OR tg.time IS NULL
        OR tg.time = cal.time
      )
    ORDER BY tg.created_at
    LIMIT 1;

    IF other_row.id IS NOT NULL AND other_row.game_id IS NOT NULL THEN
      IF game_count < 2 OR (
        cal.time IS NOT NULL AND other_row.time IS NOT NULL AND cal.time = other_row.time
      ) THEN
        matched_id := other_row.game_id;
      END IF;
    END IF;
  END IF;

  IF matched_id IS NULL THEN
    INSERT INTO public.games (
      sport_id, season, season_year, team_a_id, team_b_id, game_date, game_time
    ) VALUES (
      viewing.sport_id, viewing.season, viewing.season_year, pair_a, pair_b, cal.date, cal.time
    )
    RETURNING id INTO created_id;
    matched_id := created_id;
  ELSIF cal.time IS NOT NULL THEN
    UPDATE public.games
    SET game_time = COALESCE(game_time, cal.time)
    WHERE id = matched_id;
  END IF;

  UPDATE public.team_games
  SET game_id = matched_id
  WHERE id = cal.id;

  SELECT tg.* INTO other_row
  FROM public.team_games tg
  WHERE tg.team_id = cal.opponent_team_id
    AND tg.opponent_team_id = cal.team_id
    AND tg.event_type = 'game'
    AND tg.date = cal.date
    AND tg.id <> cal.id
    AND (tg.game_id IS NULL OR tg.game_id = matched_id)
    AND (
      cal.time IS NULL
      OR tg.time IS NULL
      OR tg.time = cal.time
    )
  ORDER BY tg.created_at
  LIMIT 1;

  IF other_row.id IS NOT NULL THEN
    SELECT COUNT(*) INTO game_count
    FROM public.games g
    WHERE g.team_a_id = pair_a
      AND g.team_b_id = pair_b
      AND g.game_date = cal.date;

    IF game_count <= 1 OR (
      cal.time IS NOT NULL AND other_row.time IS NOT NULL AND cal.time = other_row.time
    ) THEN
      UPDATE public.team_games SET game_id = matched_id WHERE id = other_row.id;
      PERFORM public.apply_shared_game_home(matched_id, other_row.team_id, other_row.home_or_away);
    END IF;
  END IF;

  PERFORM public.apply_shared_game_home(matched_id, cal.team_id, cal.home_or_away);
  PERFORM public.ensure_resolved_team_calendar_rows(cal.opponent_team_id);
  PERFORM public.sync_shared_game_result(matched_id);
  RETURN matched_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_mapped_game(
  p_team_id UUID,
  p_team_game_id UUID DEFAULT NULL,
  p_date DATE DEFAULT NULL,
  p_time TIME DEFAULT NULL,
  p_opponent_team_id UUID DEFAULT NULL,
  p_create_unofficial BOOLEAN DEFAULT FALSE,
  p_opponent_name TEXT DEFAULT NULL,
  p_contact_email TEXT DEFAULT NULL,
  p_home_or_away TEXT DEFAULT 'home',
  p_duration_minutes INTEGER DEFAULT 60,
  p_location TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_outcome TEXT DEFAULT NULL,
  p_team_score INTEGER DEFAULT NULL,
  p_opponent_score INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  opponent public.teams%ROWTYPE;
  opponent_id UUID := p_opponent_team_id;
  saved public.team_games%ROWTYPE;
  previous_game_id UUID;
  invite_token UUID;
  email_text TEXT := lower(btrim(COALESCE(p_contact_email, '')));
  home_side TEXT := CASE WHEN p_home_or_away = 'away' THEN 'away' ELSE 'home' END;
  outcome_text TEXT := NULLIF(btrim(COALESCE(p_outcome, '')), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to save a game';
  END IF;
  IF NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can save a game';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Event date is required';
  END IF;
  IF p_duration_minutes IS NULL OR p_duration_minutes < 1 OR p_duration_minutes > 720 THEN
    RAISE EXCEPTION 'Duration must be between 1 and 720 minutes';
  END IF;
  IF outcome_text IS NOT NULL AND outcome_text NOT IN ('win', 'loss', 'tie') THEN
    RAISE EXCEPTION 'Outcome must be win, loss, or tie';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  IF p_team_game_id IS NOT NULL THEN
    SELECT * INTO saved FROM public.team_games WHERE id = p_team_game_id AND team_id = p_team_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Scheduled game not found';
    END IF;
    previous_game_id := saved.game_id;
    IF opponent_id IS NULL AND NOT COALESCE(p_create_unofficial, FALSE) THEN
      opponent_id := saved.opponent_team_id;
    END IF;
  END IF;

  IF opponent_id IS NULL AND COALESCE(p_create_unofficial, FALSE) THEN
    opponent_id := public.find_or_create_unofficial_opponent(p_team_id, p_opponent_name);
  END IF;

  IF opponent_id IS NULL AND NULLIF(btrim(COALESCE(p_opponent_name, '')), '') IS NOT NULL THEN
    SELECT t.id INTO opponent_id
    FROM public.teams t
    WHERE t.active = TRUE
      AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND t.season IS NOT DISTINCT FROM viewing.season
      AND t.season_year IS NOT DISTINCT FROM viewing.season_year
      AND t.age_group IS NOT DISTINCT FROM viewing.age_group
      AND public.normalize_team_name(t.name) = public.normalize_team_name(p_opponent_name)
    ORDER BY CASE WHEN t.listing_status = 'official' THEN 0 ELSE 1 END
    LIMIT 1;
  END IF;

  IF opponent_id IS NULL THEN
    RAISE EXCEPTION 'Choose an opponent or create a team';
  END IF;
  IF opponent_id = p_team_id THEN
    RAISE EXCEPTION 'A team cannot play itself';
  END IF;

  SELECT * INTO opponent FROM public.teams WHERE id = opponent_id AND active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Opponent team not found';
  END IF;
  IF opponent.sport_id IS DISTINCT FROM viewing.sport_id
     OR opponent.season IS DISTINCT FROM viewing.season
     OR opponent.season_year IS DISTINCT FROM viewing.season_year THEN
    RAISE EXCEPTION 'Opponent must share this team''s sport and season';
  END IF;

  IF outcome_text IS NULL AND p_team_score IS NOT NULL AND p_opponent_score IS NOT NULL THEN
    outcome_text := CASE
      WHEN p_team_score > p_opponent_score THEN 'win'
      WHEN p_team_score < p_opponent_score THEN 'loss'
      ELSE 'tie'
    END;
  END IF;

  IF p_team_game_id IS NULL THEN
    INSERT INTO public.team_games (
      team_id, date, time, event_type, opponent_name, opponent_team_id,
      location, notes, home_or_away, duration_minutes, outcome, team_score, opponent_score
    ) VALUES (
      p_team_id, p_date, p_time, 'game', opponent.name, opponent.id,
      NULLIF(btrim(COALESCE(p_location, '')), ''),
      NULLIF(btrim(COALESCE(p_notes, '')), ''),
      home_side, p_duration_minutes, outcome_text, p_team_score, p_opponent_score
    )
    RETURNING * INTO saved;
  ELSE
    UPDATE public.team_games
    SET date = p_date,
        time = p_time,
        event_type = 'game',
        opponent_name = opponent.name,
        opponent_team_id = opponent.id,
        location = NULLIF(btrim(COALESCE(p_location, '')), ''),
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        home_or_away = home_side,
        duration_minutes = p_duration_minutes,
        outcome = outcome_text,
        team_score = p_team_score,
        opponent_score = p_opponent_score,
        game_id = NULL,
        updated_at = NOW()
    WHERE id = p_team_game_id
    RETURNING * INTO saved;
  END IF;

  PERFORM public.match_calendar_game(saved.id);
  SELECT * INTO saved FROM public.team_games WHERE id = saved.id;

  IF previous_game_id IS NOT NULL AND previous_game_id IS DISTINCT FROM saved.game_id THEN
    PERFORM public.sync_shared_game_result(previous_game_id);
  END IF;

  IF email_text <> '' AND opponent.listing_status = 'unofficial' THEN
    UPDATE public.opponent_invites
    SET status = 'cancelled'
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) <> email_text;

    SELECT token INTO invite_token
    FROM public.opponent_invites
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) = email_text
    LIMIT 1;

    IF invite_token IS NULL THEN
      INSERT INTO public.opponent_invites (
        team_id, email, invited_by, scheduling_team_id, game_id, status
      ) VALUES (
        opponent.id, email_text, auth.uid(), p_team_id, saved.game_id, 'pending'
      )
      RETURNING token INTO invite_token;
    ELSE
      UPDATE public.opponent_invites
      SET game_id = COALESCE(saved.game_id, game_id),
          scheduling_team_id = COALESCE(scheduling_team_id, p_team_id)
      WHERE token = invite_token;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'game', to_jsonb(saved),
    'invite_token', invite_token,
    'opponent_team_id', opponent.id,
    'opponent_listing_status', opponent.listing_status
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.store_opponent_invite(
  p_team_id UUID,
  p_scheduling_team_id UUID,
  p_email TEXT,
  p_game_id UUID DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  email_text TEXT := lower(btrim(COALESCE(p_email, '')));
  invite_token UUID;
  opponent public.teams%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_staff(p_scheduling_team_id) THEN
    RAISE EXCEPTION 'Only team staff can invite an opponent';
  END IF;
  IF email_text = '' THEN
    RETURN NULL;
  END IF;
  SELECT * INTO opponent FROM public.teams WHERE id = p_team_id;
  IF NOT FOUND OR opponent.listing_status <> 'unofficial' THEN
    RAISE EXCEPTION 'Invites are only stored for unofficial teams';
  END IF;

  UPDATE public.opponent_invites
  SET status = 'cancelled'
  WHERE team_id = p_team_id
    AND status = 'pending'
    AND lower(email) <> email_text;

  SELECT token INTO invite_token
  FROM public.opponent_invites
  WHERE team_id = p_team_id
    AND status = 'pending'
    AND lower(email) = email_text
  LIMIT 1;

  IF invite_token IS NULL THEN
    INSERT INTO public.opponent_invites (
      team_id, email, invited_by, scheduling_team_id, game_id, status
    ) VALUES (
      p_team_id, email_text, auth.uid(), p_scheduling_team_id, p_game_id, 'pending'
    )
    RETURNING token INTO invite_token;
  END IF;

  RETURN invite_token;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_opponent_invite_preview(invite_token UUID)
RETURNS TABLE (
  email VARCHAR,
  status VARCHAR,
  team_name VARCHAR,
  scheduling_team_name VARCHAR
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    i.email,
    i.status,
    t.name,
    s.name
  FROM public.opponent_invites i
  JOIN public.teams t ON t.id = i.team_id
  LEFT JOIN public.teams s ON s.id = i.scheduling_team_id
  WHERE i.token = invite_token;
$$;

CREATE OR REPLACE FUNCTION public.claim_pending_opponent_invites()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  invite_row public.opponent_invites%ROWTYPE;
  claimed INTEGER := 0;
  user_email TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN 0;
  END IF;
  SELECT email INTO user_email FROM public.user_profiles WHERE id = auth.uid();
  IF user_email IS NULL THEN
    RETURN 0;
  END IF;

  FOR invite_row IN
    SELECT * FROM public.opponent_invites
    WHERE status = 'pending'
      AND lower(email) = lower(user_email)
  LOOP
    INSERT INTO public.team_staff (team_id, user_id, role)
    VALUES (invite_row.team_id, auth.uid(), 'director')
    ON CONFLICT (team_id, user_id) DO UPDATE SET role = 'director';

    UPDATE public.teams
    SET user_id = COALESCE(user_id, auth.uid()),
        listing_status = 'unofficial'
    WHERE id = invite_row.team_id;

    UPDATE public.opponent_invites
    SET status = 'accepted'
    WHERE id = invite_row.id;

    claimed := claimed + 1;
  END LOOP;

  RETURN claimed;
END;
$$;

-- Invite create-account cannot use public signup. Auth sends a confirmation
-- email, and hosted Auth rejects example.com and other test domains as invalid.
-- The invite link is the credential: staff copy it, and TeamTango does not send it.
CREATE OR REPLACE FUNCTION public.create_opponent_invite_account(
  invite_token UUID,
  new_password TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  invite_email TEXT;
  existing_id UUID;
  new_id UUID;
BEGIN
  IF new_password IS NULL OR char_length(new_password) < 6 THEN
    RAISE EXCEPTION 'Password must be at least 6 characters long';
  END IF;

  SELECT lower(btrim(i.email))
    INTO invite_email
  FROM public.opponent_invites i
  WHERE i.token = invite_token
    AND i.status = 'pending';

  IF invite_email IS NULL OR invite_email = '' THEN
    RAISE EXCEPTION 'This invite link is not valid.';
  END IF;

  SELECT u.id
    INTO existing_id
  FROM auth.users u
  WHERE lower(u.email) = invite_email
    AND u.deleted_at IS NULL
  LIMIT 1;

  IF existing_id IS NOT NULL THEN
    RETURN 'exists';
  END IF;

  new_id := gen_random_uuid();

  INSERT INTO auth.users (
    instance_id,
    id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    confirmation_token,
    recovery_token,
    email_change_token_new,
    email_change,
    email_change_token_current,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    is_sso_user,
    is_anonymous
  ) VALUES (
    '00000000-0000-0000-0000-000000000000',
    new_id,
    'authenticated',
    'authenticated',
    invite_email,
    extensions.crypt(new_password, extensions.gen_salt('bf', 10)),
    NOW(),
    '',
    '',
    '',
    '',
    '',
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('account_kind', 'manager', 'email_verified', true),
    NOW(),
    NOW(),
    FALSE,
    FALSE
  );

  INSERT INTO auth.identities (
    id,
    user_id,
    provider_id,
    identity_data,
    provider,
    last_sign_in_at,
    created_at,
    updated_at
  ) VALUES (
    gen_random_uuid(),
    new_id,
    new_id::text,
    jsonb_build_object(
      'sub', new_id::text,
      'email', invite_email,
      'email_verified', true,
      'phone_verified', false
    ),
    'email',
    NOW(),
    NOW(),
    NOW()
  );

  RETURN 'created';
END;
$$;

CREATE OR REPLACE FUNCTION public.list_unofficial_team_games(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  scheduling_team_name VARCHAR,
  game_date DATE,
  game_time TIME,
  opponent_name VARCHAR
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_manager(p_team_id) THEN
    RAISE EXCEPTION 'Only a manager can review this unofficial team';
  END IF;

  RETURN QUERY
  SELECT
    tg.id,
    scheduler.name,
    tg.date,
    tg.time,
    tg.opponent_name
  FROM public.team_games tg
  JOIN public.teams scheduler ON scheduler.id = tg.team_id
  WHERE tg.event_type = 'game'
    AND (tg.opponent_team_id = p_team_id OR tg.team_id = p_team_id)
  ORDER BY tg.date, tg.time NULLS LAST;
END;
$$;

CREATE OR REPLACE FUNCTION public.rewrite_team_reference(p_from UUID, p_to UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.team_games SET team_id = p_to WHERE team_id = p_from;
  UPDATE public.team_games SET opponent_team_id = p_to WHERE opponent_team_id = p_from;

  -- games stores team_a_id < team_b_id. Rewriting one side in isolation can
  -- violate that order, which blocked merging a stub onto an existing team.
  UPDATE public.games g
  SET team_a_id = ordered.team_a,
      team_b_id = ordered.team_b,
      team_a_score = CASE WHEN ordered.swapped THEN g.team_b_score ELSE g.team_a_score END,
      team_b_score = CASE WHEN ordered.swapped THEN g.team_a_score ELSE g.team_b_score END,
      result = CASE
        WHEN NOT ordered.swapped THEN g.result
        WHEN g.result = 'team_a' THEN 'team_b'
        WHEN g.result = 'team_b' THEN 'team_a'
        ELSE g.result
      END
  FROM (
    SELECT
      rewritten.id,
      LEAST(rewritten.new_a, rewritten.new_b) AS team_a,
      GREATEST(rewritten.new_a, rewritten.new_b) AS team_b,
      rewritten.new_a > rewritten.new_b AS swapped
    FROM (
      SELECT
        id,
        CASE WHEN team_a_id = p_from THEN p_to ELSE team_a_id END AS new_a,
        CASE WHEN team_b_id = p_from THEN p_to ELSE team_b_id END AS new_b
      FROM public.games
      WHERE team_a_id = p_from OR team_b_id = p_from
    ) rewritten
    WHERE rewritten.new_a <> rewritten.new_b
  ) ordered
  WHERE g.id = ordered.id;

  UPDATE public.games SET home_team_id = p_to WHERE home_team_id = p_from;
  UPDATE public.opponent_invites SET team_id = p_to WHERE team_id = p_from;
  UPDATE public.opponent_invites SET scheduling_team_id = p_to WHERE scheduling_team_id = p_from;
  UPDATE public.follows SET target_id = p_to WHERE target_kind = 'team' AND target_id = p_from;
  UPDATE public.team_availability SET team_id = p_to WHERE team_id = p_from;
  UPDATE public.match_requests SET requesting_team_id = p_to WHERE requesting_team_id = p_from;
  UPDATE public.match_requests SET target_team_id = p_to WHERE target_team_id = p_from;
  UPDATE public.notifications SET team_id = p_to WHERE team_id = p_from;
END;
$$;

CREATE OR REPLACE FUNCTION public.normalize_shared_game_pairs()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  game_row public.games%ROWTYPE;
  swap_id UUID;
  swap_score INTEGER;
BEGIN
  FOR game_row IN
    SELECT * FROM public.games WHERE team_a_id > team_b_id OR team_a_id = team_b_id
  LOOP
    IF game_row.team_a_id = game_row.team_b_id THEN
      UPDATE public.team_games SET game_id = NULL WHERE game_id = game_row.id;
      DELETE FROM public.games WHERE id = game_row.id;
      CONTINUE;
    END IF;
    swap_id := game_row.team_a_id;
    swap_score := game_row.team_a_score;
    UPDATE public.games
    SET team_a_id = game_row.team_b_id,
        team_b_id = swap_id,
        team_a_score = game_row.team_b_score,
        team_b_score = swap_score,
        result = CASE game_row.result
          WHEN 'team_a' THEN 'team_b'
          WHEN 'team_b' THEN 'team_a'
          ELSE game_row.result
        END
    WHERE id = game_row.id;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.rematch_games_for_team(p_team_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal RECORD;
BEGIN
  PERFORM public.normalize_shared_game_pairs();

  FOR cal IN
    SELECT id, game_id
    FROM public.team_games
    WHERE event_type = 'game'
      AND (team_id = p_team_id OR opponent_team_id = p_team_id)
  LOOP
    UPDATE public.team_games SET game_id = NULL WHERE id = cal.id;
    PERFORM public.match_calendar_game(cal.id);
    IF cal.game_id IS NOT NULL THEN
      PERFORM public.sync_shared_game_result(cal.game_id);
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_resolved_team_calendar_rows(p_team_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  inserted INTEGER := 0;
BEGIN
  INSERT INTO public.team_games (
    team_id, date, time, event_type, opponent_name, opponent_team_id, game_id,
    location, home_or_away, duration_minutes
  )
  SELECT
    p_team_id,
    src.date,
    src.time,
    'game',
    left(scheduler.name, 100),
    src.team_id,
    src.game_id,
    src.location,
    CASE src.home_or_away
      WHEN 'home' THEN 'away'
      WHEN 'away' THEN 'home'
      ELSE NULL
    END,
    src.duration_minutes
  FROM public.team_games src
  JOIN public.teams scheduler ON scheduler.id = src.team_id
  WHERE src.event_type = 'game'
    AND src.opponent_team_id = p_team_id
    AND src.team_id <> p_team_id
    AND NOT EXISTS (
      SELECT 1
      FROM public.team_games existing
      WHERE existing.team_id = p_team_id
        AND existing.event_type = 'game'
        AND existing.opponent_team_id = src.team_id
        AND existing.date = src.date
        AND (
          (src.game_id IS NOT NULL AND existing.game_id IS NOT DISTINCT FROM src.game_id)
          OR (
            (existing.game_id IS NULL OR src.game_id IS NULL OR existing.game_id = src.game_id)
            AND (src.time IS NULL OR existing.time IS NULL OR src.time = existing.time)
          )
        )
    );

  GET DIAGNOSTICS inserted = ROW_COUNT;
  RETURN inserted;
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_unofficial_team(
  p_stub_id UUID,
  p_target_id UUID,
  p_name TEXT,
  p_sport_id UUID,
  p_age_group TEXT,
  p_skill_level TEXT,
  p_phone TEXT,
  p_city TEXT,
  p_state TEXT,
  p_zip TEXT,
  p_home_venue TEXT,
  p_venue_address TEXT DEFAULT NULL,
  p_description TEXT DEFAULT NULL,
  p_season TEXT DEFAULT NULL,
  p_season_year INTEGER DEFAULT NULL,
  p_sport_details JSONB DEFAULT '{}'::jsonb,
  p_requires_guardian BOOLEAN DEFAULT TRUE
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  stub public.teams%ROWTYPE;
  target public.teams%ROWTYPE;
  surviving UUID;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_manager(p_stub_id) THEN
    RAISE EXCEPTION 'Only a manager of the unofficial team can resolve it';
  END IF;

  SELECT * INTO stub FROM public.teams WHERE id = p_stub_id;
  IF NOT FOUND OR stub.listing_status <> 'unofficial' OR stub.active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Unofficial team not found';
  END IF;

  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_skill_level, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_phone, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_city, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_state, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_zip, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_home_venue, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Fill the official team fields before resolving';
  END IF;

  IF p_target_id IS NULL OR p_target_id = p_stub_id THEN
    UPDATE public.teams
    SET name = btrim(p_name),
        sport_id = COALESCE(p_sport_id, stub.sport_id),
        age_group = COALESCE(NULLIF(btrim(p_age_group), ''), stub.age_group),
        skill_level = btrim(p_skill_level),
        phone = btrim(p_phone),
        city = btrim(p_city),
        state = btrim(p_state),
        zip = btrim(p_zip),
        home_venue = btrim(p_home_venue),
        venue_address = NULLIF(btrim(COALESCE(p_venue_address, '')), ''),
        description = NULLIF(btrim(COALESCE(p_description, '')), ''),
        season = COALESCE(NULLIF(btrim(p_season), ''), stub.season),
        season_year = COALESCE(p_season_year, stub.season_year),
        sport_details = COALESCE(p_sport_details, '{}'::jsonb),
        requires_guardian = COALESCE(p_requires_guardian, TRUE),
        requires_guardian_confirmed = TRUE,
        user_id = COALESCE(user_id, auth.uid()),
        listing_status = 'official',
        status = 'Active',
        active = TRUE
    WHERE id = p_stub_id;
    surviving := p_stub_id;
  ELSE
    SELECT * INTO target FROM public.teams WHERE id = p_target_id;
    IF NOT FOUND OR target.listing_status <> 'official' OR NOT public.is_team_manager(p_target_id) THEN
      RAISE EXCEPTION 'Match this unofficial team to an official team you manage';
    END IF;
    IF target.sport_id IS DISTINCT FROM stub.sport_id
       OR target.season IS DISTINCT FROM stub.season
       OR target.season_year IS DISTINCT FROM stub.season_year THEN
      RAISE EXCEPTION 'The official team must share this sport and season';
    END IF;

    UPDATE public.teams
    SET name = btrim(p_name),
        sport_id = COALESCE(p_sport_id, target.sport_id),
        age_group = COALESCE(NULLIF(btrim(p_age_group), ''), target.age_group),
        skill_level = btrim(p_skill_level),
        phone = btrim(p_phone),
        city = btrim(p_city),
        state = btrim(p_state),
        zip = btrim(p_zip),
        home_venue = btrim(p_home_venue),
        venue_address = NULLIF(btrim(COALESCE(p_venue_address, '')), ''),
        description = NULLIF(btrim(COALESCE(p_description, '')), ''),
        season = COALESCE(NULLIF(btrim(p_season), ''), target.season),
        season_year = COALESCE(p_season_year, target.season_year),
        sport_details = COALESCE(p_sport_details, target.sport_details),
        requires_guardian = COALESCE(p_requires_guardian, target.requires_guardian),
        requires_guardian_confirmed = TRUE
    WHERE id = p_target_id;

    PERFORM public.rewrite_team_reference(p_stub_id, p_target_id);

    INSERT INTO public.team_staff (team_id, user_id, role)
    SELECT p_target_id, ts.user_id, ts.role
    FROM public.team_staff ts
    WHERE ts.team_id = p_stub_id
    ON CONFLICT (team_id, user_id) DO NOTHING;

    UPDATE public.teams
    SET active = FALSE,
        status = 'Inactive',
        listing_status = 'unofficial',
        follower_rank = NULL
    WHERE id = p_stub_id;

    surviving := p_target_id;
  END IF;

  UPDATE public.team_games tg
  SET opponent_name = official.name
  FROM public.teams official
  WHERE official.id = surviving
    AND tg.opponent_team_id = surviving;

  PERFORM public.ensure_resolved_team_calendar_rows(surviving);
  PERFORM public.rematch_games_for_team(surviving);
  RETURN surviving;
END;
$$;

CREATE OR REPLACE FUNCTION public.backfill_name_only_games()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal RECORD;
  viewing public.teams%ROWTYPE;
  stub_id UUID;
  filled INTEGER := 0;
BEGIN
  FOR cal IN
    SELECT *
    FROM public.team_games
    WHERE event_type = 'game'
      AND opponent_team_id IS NULL
      AND opponent_name IS NOT NULL
      AND length(btrim(opponent_name)) > 0
  LOOP
    SELECT * INTO viewing FROM public.teams WHERE id = cal.team_id;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    SELECT t.id INTO stub_id
    FROM public.teams t
    WHERE t.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND t.season IS NOT DISTINCT FROM viewing.season
      AND t.season_year IS NOT DISTINCT FROM viewing.season_year
      AND t.age_group IS NOT DISTINCT FROM viewing.age_group
      AND public.normalize_team_name(t.name) = public.normalize_team_name(cal.opponent_name)
      AND t.listing_status = 'unofficial'
      AND t.active = TRUE
    ORDER BY t.created_at
    LIMIT 1;

    IF stub_id IS NULL THEN
      INSERT INTO public.teams (
        user_id, name, sport_id, age_group, skill_level, listing_status, created_by,
        season, season_year, status, active
      ) VALUES (
        NULL, btrim(cal.opponent_name), viewing.sport_id, viewing.age_group, NULL, 'unofficial', viewing.user_id,
        viewing.season, viewing.season_year, 'Active', TRUE
      )
      RETURNING id INTO stub_id;
    END IF;

    UPDATE public.team_games
    SET opponent_team_id = stub_id
    WHERE id = cal.id;

    PERFORM public.match_calendar_game(cal.id);
    filled := filled + 1;
  END LOOP;

  RETURN filled;
END;
$$;

CREATE OR REPLACE FUNCTION public.cleanup_shared_game_after_calendar_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF OLD.game_id IS NOT NULL THEN
    PERFORM public.sync_shared_game_result(OLD.game_id);
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS team_games_cleanup_shared_game ON public.team_games;
CREATE TRIGGER team_games_cleanup_shared_game
AFTER DELETE ON public.team_games
FOR EACH ROW
EXECUTE FUNCTION public.cleanup_shared_game_after_calendar_delete();

DROP POLICY IF EXISTS "Anyone can view teams" ON public.teams;
CREATE POLICY "Anyone can view teams" ON public.teams
  FOR SELECT USING (
    (listing_status = 'official' AND active = TRUE)
    OR public.is_team_staff(id)
  );

DROP POLICY IF EXISTS "Anyone can view team availability" ON public.team_availability;
CREATE POLICY "Anyone can view team availability" ON public.team_availability
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.teams t
      WHERE t.id = team_availability.team_id
        AND (
          (t.listing_status = 'official' AND t.active = TRUE)
          OR public.is_team_staff(t.id)
        )
    )
  );

DROP POLICY IF EXISTS "Anyone can view team games" ON public.team_games;
CREATE POLICY "Anyone can view team games" ON public.team_games
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.teams t
      WHERE t.id = team_games.team_id
        AND (
          (t.listing_status = 'official' AND t.active = TRUE)
          OR public.is_team_staff(t.id)
        )
    )
  );

ALTER TABLE public.games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.opponent_invites ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Staff can view shared games" ON public.games;
CREATE POLICY "Staff can view shared games" ON public.games
  FOR SELECT USING (
    public.is_team_staff(team_a_id) OR public.is_team_staff(team_b_id)
  );

DROP POLICY IF EXISTS "Staff can view opponent invites" ON public.opponent_invites;
CREATE POLICY "Staff can view opponent invites" ON public.opponent_invites
  FOR SELECT USING (
    public.is_team_staff(scheduling_team_id)
    OR public.is_team_staff(team_id)
    OR lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
  );

DROP POLICY IF EXISTS "Users manage own follows" ON public.follows;
CREATE POLICY "Users manage own follows" ON public.follows
  FOR ALL USING (user_id = auth.uid())
  WITH CHECK (
    user_id = auth.uid()
    AND (
      target_kind <> 'team'
      OR EXISTS (
        SELECT 1 FROM public.teams
        WHERE teams.id = target_id
          AND teams.listing_status = 'official'
          AND teams.active = TRUE
      )
    )
  );

GRANT SELECT (listing_status) ON public.teams TO anon, authenticated;
GRANT SELECT ON public.games TO authenticated;
GRANT SELECT ON public.opponent_invites TO authenticated;

REVOKE ALL ON FUNCTION public.lookup_opponents(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.find_or_create_unofficial_opponent(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.save_mapped_game(UUID, UUID, DATE, TIME, UUID, BOOLEAN, TEXT, TEXT, TEXT, INTEGER, TEXT, TEXT, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.store_opponent_invite(UUID, UUID, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_opponent_invite_preview(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_opponent_invite_account(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.claim_pending_opponent_invites() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_unofficial_team_games(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.backfill_name_only_games() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.match_calendar_game(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_shared_game_result(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rewrite_team_reference(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rematch_games_for_team(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_resolved_team_calendar_rows(UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.lookup_opponents(UUID, TEXT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_mapped_game(UUID, UUID, DATE, TIME, UUID, BOOLEAN, TEXT, TEXT, TEXT, INTEGER, TEXT, TEXT, TEXT, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.store_opponent_invite(UUID, UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_opponent_invite_preview(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_opponent_invite_account(UUID, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_opponent_invites() TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_unofficial_team_games(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN) TO authenticated;

SELECT public.backfill_name_only_games();
SELECT public.refresh_all_team_follower_ranks();


-- ---------------------------------------------------------------------------
-- Team feeds: permissions, auto-follow, inquiries, promotions, and reads
-- Safe to re-run. Messaging tables stay stored and unused by the app.
-- ---------------------------------------------------------------------------

ALTER TABLE public.follows
  ADD COLUMN IF NOT EXISTS is_assignment BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_kind_check;
ALTER TABLE public.notifications
  ADD CONSTRAINT notifications_kind_check
  CHECK (kind IN (
    'score', 'availability', 'follow', 'message',
    'feed', 'inquiry', 'promotion_request', 'promotion_result'
  ));

CREATE TABLE IF NOT EXISTS public.feed_posts (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  owner_kind VARCHAR(20) NOT NULL CHECK (owner_kind IN ('team', 'tournament')),
  owner_id UUID NOT NULL,
  author_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  author_role VARCHAR(20) NOT NULL,
  post_kind VARCHAR(20) NOT NULL DEFAULT 'feed' CHECK (post_kind IN ('feed', 'inquiry')),
  body TEXT NOT NULL,
  audience_players BOOLEAN NOT NULL DEFAULT FALSE,
  audience_guardians BOOLEAN NOT NULL DEFAULT FALSE,
  audience_staff BOOLEAN NOT NULL DEFAULT FALSE,
  is_public BOOLEAN NOT NULL DEFAULT FALSE,
  promotion_status VARCHAR(20) NOT NULL DEFAULT 'none'
    CHECK (promotion_status IN ('none', 'pending', 'approved', 'declined')),
  from_kind VARCHAR(20) CHECK (from_kind IN ('team', 'tournament')),
  from_id UUID,
  parent_id UUID REFERENCES public.feed_posts(id) ON DELETE CASCADE,
  team_game_id UUID,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT feed_posts_body_present CHECK (length(btrim(body)) > 0),
  CONSTRAINT feed_posts_inquiry_shape CHECK (
    (post_kind = 'feed' AND from_kind IS NULL AND from_id IS NULL)
    OR (post_kind = 'inquiry' AND from_kind IS NOT NULL AND from_id IS NOT NULL AND is_public = FALSE)
  )
);

CREATE TABLE IF NOT EXISTS public.feed_reactions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  post_id UUID REFERENCES public.feed_posts(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  emoji VARCHAR(32) NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (post_id, user_id)
);

DELETE FROM public.feed_reactions AS older
USING public.feed_reactions AS newer
WHERE older.post_id = newer.post_id
  AND older.user_id = newer.user_id
  AND (
    older.created_at < newer.created_at
    OR (older.created_at = newer.created_at AND older.id < newer.id)
  );

ALTER TABLE public.feed_reactions DROP CONSTRAINT IF EXISTS feed_reactions_post_id_user_id_emoji_key;
ALTER TABLE public.feed_reactions DROP CONSTRAINT IF EXISTS feed_reactions_one_per_user;
ALTER TABLE public.feed_reactions
  ADD CONSTRAINT feed_reactions_one_per_user UNIQUE (post_id, user_id);

CREATE TABLE IF NOT EXISTS public.feed_reads (
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  item_kind VARCHAR(20) NOT NULL CHECK (item_kind IN ('post', 'inquiry', 'score', 'availability')),
  item_id UUID NOT NULL,
  read_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, item_kind, item_id)
);

CREATE INDEX IF NOT EXISTS idx_feed_posts_owner_created
  ON public.feed_posts (owner_kind, owner_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_feed_posts_public_team
  ON public.feed_posts (owner_id, created_at DESC)
  WHERE post_kind = 'feed' AND is_public = TRUE AND owner_kind = 'team';
CREATE INDEX IF NOT EXISTS idx_feed_posts_inquiry_owner
  ON public.feed_posts (owner_kind, owner_id, created_at DESC)
  WHERE post_kind = 'inquiry';
CREATE INDEX IF NOT EXISTS idx_feed_posts_from
  ON public.feed_posts (from_kind, from_id)
  WHERE post_kind = 'inquiry';
CREATE INDEX IF NOT EXISTS idx_feed_posts_parent
  ON public.feed_posts (parent_id, created_at)
  WHERE parent_id IS NOT NULL;

ALTER TABLE public.feed_posts
  ADD COLUMN IF NOT EXISTS team_game_id UUID;

-- Private tournament posts: the team that started one, and whether it went to several teams.
ALTER TABLE public.feed_posts
  ADD COLUMN IF NOT EXISTS origin_team_id UUID REFERENCES public.teams(id) ON DELETE SET NULL;
ALTER TABLE public.feed_posts
  ADD COLUMN IF NOT EXISTS multi_team BOOLEAN NOT NULL DEFAULT FALSE;

CREATE TABLE IF NOT EXISTS public.feed_post_teams (
  post_id UUID REFERENCES public.feed_posts(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (post_id, team_id)
);
CREATE INDEX IF NOT EXISTS idx_feed_post_teams_team ON public.feed_post_teams (team_id, post_id);
ALTER TABLE public.feed_post_teams ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.feed_post_teams FROM anon, authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'feed_posts_team_game_id_fkey'
  ) THEN
    ALTER TABLE public.feed_posts
      ADD CONSTRAINT feed_posts_team_game_id_fkey
      FOREIGN KEY (team_game_id) REFERENCES public.team_games(id) ON DELETE CASCADE;
  END IF;
END;
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_feed_posts_team_game
  ON public.feed_posts (team_game_id)
  WHERE team_game_id IS NOT NULL AND parent_id IS NULL;
CREATE INDEX IF NOT EXISTS idx_follows_assignment
  ON public.follows (user_id, is_assignment);

ALTER TABLE public.feed_reactions DROP CONSTRAINT IF EXISTS feed_reactions_emoji_allowed;
ALTER TABLE public.feed_reactions
  ADD CONSTRAINT feed_reactions_emoji_allowed
  CHECK (emoji IN ('up', 'down', 'heart'));

DROP TRIGGER IF EXISTS update_feed_posts_updated_at ON public.feed_posts;
CREATE TRIGGER update_feed_posts_updated_at
BEFORE UPDATE ON public.feed_posts
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.team_feed_role(team_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN user_uuid IS NULL THEN NULL
    WHEN EXISTS (
      SELECT 1 FROM public.team_staff
      WHERE team_id = team_uuid AND user_id = user_uuid AND role IN ('director', 'manager', 'coach')
    ) OR EXISTS (
      SELECT 1 FROM public.teams WHERE id = team_uuid AND user_id = user_uuid
    ) THEN 'staff'
    WHEN EXISTS (
      SELECT 1
      FROM public.player_users pu
      JOIN public.team_roster tr ON tr.player_id = pu.player_id
      WHERE tr.team_id = team_uuid
        AND pu.user_id = user_uuid
        AND pu.relationship IN ('parent', 'guardian')
    ) THEN 'guardian'
    WHEN EXISTS (
      SELECT 1
      FROM public.player_users pu
      JOIN public.team_roster tr ON tr.player_id = pu.player_id
      WHERE tr.team_id = team_uuid
        AND pu.user_id = user_uuid
        AND pu.relationship = 'player'
    ) THEN 'player'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.tournament_feed_role(tournament_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN user_uuid IS NULL THEN NULL
    WHEN EXISTS (
      SELECT 1 FROM public.tournament_staff
      WHERE tournament_id = tournament_uuid AND user_id = user_uuid
    ) OR EXISTS (
      SELECT 1 FROM public.tournaments WHERE id = tournament_uuid AND user_id = user_uuid
    ) THEN 'staff'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.team_is_publicly_listed(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid
      AND listing_status = 'official'
      AND active = TRUE
  );
$$;

-- Staff of an addressed team that is still registered in the tournament.
CREATE OR REPLACE FUNCTION public.is_private_post_recipient(post_uuid UUID, tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN FALSE;
  END IF;
  RETURN EXISTS (
    SELECT 1
    FROM public.feed_post_teams audience
    JOIN public.tournament_registrations registration
      ON registration.tournament_id = tournament_uuid
     AND registration.team_id = audience.team_id
     AND registration.status = 'registered'
    WHERE audience.post_id = post_uuid
      AND public.is_team_staff(audience.team_id)
  );
END;
$$;
REVOKE ALL ON FUNCTION public.is_private_post_recipient(UUID, UUID) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.notify_tournament_private_post(root public.feed_posts, reply public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  tournament_name TEXT;
  origin_name TEXT;
  is_reply BOOLEAN := reply.id IS NOT NULL;
  sender UUID := root.author_id;
  message TEXT;
  heading TEXT;
  details JSONB;
BEGIN
  IF is_reply THEN
    sender := reply.author_id;
  END IF;
  SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
  SELECT name INTO origin_name FROM public.teams WHERE id = root.origin_team_id;
  message := left(public.feed_body_plain(CASE WHEN is_reply THEN reply.body ELSE root.body END), 140);
  heading := left(CASE
    WHEN is_reply THEN COALESCE(tournament_name, 'A tournament') || ' private reply'
    WHEN origin_name IS NOT NULL THEN origin_name || ' messaged ' || COALESCE(tournament_name, 'your tournament')
    ELSE COALESCE(tournament_name, 'A tournament') || ' sent a private post'
  END, 160);
  details := jsonb_build_object(
    'post_id', root.id,
    'owner_kind', 'tournament',
    'owner_id', root.owner_id,
    'is_public', FALSE
  );
  IF is_reply THEN
    details := details || jsonb_build_object('reply_id', reply.id);
  END IF;

  INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
  SELECT recipients.user_id, 'feed', heading, message, root.owner_id, details
  FROM (
    SELECT staff.user_id FROM public.tournament_staff staff WHERE staff.tournament_id = root.owner_id
    UNION
    SELECT t.user_id FROM public.tournaments t WHERE t.id = root.owner_id AND t.user_id IS NOT NULL
    UNION
    SELECT staff.user_id
    FROM public.feed_post_teams audience
    JOIN public.tournament_registrations registration
      ON registration.tournament_id = root.owner_id
     AND registration.team_id = audience.team_id
     AND registration.status = 'registered'
    JOIN public.team_staff staff ON staff.team_id = audience.team_id
    WHERE audience.post_id = root.id
    UNION
    SELECT team.user_id
    FROM public.feed_post_teams audience
    JOIN public.tournament_registrations registration
      ON registration.tournament_id = root.owner_id
     AND registration.team_id = audience.team_id
     AND registration.status = 'registered'
    JOIN public.teams team ON team.id = audience.team_id
    WHERE audience.post_id = root.id AND team.user_id IS NOT NULL
  ) recipients
  WHERE recipients.user_id IS DISTINCT FROM sender;
END;
$$;
REVOKE ALL ON FUNCTION public.notify_tournament_private_post(public.feed_posts, public.feed_posts) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.can_select_feed_post(post_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  reader UUID := auth.uid();
  role TEXT;
BEGIN
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  WHILE post.parent_id IS NOT NULL LOOP
    SELECT * INTO post FROM public.feed_posts WHERE id = post.parent_id;
    IF NOT FOUND THEN
      RETURN FALSE;
    END IF;
  END LOOP;

  IF post.post_kind = 'inquiry' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.author_id = reader THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'team' AND public.is_team_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'tournament' AND public.is_tournament_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'team' AND public.is_team_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'tournament' AND public.is_tournament_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.is_public THEN
      RETURN TRUE;
    END IF;
    RETURN public.is_tournament_staff(post.owner_id)
      OR public.is_private_post_recipient(post.id, post.owner_id);
  END IF;

  IF post.is_public AND public.team_is_publicly_listed(post.owner_id) THEN
    RETURN TRUE;
  END IF;

  IF reader IS NULL THEN
    RETURN FALSE;
  END IF;

  IF post.author_id = reader THEN
    RETURN TRUE;
  END IF;

  role := public.team_feed_role(post.owner_id, reader);
  IF role = 'staff' THEN
    RETURN TRUE;
  END IF;
  IF role = 'guardian' AND (post.audience_guardians OR post.is_public) THEN
    RETURN TRUE;
  END IF;
  IF role = 'player' AND (post.audience_players OR post.is_public) THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.normalize_team_feed_audience(
  role TEXT,
  want_players BOOLEAN,
  want_guardians BOOLEAN,
  want_staff BOOLEAN,
  want_public BOOLEAN,
  team_uuid UUID
)
RETURNS TABLE (
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
  official BOOLEAN := public.team_is_publicly_listed(team_uuid);
BEGIN
  IF role = 'player' THEN
    IF want_public THEN
      RAISE EXCEPTION 'Players cannot publish a post. Ask staff to promote it.';
    END IF;
    IF NOT (COALESCE(want_players, FALSE) OR COALESCE(want_guardians, FALSE) OR COALESCE(want_staff, FALSE)) THEN
      RAISE EXCEPTION 'Choose at least one audience.';
    END IF;
    audience_players := COALESCE(want_players, FALSE);
    audience_guardians := COALESCE(want_guardians, FALSE);
    audience_staff := COALESCE(want_staff, FALSE);
    is_public := FALSE;
    RETURN NEXT;
    RETURN;
  END IF;

  IF role = 'guardian' THEN
    IF COALESCE(want_players, FALSE) THEN
      RAISE EXCEPTION 'A guardian post cannot include players.';
    END IF;
    IF want_public THEN
      RAISE EXCEPTION 'Guardians cannot publish a post. Ask staff to promote it.';
    END IF;
    IF NOT (COALESCE(want_guardians, FALSE) OR COALESCE(want_staff, FALSE)) THEN
      RAISE EXCEPTION 'Choose parents, staff, or both.';
    END IF;
    audience_players := FALSE;
    audience_guardians := COALESCE(want_guardians, FALSE);
    audience_staff := COALESCE(want_staff, FALSE);
    is_public := FALSE;
    RETURN NEXT;
    RETURN;
  END IF;

  IF role = 'staff' THEN
    IF COALESCE(want_public, FALSE) AND NOT official THEN
      RAISE EXCEPTION 'Public posts stay off until this team is official.';
    END IF;
    audience_players := COALESCE(want_players, FALSE);
    audience_guardians := COALESCE(want_guardians, FALSE);
    audience_staff := TRUE;
    is_public := COALESCE(want_public, FALSE) AND official;
    RETURN NEXT;
    RETURN;
  END IF;

  RAISE EXCEPTION 'You cannot post on this team.';
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_feed_audience(post public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_name TEXT;
  tournament_name TEXT;
  author_name TEXT;
BEGIN
  author_name := COALESCE(public.user_display_name(post.author_id), 'TeamTango user');

  IF post.post_kind = 'inquiry' THEN
    IF post.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(team_name, 'your team'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.team_staff staff
      WHERE staff.team_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(tournament_name, 'your tournament'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    END IF;
    RETURN;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF NOT post.is_public THEN
      PERFORM public.notify_tournament_private_post(post, NULL);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id,
           'feed',
           COALESCE(tournament_name, 'A tournament') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'tournament',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id;
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;

  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id,
         CASE WHEN post.promotion_status = 'pending' THEN 'promotion_request' ELSE 'feed' END,
         CASE
           WHEN post.promotion_status = 'pending' THEN 'Promotion requested on ' || COALESCE(team_name, 'your team')
           ELSE COALESCE(team_name, 'A team') || ' posted'
         END,
         left(public.feed_body_plain(post.body), 140),
         post.owner_id,
         jsonb_build_object(
           'post_id', post.id,
           'owner_kind', 'team',
           'owner_id', post.owner_id,
           'is_public', post.is_public
         )
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = post.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = post.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = post.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM post.author_id
    AND (
      public.team_feed_role(post.owner_id, members.user_id) = 'staff'
      OR post.is_public
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'guardian'
        AND post.audience_guardians
      )
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'player'
        AND post.audience_players
      )
    );

  IF post.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id,
           'feed',
           COALESCE(team_name, 'A team') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'team',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, post.owner_id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_team_feed_post(
  team_uuid UUID,
  post_body TEXT,
  want_players BOOLEAN DEFAULT TRUE,
  want_guardians BOOLEAN DEFAULT TRUE,
  want_staff BOOLEAN DEFAULT TRUE,
  want_public BOOLEAN DEFAULT FALSE
)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  role TEXT;
  audience RECORD;
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to post.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Posts can be up to 2000 characters.';
  END IF;
  IF NOT public.can_access_team(team_uuid) THEN
    RAISE EXCEPTION 'You cannot post on this team.';
  END IF;

  role := public.team_feed_role(team_uuid, auth.uid());
  IF role = 'player' AND want_players IS NULL THEN
    want_players := TRUE;
    want_guardians := TRUE;
    want_staff := TRUE;
  END IF;

  SELECT * INTO audience
  FROM public.normalize_team_feed_audience(role, want_players, want_guardians, want_staff, want_public, team_uuid);

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status
  ) VALUES (
    'team', team_uuid, auth.uid(), role, 'feed', cleaned,
    audience.audience_players, audience.audience_guardians, audience.audience_staff,
    audience.is_public,
    CASE WHEN audience.is_public THEN 'approved' ELSE 'none' END
  )
  RETURNING * INTO created;

  PERFORM public.notify_feed_audience(created);
  RETURN created;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_feed_post(
  post_uuid UUID,
  post_body TEXT,
  want_players BOOLEAN DEFAULT NULL,
  want_guardians BOOLEAN DEFAULT NULL,
  want_staff BOOLEAN DEFAULT NULL
)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  role TEXT;
  audience RECORD;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to edit a post.';
  END IF;
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;
  IF post.team_game_id IS NOT NULL THEN
    RAISE EXCEPTION 'Outcome posts are updated from the game result.';
  END IF;
  IF post.author_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Only the author can edit this post.';
  END IF;
  IF post.owner_kind = 'tournament' AND post.post_kind = 'feed' AND NOT post.is_public
     AND NOT public.can_select_feed_post(post.id) THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;

  IF post.parent_id IS NOT NULL OR post.owner_kind IN ('tournament', 'training') OR post.post_kind = 'inquiry' THEN
    UPDATE public.feed_posts SET body = cleaned WHERE id = post_uuid RETURNING * INTO post;
    RETURN post;
  END IF;

  role := public.team_feed_role(post.owner_id, auth.uid());
  SELECT * INTO audience
  FROM public.normalize_team_feed_audience(
    role,
    COALESCE(want_players, post.audience_players),
    COALESCE(want_guardians, post.audience_guardians),
    COALESCE(want_staff, post.audience_staff),
    FALSE,
    post.owner_id
  );

  UPDATE public.feed_posts
  SET body = cleaned,
      audience_players = audience.audience_players,
      audience_guardians = audience.audience_guardians,
      audience_staff = audience.audience_staff
  WHERE id = post_uuid
  RETURNING * INTO post;
  RETURN post;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_feed_post(post_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to delete a post.';
  END IF;
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;
  IF post.team_game_id IS NOT NULL THEN
    RAISE EXCEPTION 'Outcome posts stay with the game result.';
  END IF;

  IF post.owner_kind = 'tournament' AND post.post_kind = 'feed' AND NOT post.is_public
     AND NOT public.can_select_feed_post(post.id) THEN
    RAISE EXCEPTION 'You cannot delete this post.';
  END IF;

  IF post.author_id = auth.uid() THEN
    DELETE FROM public.feed_posts WHERE id = post_uuid;
    RETURN;
  END IF;

  IF post.post_kind = 'inquiry' THEN
    RAISE EXCEPTION 'Only the author can delete an inquiry.';
  END IF;

  IF post.owner_kind = 'team' AND public.is_team_staff(post.owner_id) THEN
    DELETE FROM public.feed_posts WHERE id = post_uuid;
    RETURN;
  END IF;

  IF post.owner_kind = 'tournament' AND public.is_tournament_staff(post.owner_id) THEN
    DELETE FROM public.feed_posts WHERE id = post_uuid;
    RETURN;
  END IF;

  IF post.owner_kind = 'training' AND public.is_training_staff(post.owner_id) THEN
    DELETE FROM public.feed_posts WHERE id = post_uuid;
    RETURN;
  END IF;

  RAISE EXCEPTION 'You cannot delete this post.';
END;
$$;

CREATE OR REPLACE FUNCTION public.request_feed_promotion(post_uuid UUID)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to request a promotion.';
  END IF;
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND OR post.post_kind <> 'feed' OR post.owner_kind <> 'team' OR post.parent_id IS NOT NULL THEN
    RAISE EXCEPTION 'That post cannot be promoted.';
  END IF;
  IF NOT public.team_is_publicly_listed(post.owner_id) THEN
    RAISE EXCEPTION 'Public posts stay off until this team is official.';
  END IF;
  IF post.is_public THEN
    RAISE EXCEPTION 'This post is already public.';
  END IF;
  IF post.promotion_status = 'pending' THEN
    RAISE EXCEPTION 'This post is already waiting for staff.';
  END IF;
  IF NOT public.can_select_feed_post(post.id) THEN
    RAISE EXCEPTION 'You cannot promote this post.';
  END IF;

  role := public.team_feed_role(post.owner_id, auth.uid());
  IF role NOT IN ('player', 'guardian') THEN
    RAISE EXCEPTION 'Players and guardians request promotion. Staff publish directly.';
  END IF;

  UPDATE public.feed_posts
  SET promotion_status = 'pending'
  WHERE id = post_uuid
  RETURNING * INTO post;

  PERFORM public.notify_feed_audience(post);
  RETURN post;
END;
$$;

CREATE OR REPLACE FUNCTION public.review_feed_promotion(post_uuid UUID, approve BOOLEAN)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  team_name TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to review a promotion.';
  END IF;
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND OR post.post_kind <> 'feed' OR post.owner_kind <> 'team' THEN
    RAISE EXCEPTION 'That post cannot be reviewed.';
  END IF;
  IF NOT public.is_team_staff(post.owner_id) THEN
    RAISE EXCEPTION 'Only a manager or coach can review a promotion.';
  END IF;
  IF post.promotion_status <> 'pending' THEN
    RAISE EXCEPTION 'This post is not waiting for review.';
  END IF;

  UPDATE public.feed_posts
  SET is_public = approve,
      promotion_status = CASE WHEN approve THEN 'approved' ELSE 'declined' END
  WHERE id = post_uuid
  RETURNING * INTO post;

  SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;
  IF post.author_id IS NOT NULL THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    VALUES (
      post.author_id,
      'promotion_result',
      CASE WHEN approve THEN 'Your post is public' ELSE 'Your promotion was declined' END,
      COALESCE(team_name, 'Your team') || ': ' || left(public.feed_body_plain(post.body), 120),
      post.owner_id,
      jsonb_build_object(
        'post_id', post.id,
        'owner_kind', 'team',
        'owner_id', post.owner_id,
        'approved', approve
      )
    );
  END IF;

  IF approve THEN
    PERFORM public.notify_feed_audience(post);
  END IF;
  RETURN post;
END;
$$;

CREATE OR REPLACE FUNCTION public.unpublish_feed_post(post_uuid UUID)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to unpublish a post.';
  END IF;
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND OR post.post_kind <> 'feed' OR post.owner_kind <> 'team' THEN
    RAISE EXCEPTION 'That post cannot be unpublished.';
  END IF;
  IF post.team_game_id IS NOT NULL THEN
    RAISE EXCEPTION 'Outcome posts stay with the game result.';
  END IF;
  IF NOT public.is_team_staff(post.owner_id) THEN
    RAISE EXCEPTION 'Only a manager or coach can unpublish a post.';
  END IF;

  UPDATE public.feed_posts
  SET is_public = FALSE,
      promotion_status = CASE WHEN promotion_status = 'approved' THEN 'none' ELSE promotion_status END
  WHERE id = post_uuid
  RETURNING * INTO post;
  RETURN post;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_tournament_feed_post(tournament_uuid UUID, post_body TEXT)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to post.';
  END IF;
  IF NOT public.is_tournament_staff(tournament_uuid) THEN
    RAISE EXCEPTION 'Only tournament staff can post.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Posts can be up to 2000 characters.';
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status
  ) VALUES (
    'tournament', tournament_uuid, auth.uid(), 'staff', 'feed', cleaned,
    FALSE, FALSE, TRUE, TRUE, 'approved'
  )
  RETURNING * INTO created;

  PERFORM public.notify_feed_audience(created);
  RETURN created;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_inquiry_post(
  target_kind TEXT,
  target_id UUID,
  from_kind TEXT,
  from_id UUID,
  post_body TEXT
)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to post to staff.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Posts can be up to 2000 characters.';
  END IF;
  IF target_kind NOT IN ('team', 'tournament') OR from_kind NOT IN ('team', 'tournament') THEN
    RAISE EXCEPTION 'Choose a team or tournament.';
  END IF;
  IF from_kind = 'team' AND NOT public.is_team_staff(from_id) THEN
    RAISE EXCEPTION 'Only team staff can post to staff.';
  END IF;
  IF from_kind = 'tournament' AND NOT public.is_tournament_staff(from_id) THEN
    RAISE EXCEPTION 'Only tournament staff can post to staff.';
  END IF;
  IF from_kind = target_kind AND from_id = target_id THEN
    RAISE EXCEPTION 'Staff cannot inquire with their own assignment.';
  END IF;
  IF target_kind = 'team' AND NOT public.team_is_publicly_listed(target_id) THEN
    RAISE EXCEPTION 'That team cannot take a staff inquiry.';
  END IF;
  IF target_kind = 'tournament' AND NOT public.is_published_tournament(target_id) THEN
    RAISE EXCEPTION 'That tournament cannot take a staff inquiry.';
  END IF;
  IF from_kind = 'tournament' AND target_kind <> 'team' THEN
    RAISE EXCEPTION 'A tournament inquiry goes to a team.';
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status,
    from_kind, from_id
  ) VALUES (
    target_kind, target_id, auth.uid(), 'staff', 'inquiry', cleaned,
    FALSE, FALSE, TRUE, FALSE, 'none',
    from_kind, from_id
  )
  RETURNING * INTO created;

  PERFORM public.notify_feed_audience(created);
  RETURN created;
END;
$$;

DROP FUNCTION IF EXISTS public.get_feed_descendants(UUID[]);
DROP FUNCTION IF EXISTS public.get_team_promotions(UUID);
DROP FUNCTION IF EXISTS public.get_assignment_inquiries(TEXT, UUID);
DROP FUNCTION IF EXISTS public.get_tournament_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]);
DROP FUNCTION IF EXISTS public.get_tournament_feed(UUID);
DROP FUNCTION IF EXISTS public.get_public_team_posts(UUID);
DROP FUNCTION IF EXISTS public.get_team_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]);
DROP FUNCTION IF EXISTS public.get_team_feed(UUID);
DROP FUNCTION IF EXISTS public.feed_post_row(public.feed_posts);

CREATE OR REPLACE FUNCTION public.feed_post_row(post public.feed_posts)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    post.id,
    post.owner_kind::TEXT,
    post.owner_id,
    post.author_id,
    CASE
      WHEN post.team_game_id IS NOT NULL AND post.owner_kind = 'team' AND post.author_id IS NULL
        THEN COALESCE((SELECT name FROM public.teams WHERE id = post.owner_id), 'TeamTango user')
      ELSE COALESCE(public.user_display_name(post.author_id), 'TeamTango user')
    END,
    post.author_role::TEXT,
    post.post_kind::TEXT,
    post.body,
    post.audience_players,
    post.audience_guardians,
    post.audience_staff,
    post.is_public,
    post.promotion_status::TEXT,
    post.from_kind::TEXT,
    post.from_id,
    CASE
      WHEN post.from_kind = 'team' THEN (SELECT name FROM public.teams WHERE id = post.from_id)
      WHEN post.from_kind = 'tournament' THEN (SELECT name FROM public.tournaments WHERE id = post.from_id)
      ELSE NULL
    END,
    CASE
      WHEN post.owner_kind = 'team' THEN (SELECT name FROM public.teams WHERE id = post.owner_id)
      ELSE (SELECT name FROM public.tournaments WHERE id = post.owner_id)
    END,
    post.created_at,
    post.updated_at,
    post.parent_id,
    (
      SELECT COUNT(*)::INTEGER
      FROM public.feed_posts child
      WHERE child.parent_id = post.id
        AND public.can_select_feed_post(child.id)
    ),
    (SELECT COUNT(*)::INTEGER FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'up'),
    (SELECT COUNT(*)::INTEGER FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'down'),
    (SELECT COUNT(*)::INTEGER FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'heart'),
    EXISTS (
      SELECT 1 FROM public.feed_reactions r
      WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'up'
    ),
    EXISTS (
      SELECT 1 FROM public.feed_reactions r
      WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'down'
    ),
    EXISTS (
      SELECT 1 FROM public.feed_reactions r
      WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'heart'
    ),
    post.team_game_id,
    public.user_avatar_url(post.author_id);
$$;

CREATE OR REPLACE FUNCTION public.get_team_feed(
  team_uuid UUID,
  p_limit INTEGER DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_after_created_at TIMESTAMPTZ DEFAULT NULL,
  p_after_id UUID DEFAULT NULL,
  p_post_ids UUID[] DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE post.owner_kind = 'team'
    AND post.owner_id = team_uuid
    AND post.post_kind = 'feed'
    AND post.parent_id IS NULL
    AND public.can_select_feed_post(post.id)
    AND (p_post_ids IS NULL OR post.id = ANY (p_post_ids))
    AND (
      p_before_created_at IS NULL
      OR (post.created_at, post.id) < (
        p_before_created_at,
        COALESCE(p_before_id, '00000000-0000-0000-0000-000000000000'::uuid)
      )
    )
    AND (
      p_after_created_at IS NULL
      OR (post.created_at, post.id) > (
        p_after_created_at,
        COALESCE(p_after_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
      )
    )
  ORDER BY
    CASE WHEN p_after_created_at IS NOT NULL THEN post.created_at END ASC,
    CASE WHEN p_after_created_at IS NOT NULL THEN post.id END ASC,
    CASE WHEN p_after_created_at IS NULL THEN post.created_at END DESC,
    CASE WHEN p_after_created_at IS NULL THEN post.id END DESC
  LIMIT CASE
    WHEN p_post_ids IS NOT NULL OR p_limit IS NULL THEN NULL
    ELSE GREATEST(1, LEAST(p_limit, 100))
  END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_team_posts(team_uuid UUID)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE post.owner_kind = 'team'
    AND post.owner_id = team_uuid
    AND post.post_kind = 'feed'
    AND post.parent_id IS NULL
    AND post.is_public = TRUE
    AND public.team_is_publicly_listed(team_uuid)
  ORDER BY post.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.get_tournament_feed(
  tournament_uuid UUID,
  p_limit INTEGER DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_after_created_at TIMESTAMPTZ DEFAULT NULL,
  p_after_id UUID DEFAULT NULL,
  p_post_ids UUID[] DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE auth.uid() IS NOT NULL
    AND post.owner_kind = 'tournament'
    AND post.owner_id = tournament_uuid
    AND post.post_kind = 'feed'
    AND post.is_public = TRUE
    AND post.parent_id IS NULL
    AND public.can_select_feed_post(post.id)
    AND (p_post_ids IS NULL OR post.id = ANY (p_post_ids))
    AND (
      p_before_created_at IS NULL
      OR (post.created_at, post.id) < (
        p_before_created_at,
        COALESCE(p_before_id, '00000000-0000-0000-0000-000000000000'::uuid)
      )
    )
    AND (
      p_after_created_at IS NULL
      OR (post.created_at, post.id) > (
        p_after_created_at,
        COALESCE(p_after_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
      )
    )
  ORDER BY
    CASE WHEN p_after_created_at IS NOT NULL THEN post.created_at END ASC,
    CASE WHEN p_after_created_at IS NOT NULL THEN post.id END ASC,
    CASE WHEN p_after_created_at IS NULL THEN post.created_at END DESC,
    CASE WHEN p_after_created_at IS NULL THEN post.id END DESC
  LIMIT CASE
    WHEN p_post_ids IS NOT NULL OR p_limit IS NULL THEN NULL
    ELSE GREATEST(1, LEAST(p_limit, 100))
  END;
$$;

CREATE OR REPLACE FUNCTION public.get_assignment_inquiries(p_owner_kind TEXT, p_owner_id UUID)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE post.post_kind = 'inquiry'
    AND post.parent_id IS NULL
    AND public.can_select_feed_post(post.id)
    AND (
      (post.owner_kind = p_owner_kind AND post.owner_id = p_owner_id)
      OR (post.from_kind = p_owner_kind AND post.from_id = p_owner_id)
    )
  ORDER BY post.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.get_team_promotions(team_uuid UUID)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE public.is_team_staff(team_uuid)
    AND post.owner_kind = 'team'
    AND post.owner_id = team_uuid
    AND post.post_kind = 'feed'
    AND post.parent_id IS NULL
    AND post.promotion_status = 'pending'
  ORDER BY post.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.get_feed_descendants(p_root_ids UUID[])
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH RECURSIVE tree AS (
    SELECT post.*
    FROM public.feed_posts post
    WHERE post.parent_id = ANY (COALESCE(p_root_ids, ARRAY[]::UUID[]))
    UNION ALL
    SELECT child.*
    FROM public.feed_posts child
    JOIN tree ON child.parent_id = tree.id
  )
  SELECT row.*
  FROM tree
  CROSS JOIN LATERAL public.feed_post_row(tree) row
  WHERE public.can_select_feed_post(tree.id)
  ORDER BY tree.created_at ASC;
$$;

CREATE OR REPLACE FUNCTION public.create_feed_reply(p_parent_id UUID, post_body TEXT)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  parent public.feed_posts%ROWTYPE;
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
  role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to reply.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a reply first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Replies can be up to 2000 characters.';
  END IF;

  SELECT * INTO parent FROM public.feed_posts WHERE id = p_parent_id;
  IF NOT FOUND OR NOT public.can_select_feed_post(parent.id) THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;
  IF parent.multi_team THEN
    RAISE EXCEPTION 'Posts sent to several teams do not take replies. Start a new private post.';
  END IF;

  IF parent.owner_kind = 'team' THEN
    role := COALESCE(public.team_feed_role(parent.owner_id, auth.uid()), 'viewer');
  ELSIF parent.owner_kind = 'tournament' THEN
    role := COALESCE(public.tournament_feed_role(parent.owner_id, auth.uid()), 'viewer');
  ELSE
    role := 'viewer';
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status,
    from_kind, from_id, parent_id
  ) VALUES (
    parent.owner_kind, parent.owner_id, auth.uid(), role, parent.post_kind, cleaned,
    parent.audience_players, parent.audience_guardians, parent.audience_staff, parent.is_public, 'none',
    parent.from_kind, parent.from_id, parent.id
  )
  RETURNING * INTO created;

  PERFORM public.notify_feed_reply(created);
  RETURN created;
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_feed_reaction(p_post_id UUID, p_emoji TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cleaned TEXT := lower(btrim(COALESCE(p_emoji, '')));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to react.';
  END IF;
  IF cleaned NOT IN ('up', 'down', 'heart') THEN
    RAISE EXCEPTION 'Reactions are thumbs up, thumbs down, or heart.';
  END IF;
  IF NOT public.can_select_feed_post(p_post_id) THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.feed_reactions
    WHERE post_id = p_post_id AND user_id = auth.uid() AND emoji = cleaned
  ) THEN
    DELETE FROM public.feed_reactions
    WHERE post_id = p_post_id AND user_id = auth.uid();
  ELSE
    DELETE FROM public.feed_reactions
    WHERE post_id = p_post_id AND user_id = auth.uid();
    INSERT INTO public.feed_reactions (post_id, user_id, emoji)
    VALUES (p_post_id, auth.uid(), cleaned);
  END IF;

  RETURN jsonb_build_object(
    'reaction_up', (SELECT COUNT(*) FROM public.feed_reactions WHERE post_id = p_post_id AND emoji = 'up'),
    'reaction_down', (SELECT COUNT(*) FROM public.feed_reactions WHERE post_id = p_post_id AND emoji = 'down'),
    'reaction_heart', (SELECT COUNT(*) FROM public.feed_reactions WHERE post_id = p_post_id AND emoji = 'heart'),
    'my_reaction_up', EXISTS (SELECT 1 FROM public.feed_reactions WHERE post_id = p_post_id AND user_id = auth.uid() AND emoji = 'up'),
    'my_reaction_down', EXISTS (SELECT 1 FROM public.feed_reactions WHERE post_id = p_post_id AND user_id = auth.uid() AND emoji = 'down'),
    'my_reaction_heart', EXISTS (SELECT 1 FROM public.feed_reactions WHERE post_id = p_post_id AND user_id = auth.uid() AND emoji = 'heart')
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_feed_reply(reply public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  root public.feed_posts%ROWTYPE;
  team_name TEXT;
  tournament_name TEXT;
BEGIN
  SELECT * INTO root FROM public.feed_posts WHERE id = reply.parent_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  WHILE root.parent_id IS NOT NULL LOOP
    SELECT * INTO root FROM public.feed_posts WHERE id = root.parent_id;
    IF NOT FOUND THEN
      RETURN;
    END IF;
  END LOOP;

  IF root.post_kind = 'inquiry' THEN
    IF root.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(team_name, 'your team'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(tournament_name, 'your tournament'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;

    IF root.from_kind = 'team' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSIF root.from_kind = 'tournament' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;
    RETURN;
  END IF;

  IF root.owner_kind = 'tournament' THEN
    IF NOT root.is_public THEN
      PERFORM public.notify_tournament_private_post(root, reply);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id, 'feed',
           COALESCE(tournament_name, 'A tournament') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'tournament', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id;
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id, 'feed',
         COALESCE(team_name, 'A team') || ' reply',
         left(reply.body, 140), root.owner_id,
         jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', root.is_public)
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = root.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = root.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = root.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM reply.author_id
    AND (
      public.team_feed_role(root.owner_id, members.user_id) = 'staff'
      OR root.is_public
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'guardian' AND root.audience_guardians)
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'player' AND root.audience_players)
    );

  IF root.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id, 'feed',
           COALESCE(team_name, 'A team') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, root.owner_id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_for_you_feed()
RETURNS TABLE (
  item_kind TEXT,
  item_id UUID,
  owner_kind TEXT,
  owner_id UUID,
  owner_name TEXT,
  author_name TEXT,
  body TEXT,
  created_at TIMESTAMPTZ,
  payload JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to open Feed.';
  END IF;

  RETURN QUERY
  SELECT *
  FROM (
    SELECT
      'post'::TEXT AS item_kind,
      post.id AS item_id,
      post.owner_kind::TEXT,
      post.owner_id,
      CASE
        WHEN post.owner_kind = 'team' THEN teams.name
        ELSE tournaments.name
      END::TEXT AS owner_name,
      CASE
        WHEN post.team_game_id IS NOT NULL THEN COALESCE(teams.name, 'TeamTango user')
        ELSE COALESCE(public.user_display_name(post.author_id), 'TeamTango user')
      END::TEXT AS author_name,
      post.body::TEXT,
      post.created_at,
      jsonb_build_object(
        'author_role', post.author_role,
        'is_public', post.is_public,
        'team_game_id', post.team_game_id,
        'audience_players', post.audience_players,
        'audience_guardians', post.audience_guardians,
        'audience_staff', post.audience_staff,
        'reaction_up', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'up'),
        'reaction_down', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'down'),
        'reaction_heart', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'heart'),
        'my_reaction_up', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'up'),
        'my_reaction_down', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'down'),
        'my_reaction_heart', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'heart'),
        'reply_count', (SELECT COUNT(*) FROM public.feed_posts reply WHERE reply.parent_id = post.id),
        'author_id', post.author_id,
        'author_avatar_url', public.user_avatar_url(post.author_id),
        'owner_avatar_url', CASE WHEN post.owner_kind = 'team' THEN teams.logo_url ELSE NULL END
      ) AS payload
    FROM public.feed_posts post
    LEFT JOIN public.teams ON post.owner_kind = 'team' AND teams.id = post.owner_id
    LEFT JOIN public.tournaments ON post.owner_kind = 'tournament' AND tournaments.id = post.owner_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = post.owner_kind
     AND follows.target_id = post.owner_id
    WHERE post.post_kind = 'feed'
      AND post.parent_id IS NULL
      AND post.is_public = TRUE
      AND (
        post.owner_kind = 'tournament'
        OR public.team_is_publicly_listed(post.owner_id)
      )

    UNION ALL

    SELECT
      'score'::TEXT,
      games.id,
      'team'::TEXT,
      games.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (COALESCE(games.opponent_name, 'Opponent') || ': ' ||
        COALESCE(games.team_score::TEXT, '-') || '-' || COALESCE(games.opponent_score::TEXT, '-') ||
        COALESCE(' · ' || games.outcome, ''))::TEXT,
      COALESCE(games.updated_at, games.created_at),
      jsonb_build_object(
        'opponent_name', games.opponent_name,
        'team_score', games.team_score,
        'opponent_score', games.opponent_score,
        'outcome', games.outcome,
        'date', games.date,
        'location', games.location
      )
    FROM public.team_games games
    JOIN public.teams ON teams.id = games.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = games.team_id
    WHERE games.event_type = 'game'
      AND (games.outcome IS NOT NULL OR games.team_score IS NOT NULL OR games.opponent_score IS NOT NULL)
      AND public.team_is_publicly_listed(games.team_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.feed_posts outcome_post
        WHERE outcome_post.team_game_id = games.id
          AND outcome_post.parent_id IS NULL
          AND outcome_post.is_public = TRUE
      )

    UNION ALL

    SELECT
      'availability'::TEXT,
      slots.id,
      'team'::TEXT,
      slots.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (slots.date::TEXT || ' · ' || CASE WHEN slots.type = 'travel' THEN 'Available to Travel' ELSE 'Available to Host' END)::TEXT,
      slots.created_at,
      jsonb_build_object(
        'date', slots.date,
        'type', slots.type,
        'time', slots.time,
        'all_day', slots.all_day,
        'notes', slots.notes
      )
    FROM public.team_availability slots
    JOIN public.teams ON teams.id = slots.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = slots.team_id
    WHERE slots.type IN ('available', 'travel')
      AND slots.date >= CURRENT_DATE
      AND public.team_is_publicly_listed(slots.team_id)
  ) items
  ORDER BY items.created_at DESC
  LIMIT 200;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_feed_items_read(p_item_kind TEXT, p_item_ids UUID[])
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to mark feed items read.';
  END IF;
  IF p_item_kind NOT IN ('post', 'inquiry', 'score', 'availability') THEN
    RAISE EXCEPTION 'Unknown feed item.';
  END IF;

  INSERT INTO public.feed_reads (user_id, item_kind, item_id, read_at)
  SELECT auth.uid(), p_item_kind, ids.id, NOW()
  FROM unnest(COALESCE(p_item_ids, ARRAY[]::UUID[])) AS ids(id)
  ON CONFLICT (user_id, item_kind, item_id)
  DO UPDATE SET read_at = NOW();
END;
$$;

-- Tournament Home shows an inquiry on Feed after the team has registration
-- history, except an empty staff-thread placeholder. Staff also see inquiries
-- from teams with no registration on the Inquiries tab. Training Home still
-- lists every inquiry the viewer can open.
CREATE OR REPLACE FUNCTION public.tournament_home_shows_inquiry(p_tournament_id UUID, p_post_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  root public.feed_posts%ROWTYPE;
  team_uuid UUID;
  event_kind TEXT;
  registration_status TEXT;
  has_registration BOOLEAN := FALSE;
BEGIN
  IF p_tournament_id IS NULL OR p_post_id IS NULL OR auth.uid() IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT * INTO root
  FROM public.feed_posts
  WHERE id = p_post_id;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  WHILE root.parent_id IS NOT NULL LOOP
    SELECT * INTO root
    FROM public.feed_posts
    WHERE id = root.parent_id;
    IF NOT FOUND THEN
      RETURN FALSE;
    END IF;
  END LOOP;

  IF root.post_kind <> 'inquiry' THEN
    RETURN FALSE;
  END IF;
  IF NOT (
    (root.owner_kind = 'tournament' AND root.owner_id = p_tournament_id)
    OR (root.from_kind = 'tournament' AND root.from_id = p_tournament_id)
  ) THEN
    RETURN FALSE;
  END IF;

  SELECT COALESCE(tournament.event_kind, 'tournament') INTO event_kind
  FROM public.tournaments tournament
  WHERE tournament.id = p_tournament_id;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;
  IF event_kind = 'training' THEN
    RETURN TRUE;
  END IF;

  team_uuid := CASE
    WHEN root.from_kind = 'team' THEN root.from_id
    WHEN root.owner_kind = 'team' THEN root.owner_id
    ELSE NULL
  END;
  IF team_uuid IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT registration.status INTO registration_status
  FROM public.tournament_registrations registration
  WHERE registration.tournament_id = p_tournament_id
    AND registration.team_id = team_uuid;
  has_registration := FOUND;

  IF public.is_tournament_staff(p_tournament_id) THEN
    IF NOT has_registration THEN
      RETURN TRUE;
    END IF;
    RETURN NOT (
      root.body = 'Staff thread for this registered team.'
      AND NOT EXISTS (SELECT 1 FROM public.feed_posts child WHERE child.parent_id = root.id)
    );
  END IF;

  RETURN has_registration
    AND registration_status = 'registered'
    AND public.is_team_staff(team_uuid)
    AND NOT (
      root.body = 'Staff thread for this registered team.'
      AND NOT EXISTS (SELECT 1 FROM public.feed_posts child WHERE child.parent_id = root.id)
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_feed_unread_counts()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  for_you INTEGER := 0;
  assignments JSONB := '[]'::jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN jsonb_build_object('for_you', 0, 'assignments', '[]'::jsonb);
  END IF;

  SELECT COUNT(*)::INTEGER INTO for_you
  FROM public.get_for_you_feed() items
  WHERE NOT EXISTS (
    SELECT 1 FROM public.feed_reads reads
    WHERE reads.user_id = auth.uid()
      AND reads.item_kind = CASE WHEN items.item_kind = 'post' THEN 'post' ELSE items.item_kind END
      AND reads.item_id = items.item_id
  )
  AND NOT (
    items.item_kind = 'post'
    AND EXISTS (
      SELECT 1 FROM public.feed_posts post
      WHERE post.id = items.item_id AND post.author_id = auth.uid()
    )
  );

  SELECT COALESCE(jsonb_agg(row_to_json(counts)), '[]'::jsonb) INTO assignments
  FROM (
    SELECT
      roles.assignment_kind,
      roles.assignment_id,
      (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE post.post_kind = 'feed'
          AND post.owner_kind = roles.assignment_kind
          AND post.owner_id = roles.assignment_id
          AND public.can_select_feed_post(post.id)
          AND post.author_id IS DISTINCT FROM auth.uid()
          AND NOT EXISTS (
            SELECT 1 FROM public.feed_reads reads
            WHERE reads.user_id = auth.uid()
              AND reads.item_kind = 'post'
              AND reads.item_id = post.id
          )
      ) + (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE post.post_kind = 'inquiry'
          AND public.can_select_feed_post(post.id)
          AND (
            (post.owner_kind = roles.assignment_kind AND post.owner_id = roles.assignment_id)
            OR (post.from_kind = roles.assignment_kind AND post.from_id = roles.assignment_id)
          )
          AND post.author_id IS DISTINCT FROM auth.uid()
          AND NOT EXISTS (
            SELECT 1 FROM public.feed_reads reads
            WHERE reads.user_id = auth.uid()
              AND reads.item_kind = 'inquiry'
              AND reads.item_id = post.id
          )
          AND (
            roles.assignment_kind <> 'tournament'
            OR public.tournament_home_shows_inquiry(roles.assignment_id, post.id)
          )
      ) + (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE roles.assignment_kind = 'team'
          AND public.team_feed_role(roles.assignment_id, auth.uid()) = 'staff'
          AND post.owner_kind = 'team'
          AND post.owner_id = roles.assignment_id
          AND post.promotion_status = 'pending'
      ) AS unread_count
    FROM public.get_my_assignment_roles() roles
  ) counts;

  RETURN jsonb_build_object('for_you', for_you, 'assignments', assignments);
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_assignment_follow(user_uuid UUID, kind TEXT, target_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF user_uuid IS NULL OR target_uuid IS NULL THEN
    RETURN;
  END IF;
  INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
  VALUES (user_uuid, kind, target_uuid, TRUE)
  ON CONFLICT (user_id, target_kind, target_id)
  DO UPDATE SET is_assignment = TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.drop_assignment_follow_if_unassigned(user_uuid UUID, kind TEXT, target_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF user_uuid IS NULL OR target_uuid IS NULL THEN
    RETURN;
  END IF;
  IF kind = 'team' AND public.user_belongs_to_team(user_uuid, target_uuid) THEN
    RETURN;
  END IF;
  IF kind = 'tournament' AND public.user_belongs_to_tournament(user_uuid, target_uuid) THEN
    RETURN;
  END IF;
  DELETE FROM public.follows
  WHERE user_id = user_uuid
    AND target_kind = kind
    AND target_id = target_uuid
    AND is_assignment = TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_staff_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ensure_assignment_follow(NEW.user_id, 'team', NEW.team_id);
    RETURN NEW;
  END IF;
  PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'team', OLD.team_id);
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_tournament_staff_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ensure_assignment_follow(NEW.user_id, 'tournament', NEW.tournament_id);
    RETURN NEW;
  END IF;
  PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'tournament', OLD.tournament_id);
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_player_link_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
BEGIN
  IF TG_OP = 'INSERT' THEN
    FOR team_row IN
      SELECT team_id FROM public.team_roster WHERE player_id = NEW.player_id
    LOOP
      PERFORM public.ensure_assignment_follow(NEW.user_id, 'team', team_row.team_id);
    END LOOP;
    RETURN NEW;
  END IF;

  FOR team_row IN
    SELECT team_id FROM public.team_roster WHERE player_id = OLD.player_id
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'team', team_row.team_id);
  END LOOP;
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_roster_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  link_row RECORD;
BEGIN
  IF TG_OP = 'INSERT' THEN
    FOR link_row IN
      SELECT user_id FROM public.player_users WHERE player_id = NEW.player_id
    LOOP
      PERFORM public.ensure_assignment_follow(link_row.user_id, 'team', NEW.team_id);
    END LOOP;
    RETURN NEW;
  END IF;

  FOR link_row IN
    SELECT user_id FROM public.player_users WHERE player_id = OLD.player_id
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(link_row.user_id, 'team', OLD.team_id);
  END LOOP;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS team_staff_assignment_follow ON public.team_staff;
CREATE TRIGGER team_staff_assignment_follow
AFTER INSERT OR DELETE ON public.team_staff
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_staff_assignment_follow();

DROP TRIGGER IF EXISTS tournament_staff_assignment_follow ON public.tournament_staff;
CREATE TRIGGER tournament_staff_assignment_follow
AFTER INSERT OR DELETE ON public.tournament_staff
FOR EACH ROW
EXECUTE FUNCTION public.sync_tournament_staff_assignment_follow();

DROP TRIGGER IF EXISTS player_users_assignment_follow ON public.player_users;
CREATE TRIGGER player_users_assignment_follow
AFTER INSERT OR DELETE ON public.player_users
FOR EACH ROW
EXECUTE FUNCTION public.sync_player_link_assignment_follow();

DROP TRIGGER IF EXISTS team_roster_assignment_follow ON public.team_roster;
CREATE TRIGGER team_roster_assignment_follow
AFTER INSERT OR DELETE ON public.team_roster
FOR EACH ROW
EXECUTE FUNCTION public.sync_roster_assignment_follow();

CREATE OR REPLACE FUNCTION public.backfill_assignment_follows()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  inserted INTEGER := 0;
BEGIN
  INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
  SELECT DISTINCT staff.user_id, 'team', staff.team_id, TRUE
  FROM public.team_staff staff
  ON CONFLICT (user_id, target_kind, target_id)
  DO UPDATE SET is_assignment = TRUE;

  INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
  SELECT DISTINCT staff.user_id, 'tournament', staff.tournament_id, TRUE
  FROM public.tournament_staff staff
  ON CONFLICT (user_id, target_kind, target_id)
  DO UPDATE SET is_assignment = TRUE;

  INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
  SELECT DISTINCT pu.user_id, 'team', tr.team_id, TRUE
  FROM public.player_users pu
  JOIN public.team_roster tr ON tr.player_id = pu.player_id
  ON CONFLICT (user_id, target_kind, target_id)
  DO UPDATE SET is_assignment = TRUE;

  GET DIAGNOSTICS inserted = ROW_COUNT;
  RETURN inserted;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_follow_of_own_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;
  IF NEW.target_kind = 'team' AND public.user_belongs_to_team(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this team';
  END IF;
  IF NEW.target_kind = 'tournament' AND public.user_belongs_to_tournament(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this tournament';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_follow_created()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  follower_name TEXT;
  target_name TEXT;
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;

  follower_name := COALESCE(public.user_display_name(NEW.user_id), 'TeamTango user');

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'team', 'target_id', NEW.target_id)
    FROM public.team_staff staff
    WHERE staff.team_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSE
    SELECT name INTO target_name FROM public.tournaments WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your tournament'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'tournament', 'target_id', NEW.target_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.target_kind = 'team' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = OLD.target_id
        AND is_assignment = FALSE
    )
    WHERE id = OLD.target_id;

    SELECT sport_id, age_group INTO team_row
    FROM public.teams
    WHERE id = OLD.target_id;

    IF FOUND THEN
      PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.target_kind = 'team' THEN
    IF TG_OP = 'INSERT'
       OR OLD.target_kind IS DISTINCT FROM NEW.target_kind
       OR OLD.target_id IS DISTINCT FROM NEW.target_id
       OR OLD.is_assignment IS DISTINCT FROM NEW.is_assignment THEN
      UPDATE public.teams
      SET follower_count = (
        SELECT COUNT(*)::INTEGER
        FROM public.follows
        WHERE target_kind = 'team'
          AND target_id = NEW.target_id
          AND is_assignment = FALSE
      )
      WHERE id = NEW.target_id;

      SELECT sport_id, age_group INTO team_row
      FROM public.teams
      WHERE id = NEW.target_id;

      IF FOUND THEN
        PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group);
      END IF;
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id,
         CASE
           WHEN p_kind = 'team' THEN COALESCE(teams.follower_count, 0)::BIGINT
           ELSE COUNT(follows.id)
         END AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.teams
    ON p_kind = 'team'
   AND teams.id = ids.id
  LEFT JOIN public.follows
    ON p_kind = 'tournament'
   AND follows.target_kind = 'tournament'
   AND follows.target_id = ids.id
   AND follows.is_assignment = FALSE
  WHERE p_kind IN ('team', 'tournament')
  GROUP BY ids.id, teams.follower_count;
$$;

DROP POLICY IF EXISTS "Users manage own follows" ON public.follows;
DROP POLICY IF EXISTS "Users read own follows" ON public.follows;
DROP POLICY IF EXISTS "Users insert own outside follows" ON public.follows;
DROP POLICY IF EXISTS "Users delete own outside follows" ON public.follows;

CREATE POLICY "Users read own follows" ON public.follows
  FOR SELECT USING (user_id = auth.uid());

CREATE POLICY "Users insert own outside follows" ON public.follows
  FOR INSERT WITH CHECK (
    user_id = auth.uid()
    AND is_assignment = FALSE
    AND (
      target_kind <> 'team'
      OR EXISTS (
        SELECT 1 FROM public.teams
        WHERE teams.id = target_id
          AND teams.listing_status = 'official'
          AND teams.active = TRUE
      )
    )
  );

CREATE POLICY "Users delete own outside follows" ON public.follows
  FOR DELETE USING (user_id = auth.uid() AND is_assignment = FALSE);

-- Team staff can list the outside followers of their team by name and picture.
CREATE OR REPLACE FUNCTION public.get_team_followers(p_team_id UUID)
RETURNS TABLE(user_id UUID, display_name TEXT, avatar_url TEXT, followed_at TIMESTAMPTZ)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR p_team_id IS NULL OR NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can view followers.';
  END IF;

  RETURN QUERY
  SELECT f.user_id,
         COALESCE(public.user_display_name(f.user_id), 'TeamTango user'),
         public.user_avatar_url(f.user_id),
         f.created_at
  FROM public.follows f
  WHERE f.target_kind = 'team'
    AND f.target_id = p_team_id
    AND f.is_assignment = FALSE
  ORDER BY f.created_at DESC, f.user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.get_team_followers(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_team_followers(UUID) TO authenticated;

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
    updated_at = NOW()
  WHERE id = team_uuid;
END;
$$;

ALTER TABLE public.feed_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feed_reactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feed_reads ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Readers can view allowed feed posts" ON public.feed_posts;
CREATE POLICY "Readers can view allowed feed posts" ON public.feed_posts
  FOR SELECT USING (public.can_select_feed_post(id));

DROP POLICY IF EXISTS "Users read own feed reads" ON public.feed_reads;
CREATE POLICY "Users read own feed reads" ON public.feed_reads
  FOR SELECT USING (user_id = auth.uid());

GRANT SELECT ON public.feed_posts TO anon, authenticated;
GRANT SELECT ON public.feed_reads TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.feed_posts FROM anon, authenticated;
REVOKE ALL ON public.feed_reactions FROM anon, authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'feed_posts'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.feed_posts;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.team_feed_role(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.tournament_feed_role(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_select_feed_post(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_team_feed_post(UUID, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_feed_post(UUID, TEXT, BOOLEAN, BOOLEAN, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_feed_post(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_feed_promotion(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_feed_promotion(UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unpublish_feed_post(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_tournament_feed_post(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_inquiry_post(TEXT, UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_public_team_posts(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_tournament_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_assignment_inquiries(TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_promotions(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_for_you_feed() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mark_feed_items_read(TEXT, UUID[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.tournament_home_shows_inquiry(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_feed_unread_counts() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.ensure_assignment_follow(UUID, TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.drop_assignment_follow_if_unassigned(UUID, TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.backfill_assignment_follows() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_feed_audience(public.feed_posts) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.normalize_team_feed_audience(TEXT, BOOLEAN, BOOLEAN, BOOLEAN, BOOLEAN, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.feed_post_row(public.feed_posts) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_feed_descendants(UUID[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_feed_reply(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.toggle_feed_reaction(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.notify_feed_reply(public.feed_posts) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.team_feed_role(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.tournament_feed_role(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_select_feed_post(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_team_feed_post(UUID, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_feed_post(UUID, TEXT, BOOLEAN, BOOLEAN, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_feed_post(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_feed_promotion(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_feed_promotion(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unpublish_feed_post(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_tournament_feed_post(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_inquiry_post(TEXT, UUID, TEXT, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_team_posts(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_assignment_inquiries(TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_promotions(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_for_you_feed() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_feed_items_read(TEXT, UUID[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_feed_unread_counts() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_feed_descendants(UUID[]) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_feed_reply(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_feed_reaction(UUID, TEXT) TO authenticated;

SELECT public.backfill_assignment_follows();

UPDATE public.teams AS teams
SET follower_count = counts.follower_count
FROM (
  SELECT teams.id, COUNT(follows.id)::INTEGER AS follower_count
  FROM public.teams
  LEFT JOIN public.follows
    ON follows.target_kind = 'team'
   AND follows.target_id = teams.id
   AND follows.is_assignment = FALSE
  GROUP BY teams.id
) AS counts
WHERE teams.id = counts.id
  AND teams.follower_count IS DISTINCT FROM counts.follower_count;

SELECT public.refresh_all_team_follower_ranks();

-- ---------------------------------------------------------------------------
-- Public outcome posts: one public feed post per public game result.
-- Unofficial when the result is one-sided, unmapped, or against an unofficial team.
-- Disputed shared results stay off these public posts and keep the earlier score card.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.team_game_has_recorded_result(p_game public.team_games)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT p_game.event_type = 'game'
    AND (
      p_game.outcome IS NOT NULL
      OR p_game.team_score IS NOT NULL
      OR p_game.opponent_score IS NOT NULL
    );
$$;

CREATE OR REPLACE FUNCTION public.shared_game_recorded_sides(p_game_id UUID)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COUNT(*)::INTEGER
  FROM public.team_games side
  WHERE side.game_id = p_game_id
    AND public.team_game_has_recorded_result(side);
$$;

CREATE OR REPLACE FUNCTION public.outcome_post_is_disputed(p_team_game_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.team_games cal
    JOIN public.games shared ON shared.id = cal.game_id
    WHERE cal.id = p_team_game_id
      AND shared.result_status = 'disputed'
  );
$$;

CREATE OR REPLACE FUNCTION public.outcome_post_is_public(p_team_game_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal public.team_games%ROWTYPE;
BEGIN
  SELECT * INTO cal FROM public.team_games WHERE id = p_team_game_id;
  IF NOT FOUND OR NOT public.team_game_has_recorded_result(cal) THEN
    RETURN FALSE;
  END IF;
  IF NOT public.team_is_publicly_listed(cal.team_id) THEN
    RETURN FALSE;
  END IF;
  IF public.outcome_post_is_disputed(cal.id) THEN
    RETURN FALSE;
  END IF;
  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.outcome_post_is_unofficial(p_team_game_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal public.team_games%ROWTYPE;
  opponent_status TEXT;
BEGIN
  SELECT * INTO cal FROM public.team_games WHERE id = p_team_game_id;
  IF NOT FOUND THEN
    RETURN TRUE;
  END IF;

  IF cal.opponent_team_id IS NULL THEN
    RETURN TRUE;
  END IF;

  SELECT listing_status INTO opponent_status
  FROM public.teams
  WHERE id = cal.opponent_team_id;

  IF opponent_status IS DISTINCT FROM 'official' THEN
    RETURN TRUE;
  END IF;

  IF cal.game_id IS NULL THEN
    RETURN TRUE;
  END IF;

  IF public.shared_game_recorded_sides(cal.game_id) < 2 THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.feed_team_tag(p_team_id UUID, p_name TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_team_id IS NULL THEN COALESCE(NULLIF(btrim(p_name), ''), 'A team')
    ELSE '{{team:' || p_team_id::TEXT || '|'
      || replace(replace(COALESCE(NULLIF(btrim(p_name), ''), 'A team'), '|', '/'), '}', '')
      || '}}'
  END;
$$;

CREATE OR REPLACE FUNCTION public.feed_body_has_team_tag(p_body TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT COALESCE(p_body, '') ~ '\{\{team:[0-9a-fA-F-]{36}\|';
$$;

CREATE OR REPLACE FUNCTION public.feed_body_plain(p_body TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  next_body TEXT := COALESCE(p_body, '');
  previous TEXT;
BEGIN
  LOOP
    previous := next_body;
    next_body := regexp_replace(
      next_body,
      '\{\{team:[0-9a-fA-F-]{36}\|([^}]*)\}\}',
      '\1',
      'g'
    );
    EXIT WHEN next_body = previous;
  END LOOP;
  RETURN next_body;
END;
$$;

-- Tag a team name only in the plain stretches of a post body, never inside an existing tag.
CREATE OR REPLACE FUNCTION public.feed_body_tag_name(p_body TEXT, p_team_id UUID, p_name TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  source TEXT := COALESCE(p_body, '');
  result TEXT := '';
  tag_match TEXT;
  plain TEXT;
  tag TEXT;
  match_at INTEGER;
BEGIN
  IF p_team_id IS NULL OR COALESCE(btrim(p_name), '') = '' THEN
    RETURN source;
  END IF;
  tag := public.feed_team_tag(p_team_id, p_name);
  LOOP
    tag_match := substring(source FROM '\{\{team:[0-9a-fA-F-]{36}\|[^}]*\}\}');
    IF tag_match IS NULL THEN
      RETURN result || replace(source, p_name, tag);
    END IF;
    match_at := strpos(source, tag_match);
    plain := substr(source, 1, match_at - 1);
    result := result || replace(plain, p_name, tag) || tag_match;
    source := substr(source, match_at + length(tag_match));
  END LOOP;
END;
$$;

REVOKE ALL ON FUNCTION public.feed_team_tag(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.feed_body_has_team_tag(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.feed_body_plain(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.feed_body_tag_name(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.format_outcome_post_body(p_team_game_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal public.team_games%ROWTYPE;
  team_name TEXT;
  result_word TEXT;
  score_text TEXT;
  body TEXT;
BEGIN
  SELECT * INTO cal FROM public.team_games WHERE id = p_team_game_id;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = cal.team_id;
  team_name := COALESCE(team_name, 'A team');

  result_word := CASE cal.outcome
    WHEN 'win' THEN 'win'
    WHEN 'loss' THEN 'lose'
    WHEN 'tie' THEN 'tie'
    ELSE NULL
  END;

  IF result_word IS NULL AND cal.team_score IS NOT NULL AND cal.opponent_score IS NOT NULL THEN
    result_word := CASE
      WHEN cal.team_score > cal.opponent_score THEN 'win'
      WHEN cal.team_score < cal.opponent_score THEN 'lose'
      ELSE 'tie'
    END;
  END IF;

  result_word := COALESCE(result_word, 'played');

  IF cal.team_score IS NOT NULL AND cal.opponent_score IS NOT NULL THEN
    score_text := cal.team_score::TEXT || '-' || cal.opponent_score::TEXT;
  END IF;

  body := public.feed_team_tag(cal.team_id, team_name)
    || ' ' || result_word || ' vs '
    || public.feed_team_tag(cal.opponent_team_id, COALESCE(NULLIF(btrim(cal.opponent_name), ''), 'Opponent'));
  IF score_text IS NOT NULL THEN
    body := body || '. ' || score_text;
  END IF;

  IF public.outcome_post_is_unofficial(cal.id) THEN
    body := 'Unofficial: ' || body;
  ELSE
    body := 'Official: ' || body;
  END IF;

  RETURN body;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_game_outcome_post(p_team_game_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal public.team_games%ROWTYPE;
  existing public.feed_posts%ROWTYPE;
  next_body TEXT;
BEGIN
  SELECT * INTO cal FROM public.team_games WHERE id = p_team_game_id;
  IF NOT FOUND THEN
    DELETE FROM public.feed_posts
    WHERE team_game_id = p_team_game_id
      AND parent_id IS NULL;
    RETURN;
  END IF;

  IF NOT public.outcome_post_is_public(cal.id) THEN
    DELETE FROM public.feed_posts
    WHERE team_game_id = cal.id
      AND parent_id IS NULL;
    RETURN;
  END IF;

  next_body := public.format_outcome_post_body(cal.id);
  IF next_body IS NULL OR btrim(next_body) = '' THEN
    RETURN;
  END IF;

  SELECT * INTO existing
  FROM public.feed_posts
  WHERE team_game_id = cal.id
    AND parent_id IS NULL;

  IF FOUND THEN
    UPDATE public.feed_posts
    SET body = next_body,
        author_id = COALESCE(existing.author_id, auth.uid()),
        is_public = TRUE,
        audience_players = TRUE,
        audience_guardians = TRUE,
        audience_staff = TRUE,
        updated_at = NOW()
    WHERE id = existing.id;
    RETURN;
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status,
    team_game_id, created_at, updated_at
  ) VALUES (
    'team', cal.team_id, auth.uid(), 'staff', 'feed', next_body,
    TRUE, TRUE, TRUE, TRUE, 'none',
    cal.id, COALESCE(cal.updated_at, cal.created_at, NOW()), NOW()
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_outcome_posts_for_shared_game(p_game_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  side RECORD;
BEGIN
  IF p_game_id IS NULL THEN
    RETURN;
  END IF;
  FOR side IN
    SELECT id FROM public.team_games WHERE game_id = p_game_id
  LOOP
    PERFORM public.sync_team_game_outcome_post(side.id);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_outcome_posts_from_team_game()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.sync_outcome_posts_for_shared_game(OLD.game_id);
    RETURN OLD;
  END IF;

  PERFORM public.sync_team_game_outcome_post(NEW.id);
  PERFORM public.sync_outcome_posts_for_shared_game(NEW.game_id);
  IF TG_OP = 'UPDATE' AND OLD.game_id IS DISTINCT FROM NEW.game_id THEN
    PERFORM public.sync_outcome_posts_for_shared_game(OLD.game_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_games_sync_outcome_post ON public.team_games;
CREATE TRIGGER team_games_sync_outcome_post
AFTER INSERT OR UPDATE OR DELETE ON public.team_games
FOR EACH ROW
EXECUTE FUNCTION public.sync_outcome_posts_from_team_game();

CREATE OR REPLACE FUNCTION public.sync_outcome_posts_from_shared_game()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.sync_outcome_posts_for_shared_game(NEW.id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS games_sync_outcome_posts ON public.games;
CREATE TRIGGER games_sync_outcome_posts
AFTER UPDATE OF result_status, team_a_score, team_b_score, result ON public.games
FOR EACH ROW
EXECUTE FUNCTION public.sync_outcome_posts_from_shared_game();

REVOKE ALL ON FUNCTION public.team_game_has_recorded_result(public.team_games) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.shared_game_recorded_sides(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.outcome_post_is_disputed(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.outcome_post_is_public(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.outcome_post_is_unofficial(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.format_outcome_post_body(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_team_game_outcome_post(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_outcome_posts_for_shared_game(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_outcome_posts_from_team_game() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_outcome_posts_from_shared_game() FROM PUBLIC, anon, authenticated;

SELECT public.sync_team_game_outcome_post(games.id)
FROM public.team_games games
WHERE games.event_type = 'game';

-- ---------------------------------------------------------------------------
-- Tournament management: divisions, registration, calendar, standings.
-- Safe to re-run. Training stays on the current tournament shell.
-- ---------------------------------------------------------------------------

ALTER TABLE public.tournaments ADD COLUMN IF NOT EXISTS age_groups TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.tournaments ADD COLUMN IF NOT EXISTS skill_levels TEXT[] NOT NULL DEFAULT '{}';

CREATE TABLE IF NOT EXISTS public.tournament_divisions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  age_group VARCHAR(40) NOT NULL,
  division_name VARCHAR(80) NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT tournament_divisions_unique UNIQUE (tournament_id, age_group, division_name)
);

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'tournament_divisions'
      AND column_name = 'skill_level'
  ) THEN
    UPDATE public.tournament_divisions
    SET division_name = btrim(skill_level)
    WHERE btrim(COALESCE(division_name, '')) = ''
      AND btrim(COALESCE(skill_level, '')) <> '';

    UPDATE public.tournament_divisions
    SET division_name = 'Division'
    WHERE btrim(COALESCE(division_name, '')) = '';

    UPDATE public.tournament_divisions AS division
    SET division_name = left(division.division_name, 60) || ' ' || left(division.id::TEXT, 8)
    WHERE EXISTS (
      SELECT 1
      FROM public.tournament_divisions AS other
      WHERE other.tournament_id = division.tournament_id
        AND other.age_group = division.age_group
        AND other.division_name = division.division_name
        AND other.id <> division.id
        AND other.created_at < division.created_at
    );

    ALTER TABLE public.tournament_divisions DROP CONSTRAINT IF EXISTS tournament_divisions_unique;
    DROP FUNCTION IF EXISTS public.division_label(public.tournament_divisions);
    DROP FUNCTION IF EXISTS public.get_tournament_standings(UUID);
    DROP FUNCTION IF EXISTS public.save_tournament_division(UUID, TEXT, TEXT, TEXT);
    DROP FUNCTION IF EXISTS public.split_tournament_division(UUID, TEXT[]);
    ALTER TABLE public.tournament_divisions DROP COLUMN skill_level;
  END IF;
END $$;

ALTER TABLE public.tournament_divisions ALTER COLUMN division_name TYPE VARCHAR(80);
ALTER TABLE public.tournament_divisions ALTER COLUMN division_name SET NOT NULL;
ALTER TABLE public.tournament_divisions DROP CONSTRAINT IF EXISTS tournament_divisions_unique;
ALTER TABLE public.tournament_divisions
  ADD CONSTRAINT tournament_divisions_unique UNIQUE (tournament_id, age_group, division_name);

CREATE TABLE IF NOT EXISTS public.tournament_registrations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  age_group VARCHAR(40) NOT NULL,
  division_id UUID REFERENCES public.tournament_divisions(id) ON DELETE RESTRICT,
  status VARCHAR(20) NOT NULL DEFAULT 'registered' CHECK (status IN ('registered', 'withdrawn')),
  points INTEGER,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT tournament_registrations_one_team UNIQUE (tournament_id, team_id)
);

ALTER TABLE public.tournament_registrations ADD COLUMN IF NOT EXISTS age_group VARCHAR(40);
ALTER TABLE public.tournament_registrations ALTER COLUMN division_id DROP NOT NULL;

UPDATE public.tournament_registrations r
SET age_group = d.age_group
FROM public.tournament_divisions d
WHERE r.division_id = d.id
  AND (r.age_group IS NULL OR btrim(r.age_group) = '');

UPDATE public.tournament_registrations r
SET age_group = t.age_group
FROM public.teams t
WHERE r.team_id = t.id
  AND (r.age_group IS NULL OR btrim(r.age_group) = '');

ALTER TABLE public.tournament_registrations ALTER COLUMN age_group SET NOT NULL;

CREATE TABLE IF NOT EXISTS public.tournament_events (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  division_id UUID REFERENCES public.tournament_divisions(id) ON DELETE RESTRICT,
  event_type VARCHAR(20) NOT NULL CHECK (event_type IN ('game', 'practice', 'other')),
  title VARCHAR(120),
  event_date DATE NOT NULL,
  event_time TIME,
  duration_minutes INTEGER CHECK (duration_minutes IS NULL OR (duration_minutes BETWEEN 1 AND 720)),
  location VARCHAR(200),
  notes TEXT,
  home_team_id UUID REFERENCES public.teams(id) ON DELETE RESTRICT,
  away_team_id UUID REFERENCES public.teams(id) ON DELETE RESTRICT,
  home_score INTEGER CHECK (home_score IS NULL OR home_score >= 0),
  away_score INTEGER CHECK (away_score IS NULL OR away_score >= 0),
  home_points INTEGER CHECK (home_points IS NULL OR home_points >= 0),
  away_points INTEGER CHECK (away_points IS NULL OR away_points >= 0),
  game_type VARCHAR(20),
  outcome_post_id UUID,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT tournament_events_game_teams CHECK (
    (event_type = 'game' AND home_team_id IS NOT NULL AND away_team_id IS NOT NULL AND home_team_id <> away_team_id AND division_id IS NOT NULL)
    OR (event_type <> 'game' AND title IS NOT NULL AND length(btrim(title)) > 0 AND home_score IS NULL AND away_score IS NULL)
  )
);

ALTER TABLE public.tournament_events ADD COLUMN IF NOT EXISTS home_points INTEGER CHECK (home_points IS NULL OR home_points >= 0);
ALTER TABLE public.tournament_events ADD COLUMN IF NOT EXISTS away_points INTEGER CHECK (away_points IS NULL OR away_points >= 0);
ALTER TABLE public.tournament_events ADD COLUMN IF NOT EXISTS game_type VARCHAR(20);

UPDATE public.tournament_events
SET game_type = 'preliminary'
WHERE event_type = 'game' AND (game_type IS NULL OR btrim(game_type) = '');

UPDATE public.tournament_events
SET game_type = NULL
WHERE event_type <> 'game';

ALTER TABLE public.tournament_events DROP CONSTRAINT IF EXISTS tournament_events_game_type;
ALTER TABLE public.tournament_events ADD CONSTRAINT tournament_events_game_type CHECK (
  (event_type = 'game' AND game_type IN ('preliminary', 'quarterfinal', 'semifinal', 'final'))
  OR (event_type <> 'game' AND game_type IS NULL)
);

ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS tournament_id UUID REFERENCES public.tournaments(id) ON DELETE SET NULL;
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS tournament_event_id UUID REFERENCES public.tournament_events(id) ON DELETE SET NULL;
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS director_outcome VARCHAR(10) CHECK (director_outcome IS NULL OR director_outcome IN ('win', 'loss', 'tie'));
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS director_team_score INTEGER CHECK (director_team_score IS NULL OR director_team_score >= 0);
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS director_opponent_score INTEGER CHECK (director_opponent_score IS NULL OR director_opponent_score >= 0);
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS result_disputed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.team_games ADD COLUMN IF NOT EXISTS game_type VARCHAR(20);

ALTER TABLE public.team_games DROP CONSTRAINT IF EXISTS team_games_game_type;
ALTER TABLE public.team_games ADD CONSTRAINT team_games_game_type CHECK (
  game_type IS NULL OR game_type IN ('preliminary', 'quarterfinal', 'semifinal', 'final')
);

UPDATE public.team_games g
SET game_type = e.game_type
FROM public.tournament_events e
WHERE g.tournament_event_id = e.id
  AND g.game_type IS DISTINCT FROM e.game_type;

CREATE INDEX IF NOT EXISTS idx_tournament_divisions_tournament ON public.tournament_divisions(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_registrations_tournament ON public.tournament_registrations(tournament_id);
CREATE INDEX IF NOT EXISTS idx_tournament_registrations_team ON public.tournament_registrations(team_id);
CREATE INDEX IF NOT EXISTS idx_tournament_events_tournament ON public.tournament_events(tournament_id, event_date);
CREATE INDEX IF NOT EXISTS idx_team_games_tournament_event ON public.team_games(tournament_event_id);

ALTER TABLE public.tournament_divisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_registrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_events ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.user_team_ids_for_user(user_uuid UUID DEFAULT auth.uid())
RETURNS TABLE (team_id UUID)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ts.team_id FROM public.team_staff ts WHERE ts.user_id = user_uuid
  UNION
  SELECT tr.team_id
  FROM public.player_users pu
  JOIN public.team_roster tr ON tr.player_id = pu.player_id
  WHERE pu.user_id = user_uuid;
$$;

CREATE OR REPLACE FUNCTION public.is_registered_tournament_member(tournament_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT user_uuid IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.tournament_registrations r
    WHERE r.tournament_id = tournament_uuid
      AND r.status = 'registered'
      AND r.team_id IN (SELECT public.user_team_ids_for_user(user_uuid))
  );
$$;

CREATE OR REPLACE FUNCTION public.registered_tournament_role(tournament_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  staff_role TEXT;
BEGIN
  IF user_uuid IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT ts.role INTO staff_role
  FROM public.tournament_registrations r
  JOIN public.team_staff ts ON ts.team_id = r.team_id
  WHERE r.tournament_id = tournament_uuid
    AND r.status = 'registered'
    AND ts.user_id = user_uuid
  ORDER BY CASE WHEN ts.role IN ('director', 'manager') THEN 0 ELSE 1 END
  LIMIT 1;
  IF staff_role IS NOT NULL THEN
    RETURN staff_role;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.tournament_registrations r
    JOIN public.team_roster tr ON tr.team_id = r.team_id
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE r.tournament_id = tournament_uuid
      AND r.status = 'registered'
      AND pu.user_id = user_uuid
      AND pu.relationship = 'player'
  ) THEN
    RETURN 'player';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.tournament_registrations r
    JOIN public.team_roster tr ON tr.team_id = r.team_id
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE r.tournament_id = tournament_uuid
      AND r.status = 'registered'
      AND pu.user_id = user_uuid
  ) THEN
    RETURN 'guardian';
  END IF;

  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.can_open_tournament(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT auth.uid() IS NOT NULL AND (
    public.is_tournament_staff(tournament_uuid)
    OR public.is_registered_tournament_member(tournament_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.tournaments t
      WHERE t.id = tournament_uuid
        AND t.published = TRUE
    )
  );
$$;

CREATE OR REPLACE FUNCTION public.can_see_tournament_team_thread(tournament_uuid UUID, team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_tournament_staff(tournament_uuid)
    OR public.is_team_staff(team_uuid);
$$;

CREATE OR REPLACE FUNCTION public.division_label(division public.tournament_divisions)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN NULLIF(btrim(division.division_name), '') IS NULL THEN division.age_group
    ELSE division.age_group || ' · ' || division.division_name
  END;
$$;

CREATE OR REPLACE FUNCTION public.tournament_has_divisions(tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_divisions WHERE tournament_id = tournament_uuid
  );
$$;

-- The Team threads tab is gone. Nothing current opens a placeholder inquiry.
DROP FUNCTION IF EXISTS public.ensure_tournament_team_thread(UUID, UUID);

CREATE OR REPLACE FUNCTION public.save_tournament_division(
  p_tournament_id UUID,
  p_age_group TEXT,
  p_division_name TEXT
)
RETURNS public.tournament_divisions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  saved public.tournament_divisions%ROWTYPE;
  age_text TEXT := btrim(COALESCE(p_age_group, ''));
  name_text TEXT := btrim(COALESCE(p_division_name, ''));
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can set divisions.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND OR event_row.event_kind <> 'tournament' THEN
    RAISE EXCEPTION 'Divisions belong to a tournament.';
  END IF;
  IF age_text = '' THEN
    RAISE EXCEPTION 'Choose an age group.';
  END IF;
  IF name_text = '' THEN
    RAISE EXCEPTION 'Enter a division name.';
  END IF;

  INSERT INTO public.tournament_divisions (tournament_id, age_group, division_name)
  VALUES (p_tournament_id, age_text, name_text)
  RETURNING * INTO saved;
  RETURN saved;
EXCEPTION
  WHEN unique_violation THEN
    RAISE EXCEPTION 'That division is already on this tournament.';
END;
$$;

CREATE OR REPLACE FUNCTION public.split_tournament_division(
  p_division_id UUID,
  p_names TEXT[]
)
RETURNS SETOF public.tournament_divisions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  source public.tournament_divisions%ROWTYPE;
  name_text TEXT;
  cleaned TEXT[] := ARRAY[]::TEXT[];
BEGIN
  SELECT * INTO source FROM public.tournament_divisions WHERE id = p_division_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Division not found.';
  END IF;
  IF NOT public.is_tournament_staff(source.tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can split a division.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tournament_events WHERE division_id = source.id) THEN
    RAISE EXCEPTION 'A division with scheduled games cannot be split.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tournament_registrations WHERE division_id = source.id) THEN
    RAISE EXCEPTION 'Move or withdraw registered teams before splitting this division.';
  END IF;

  FOREACH name_text IN ARRAY COALESCE(p_names, ARRAY[]::TEXT[]) LOOP
    name_text := btrim(name_text);
    IF name_text <> '' AND NOT name_text = ANY (cleaned) THEN
      cleaned := cleaned || name_text;
    END IF;
  END LOOP;
  IF COALESCE(array_length(cleaned, 1), 0) < 2 THEN
    RAISE EXCEPTION 'Name at least two divisions, such as Blue and Red.';
  END IF;

  DELETE FROM public.tournament_divisions WHERE id = source.id;
  FOREACH name_text IN ARRAY cleaned LOOP
    RETURN QUERY
    INSERT INTO public.tournament_divisions (tournament_id, age_group, division_name)
    VALUES (source.tournament_id, source.age_group, name_text)
    RETURNING *;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_tournament_division(p_division_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  source public.tournament_divisions%ROWTYPE;
BEGIN
  SELECT * INTO source FROM public.tournament_divisions WHERE id = p_division_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF NOT public.is_tournament_staff(source.tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can remove a division.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tournament_events WHERE division_id = source.id) THEN
    RAISE EXCEPTION 'A division with scheduled games cannot be removed.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tournament_registrations
    WHERE division_id = source.id AND status = 'registered'
  ) THEN
    RAISE EXCEPTION 'Withdraw registered teams before removing this division.';
  END IF;
  DELETE FROM public.tournament_divisions WHERE id = source.id;
END;
$$;

DROP FUNCTION IF EXISTS public.register_tournament_team(UUID, UUID, UUID);
DROP FUNCTION IF EXISTS public.save_tournament_division(UUID, TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.get_tournament_standings(UUID);

CREATE OR REPLACE FUNCTION public.follow_registered_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  member_id UUID;
BEGIN
  FOR member_id IN
    SELECT staff.user_id FROM public.team_staff staff WHERE staff.team_id = p_team_id
    UNION
    SELECT teams.user_id FROM public.teams WHERE teams.id = p_team_id AND teams.user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = p_team_id
  LOOP
    PERFORM public.ensure_assignment_follow(member_id, 'tournament', p_tournament_id);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.unfollow_registered_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  member_id UUID;
BEGIN
  FOR member_id IN
    SELECT staff.user_id FROM public.team_staff staff WHERE staff.team_id = p_team_id
    UNION
    SELECT teams.user_id FROM public.teams WHERE teams.id = p_team_id AND teams.user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = p_team_id
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(member_id, 'tournament', p_tournament_id);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.register_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID,
  p_age_group TEXT
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  team_row public.teams%ROWTYPE;
  saved public.tournament_registrations%ROWTYPE;
  age_text TEXT := btrim(COALESCE(p_age_group, ''));
  was_registered BOOLEAN := FALSE;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can register a team.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND OR event_row.event_kind <> 'tournament' THEN
    RAISE EXCEPTION 'Teams register for a tournament.';
  END IF;
  IF age_text = '' THEN
    RAISE EXCEPTION 'Choose an age group.';
  END IF;
  SELECT * INTO team_row FROM public.teams WHERE id = p_team_id AND active = TRUE AND listing_status = 'official';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Choose an official team.';
  END IF;
  IF event_row.sport_id IS NOT NULL AND team_row.sport_id IS DISTINCT FROM event_row.sport_id THEN
    RAISE EXCEPTION 'That team plays a different sport.';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered'
  ) INTO was_registered;

  INSERT INTO public.tournament_registrations (tournament_id, team_id, age_group, division_id, status, updated_at)
  VALUES (p_tournament_id, p_team_id, age_text, NULL, 'registered', NOW())
  ON CONFLICT (tournament_id, team_id) DO UPDATE
    SET age_group = EXCLUDED.age_group,
        division_id = CASE
          WHEN public.tournament_registrations.status = 'withdrawn' THEN NULL
          ELSE public.tournament_registrations.division_id
        END,
        status = 'registered',
        updated_at = NOW()
  RETURNING * INTO saved;

  PERFORM public.follow_registered_tournament_team(p_tournament_id, p_team_id);

  IF NOT was_registered THEN
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status
    ) VALUES (
      'tournament', p_tournament_id, auth.uid(), 'staff', 'feed',
      public.feed_team_tag(team_row.id, team_row.name) || ' is registered for ' || age_text || '.'
        || E'\n[View tournament](/tournaments/' || p_tournament_id::TEXT || ')',
      FALSE, FALSE, TRUE, TRUE, 'approved'
    );
  END IF;

  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_tournament_registration_age(
  p_tournament_id UUID,
  p_team_id UUID,
  p_age_group TEXT
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournament_registrations%ROWTYPE;
  division_row public.tournament_divisions%ROWTYPE;
  age_text TEXT := btrim(COALESCE(p_age_group, ''));
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can change a registration.';
  END IF;
  IF age_text = '' THEN
    RAISE EXCEPTION 'Choose an age group.';
  END IF;
  SELECT * INTO saved FROM public.tournament_registrations
  WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That team is not registered.';
  END IF;
  IF saved.division_id IS NOT NULL THEN
    SELECT * INTO division_row FROM public.tournament_divisions WHERE id = saved.division_id;
    IF division_row.age_group IS DISTINCT FROM age_text THEN
      IF EXISTS (
        SELECT 1 FROM public.tournament_events
        WHERE tournament_id = p_tournament_id
          AND event_type = 'game'
          AND (home_team_id = p_team_id OR away_team_id = p_team_id)
      ) THEN
        RAISE EXCEPTION 'Move this team after its games are cleared, or keep the current age group.';
      END IF;
      saved.division_id := NULL;
    END IF;
  END IF;

  UPDATE public.tournament_registrations
  SET age_group = age_text,
      division_id = saved.division_id,
      updated_at = NOW()
  WHERE id = saved.id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_tournament_team_division(
  p_tournament_id UUID,
  p_team_id UUID,
  p_division_id UUID
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournament_registrations%ROWTYPE;
  division_row public.tournament_divisions%ROWTYPE;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can assign a division.';
  END IF;
  SELECT * INTO saved FROM public.tournament_registrations
  WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That team is not registered.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tournament_events
    WHERE tournament_id = p_tournament_id
      AND event_type = 'game'
      AND (home_team_id = p_team_id OR away_team_id = p_team_id)
  ) THEN
    RAISE EXCEPTION 'This team already has a tournament game. Clear that game before moving the team.';
  END IF;

  IF p_division_id IS NULL THEN
    UPDATE public.tournament_registrations
    SET division_id = NULL, updated_at = NOW()
    WHERE id = saved.id
    RETURNING * INTO saved;
    RETURN saved;
  END IF;

  SELECT * INTO division_row FROM public.tournament_divisions
  WHERE id = p_division_id AND tournament_id = p_tournament_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Choose a division on this tournament.';
  END IF;
  IF division_row.age_group IS DISTINCT FROM saved.age_group THEN
    RAISE EXCEPTION 'Choose a division in this team''s age group.';
  END IF;

  UPDATE public.tournament_registrations
  SET division_id = p_division_id, updated_at = NOW()
  WHERE id = saved.id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.withdraw_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournament_events%ROWTYPE;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can withdraw a team.';
  END IF;

  UPDATE public.tournament_registrations
  SET status = 'withdrawn', division_id = NULL, updated_at = NOW()
  WHERE tournament_id = p_tournament_id AND team_id = p_team_id;

  PERFORM public.unfollow_registered_tournament_team(p_tournament_id, p_team_id);

  FOR event_row IN
    SELECT * FROM public.tournament_events
    WHERE tournament_id = p_tournament_id
      AND event_type = 'game'
      AND (home_team_id = p_team_id OR away_team_id = p_team_id)
      AND home_score IS NULL
      AND event_date >= CURRENT_DATE
  LOOP
    DELETE FROM public.team_games WHERE tournament_event_id = event_row.id;
    DELETE FROM public.tournament_events WHERE id = event_row.id;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_tournament_points(
  p_registration_id UUID,
  p_points INTEGER
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournament_registrations%ROWTYPE;
BEGIN
  SELECT * INTO saved FROM public.tournament_registrations WHERE id = p_registration_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Registration not found.';
  END IF;
  IF NOT public.is_tournament_staff(saved.tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can edit points.';
  END IF;
  UPDATE public.tournament_registrations
  SET points = p_points, updated_at = NOW()
  WHERE id = p_registration_id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

DROP FUNCTION IF EXISTS public.lookup_tournament_team(UUID, TEXT);
CREATE FUNCTION public.lookup_tournament_team(
  p_tournament_id UUID,
  p_query TEXT
)
RETURNS TABLE (
  team_id UUID,
  team_name TEXT,
  team_join_code TEXT,
  team_age_group TEXT,
  team_skill_level TEXT,
  team_city TEXT,
  team_state TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  query_text TEXT := btrim(COALESCE(p_query, ''));
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can look up a team.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF query_text = '' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT t.id, t.name::TEXT, t.join_code::TEXT, t.age_group::TEXT, t.skill_level::TEXT, t.city::TEXT, t.state::TEXT
  FROM public.teams t
  WHERE t.active = TRUE
    AND t.listing_status = 'official'
    AND (event_row.sport_id IS NULL OR t.sport_id = event_row.sport_id)
    AND (
      t.join_code = upper(query_text)
      OR t.name ILIKE '%' || query_text || '%'
    )
  ORDER BY CASE WHEN t.join_code = upper(query_text) THEN 0 ELSE 1 END, t.name
  LIMIT 20;
END;
$$;

CREATE OR REPLACE FUNCTION public.tournament_game_conflicts(
  p_team_ids UUID[],
  p_date DATE,
  p_time TIME,
  p_ignore_event_id UUID DEFAULT NULL
)
RETURNS TABLE (
  team_id UUID,
  team_name TEXT,
  event_label TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT g.team_id, t.name::TEXT,
    CASE
      WHEN g.event_type = 'game' THEN 'Game vs ' || COALESCE(g.opponent_name, 'opponent')
      ELSE COALESCE(g.title, g.event_type)
    END
  FROM public.team_games g
  JOIN public.teams t ON t.id = g.team_id
  WHERE g.team_id = ANY (p_team_ids)
    AND g.date = p_date
    AND (p_time IS NULL OR g.time IS NULL OR g.time = p_time)
    AND (p_ignore_event_id IS NULL OR g.tournament_event_id IS DISTINCT FROM p_ignore_event_id);
$$;

CREATE OR REPLACE FUNCTION public.sync_tournament_game_calendars(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournament_events%ROWTYPE;
  home_team public.teams%ROWTYPE;
  away_team public.teams%ROWTYPE;
  shared_id UUID;
  home_game_id UUID;
  away_game_id UUID;
  team_a UUID;
  team_b UUID;
  season_text TEXT;
  year_value INTEGER;
BEGIN
  SELECT * INTO event_row FROM public.tournament_events WHERE id = p_event_id;
  IF NOT FOUND OR event_row.event_type <> 'game' THEN
    DELETE FROM public.team_games WHERE tournament_event_id = p_event_id;
    RETURN;
  END IF;

  SELECT * INTO home_team FROM public.teams WHERE id = event_row.home_team_id;
  SELECT * INTO away_team FROM public.teams WHERE id = event_row.away_team_id;

  SELECT id INTO home_game_id FROM public.team_games
  WHERE tournament_event_id = event_row.id AND team_id = home_team.id;
  SELECT id INTO away_game_id FROM public.team_games
  WHERE tournament_event_id = event_row.id AND team_id = away_team.id;

  IF home_game_id IS NULL THEN
    INSERT INTO public.team_games (
      team_id, date, time, event_type, opponent_name, opponent_team_id,
      location, notes, home_or_away, duration_minutes, tournament_id, tournament_event_id, game_type
    ) VALUES (
      home_team.id, event_row.event_date, event_row.event_time, 'game', away_team.name, away_team.id,
      event_row.location, event_row.notes, 'home', COALESCE(event_row.duration_minutes, 60),
      event_row.tournament_id, event_row.id, event_row.game_type
    )
    RETURNING id INTO home_game_id;
  ELSE
    UPDATE public.team_games
    SET date = event_row.event_date,
        time = event_row.event_time,
        opponent_name = away_team.name,
        opponent_team_id = away_team.id,
        location = event_row.location,
        notes = event_row.notes,
        home_or_away = 'home',
        duration_minutes = COALESCE(event_row.duration_minutes, 60),
        tournament_id = event_row.tournament_id,
        game_type = event_row.game_type,
        updated_at = NOW()
    WHERE id = home_game_id;
  END IF;

  IF away_game_id IS NULL THEN
    INSERT INTO public.team_games (
      team_id, date, time, event_type, opponent_name, opponent_team_id,
      location, notes, home_or_away, duration_minutes, tournament_id, tournament_event_id, game_type
    ) VALUES (
      away_team.id, event_row.event_date, event_row.event_time, 'game', home_team.name, home_team.id,
      event_row.location, event_row.notes, 'away', COALESCE(event_row.duration_minutes, 60),
      event_row.tournament_id, event_row.id, event_row.game_type
    )
    RETURNING id INTO away_game_id;
  ELSE
    UPDATE public.team_games
    SET date = event_row.event_date,
        time = event_row.event_time,
        opponent_name = home_team.name,
        opponent_team_id = home_team.id,
        location = event_row.location,
        notes = event_row.notes,
        home_or_away = 'away',
        duration_minutes = COALESCE(event_row.duration_minutes, 60),
        tournament_id = event_row.tournament_id,
        game_type = event_row.game_type,
        updated_at = NOW()
    WHERE id = away_game_id;
  END IF;

  team_a := LEAST(home_team.id, away_team.id);
  team_b := GREATEST(home_team.id, away_team.id);
  season_text := COALESCE(NULLIF(btrim(home_team.season), ''), 'Tournament');
  year_value := COALESCE(home_team.season_year, EXTRACT(YEAR FROM event_row.event_date)::INTEGER);

  SELECT id INTO shared_id FROM public.games
  WHERE team_a_id = team_a AND team_b_id = team_b AND game_date = event_row.event_date
    AND id IN (SELECT game_id FROM public.team_games WHERE id IN (home_game_id, away_game_id) AND game_id IS NOT NULL)
  LIMIT 1;

  IF shared_id IS NULL THEN
    INSERT INTO public.games (
      sport_id, season, season_year, team_a_id, team_b_id, game_date, game_time, home_team_id
    ) VALUES (
      COALESCE(home_team.sport_id, away_team.sport_id),
      season_text, year_value, team_a, team_b, event_row.event_date, event_row.event_time, home_team.id
    )
    RETURNING id INTO shared_id;
  ELSE
    UPDATE public.games
    SET game_date = event_row.event_date,
        game_time = event_row.event_time,
        home_team_id = home_team.id,
        updated_at = NOW()
    WHERE id = shared_id;
  END IF;

  UPDATE public.team_games SET game_id = shared_id WHERE id IN (home_game_id, away_game_id);
  PERFORM public.apply_tournament_official_result(event_row.id);
END;
$$;

CREATE OR REPLACE FUNCTION public.apply_tournament_official_result(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournament_events%ROWTYPE;
  home_outcome TEXT;
  away_outcome TEXT;
BEGIN
  SELECT * INTO event_row FROM public.tournament_events WHERE id = p_event_id;
  IF NOT FOUND OR event_row.event_type <> 'game' THEN
    RETURN;
  END IF;

  IF event_row.home_score IS NULL OR event_row.away_score IS NULL THEN
    UPDATE public.team_games
    SET director_outcome = NULL,
        director_team_score = NULL,
        director_opponent_score = NULL,
        result_disputed = FALSE,
        updated_at = NOW()
    WHERE tournament_event_id = event_row.id;
    RETURN;
  END IF;

  home_outcome := CASE
    WHEN event_row.home_score > event_row.away_score THEN 'win'
    WHEN event_row.home_score < event_row.away_score THEN 'loss'
    ELSE 'tie'
  END;
  away_outcome := CASE
    WHEN event_row.away_score > event_row.home_score THEN 'win'
    WHEN event_row.away_score < event_row.home_score THEN 'loss'
    ELSE 'tie'
  END;

  UPDATE public.team_games
  SET director_outcome = home_outcome,
      director_team_score = event_row.home_score,
      director_opponent_score = event_row.away_score,
      result_disputed = (
        team_score IS NOT NULL AND opponent_score IS NOT NULL
        AND (team_score IS DISTINCT FROM event_row.home_score OR opponent_score IS DISTINCT FROM event_row.away_score)
      ),
      updated_at = NOW()
  WHERE tournament_event_id = event_row.id AND team_id = event_row.home_team_id;

  UPDATE public.team_games
  SET director_outcome = away_outcome,
      director_team_score = event_row.away_score,
      director_opponent_score = event_row.home_score,
      result_disputed = (
        team_score IS NOT NULL AND opponent_score IS NOT NULL
        AND (team_score IS DISTINCT FROM event_row.away_score OR opponent_score IS DISTINCT FROM event_row.home_score)
      ),
      updated_at = NOW()
  WHERE tournament_event_id = event_row.id AND team_id = event_row.away_team_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_tournament_dispute_from_team_game()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.tournament_event_id IS NOT NULL THEN
    PERFORM public.apply_tournament_official_result(NEW.tournament_event_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_games_tournament_dispute ON public.team_games;
CREATE TRIGGER team_games_tournament_dispute
AFTER UPDATE OF team_score, opponent_score, outcome ON public.team_games
FOR EACH ROW
EXECUTE FUNCTION public.refresh_tournament_dispute_from_team_game();

CREATE OR REPLACE FUNCTION public.protect_tournament_team_game()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.tournament_event_id IS NOT NULL AND current_setting('teamtango.tournament_sync', TRUE) IS DISTINCT FROM 'on' THEN
      RAISE EXCEPTION 'A team cannot reschedule a tournament game.';
    END IF;
    RETURN OLD;
  END IF;

  IF OLD.tournament_event_id IS NOT NULL AND current_setting('teamtango.tournament_sync', TRUE) IS DISTINCT FROM 'on' THEN
    IF NEW.date IS DISTINCT FROM OLD.date
       OR NEW.time IS DISTINCT FROM OLD.time
       OR NEW.opponent_team_id IS DISTINCT FROM OLD.opponent_team_id
       OR NEW.event_type IS DISTINCT FROM OLD.event_type
       OR NEW.tournament_event_id IS DISTINCT FROM OLD.tournament_event_id THEN
      RAISE EXCEPTION 'A team cannot reschedule a tournament game.';
    END IF;
    NEW.game_id := OLD.game_id;
    NEW.home_or_away := OLD.home_or_away;
    NEW.duration_minutes := OLD.duration_minutes;
    NEW.location := OLD.location;
    NEW.opponent_name := OLD.opponent_name;
    NEW.game_type := OLD.game_type;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_games_protect_tournament ON public.team_games;
CREATE TRIGGER team_games_protect_tournament
BEFORE UPDATE OR DELETE ON public.team_games
FOR EACH ROW
EXECUTE FUNCTION public.protect_tournament_team_game();

DROP FUNCTION IF EXISTS public.save_tournament_event(UUID, UUID, TEXT, UUID, TEXT, DATE, TIME, INTEGER, TEXT, TEXT, UUID, UUID);

CREATE OR REPLACE FUNCTION public.save_tournament_event(
  p_tournament_id UUID,
  p_event_id UUID DEFAULT NULL,
  p_event_type TEXT DEFAULT 'game',
  p_division_id UUID DEFAULT NULL,
  p_title TEXT DEFAULT NULL,
  p_date DATE DEFAULT NULL,
  p_time TIME DEFAULT NULL,
  p_duration_minutes INTEGER DEFAULT 60,
  p_location TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_home_team_id UUID DEFAULT NULL,
  p_away_team_id UUID DEFAULT NULL,
  p_game_type TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournament_events%ROWTYPE;
  type_text TEXT := COALESCE(NULLIF(btrim(p_event_type), ''), 'game');
  game_type_text TEXT;
  home_reg public.tournament_registrations%ROWTYPE;
  away_reg public.tournament_registrations%ROWTYPE;
  conflicts JSONB;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can schedule the tournament.';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Event date is required.';
  END IF;
  IF type_text NOT IN ('game', 'practice', 'other') THEN
    RAISE EXCEPTION 'Choose Game, Practice, or Other.';
  END IF;

  IF type_text = 'game' THEN
    game_type_text := COALESCE(NULLIF(btrim(COALESCE(p_game_type, '')), ''), 'preliminary');
    IF game_type_text NOT IN ('preliminary', 'quarterfinal', 'semifinal', 'final') THEN
      RAISE EXCEPTION 'Choose Preliminary, Quarterfinal, Semifinal, or Final.';
    END IF;
    SELECT * INTO home_reg FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_home_team_id AND status = 'registered';
    SELECT * INTO away_reg FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_away_team_id AND status = 'registered';
    IF home_reg.id IS NULL OR away_reg.id IS NULL THEN
      RAISE EXCEPTION 'A tournament game needs two registered teams.';
    END IF;
    IF home_reg.division_id IS NULL OR away_reg.division_id IS NULL THEN
      RAISE EXCEPTION 'Assign both teams to a division before scheduling a game.';
    END IF;
    IF home_reg.division_id IS DISTINCT FROM away_reg.division_id THEN
      RAISE EXCEPTION 'Both teams must be in the same division.';
    END IF;
    p_division_id := home_reg.division_id;
  ELSE
    game_type_text := NULL;
    IF NULLIF(btrim(COALESCE(p_title, '')), '') IS NULL THEN
      p_title := CASE WHEN type_text = 'practice' THEN 'Practice' ELSE NULL END;
      IF p_title IS NULL THEN
        RAISE EXCEPTION 'Title is required.';
      END IF;
    END IF;
  END IF;

  PERFORM set_config('teamtango.tournament_sync', 'on', TRUE);

  IF p_event_id IS NULL THEN
    INSERT INTO public.tournament_events (
      tournament_id, division_id, event_type, title, event_date, event_time,
      duration_minutes, location, notes, home_team_id, away_team_id, game_type
    ) VALUES (
      p_tournament_id, p_division_id, type_text, NULLIF(btrim(COALESCE(p_title, '')), ''),
      p_date, p_time, COALESCE(p_duration_minutes, 60),
      NULLIF(btrim(COALESCE(p_location, '')), ''),
      NULLIF(btrim(COALESCE(p_notes, '')), ''),
      CASE WHEN type_text = 'game' THEN p_home_team_id ELSE NULL END,
      CASE WHEN type_text = 'game' THEN p_away_team_id ELSE NULL END,
      game_type_text
    )
    RETURNING * INTO saved;
  ELSE
    UPDATE public.tournament_events
    SET division_id = p_division_id,
        event_type = type_text,
        title = NULLIF(btrim(COALESCE(p_title, '')), ''),
        event_date = p_date,
        event_time = p_time,
        duration_minutes = COALESCE(p_duration_minutes, 60),
        location = NULLIF(btrim(COALESCE(p_location, '')), ''),
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        home_team_id = CASE WHEN type_text = 'game' THEN p_home_team_id ELSE NULL END,
        away_team_id = CASE WHEN type_text = 'game' THEN p_away_team_id ELSE NULL END,
        game_type = game_type_text,
        updated_at = NOW()
    WHERE id = p_event_id AND tournament_id = p_tournament_id
    RETURNING * INTO saved;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Tournament event not found.';
    END IF;
  END IF;

  IF saved.event_type = 'game' THEN
    PERFORM public.sync_tournament_game_calendars(saved.id);
  ELSE
    DELETE FROM public.team_games WHERE tournament_event_id = saved.id;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'team_id', c.team_id,
    'team_name', c.team_name,
    'event_label', c.event_label
  )), '[]'::JSONB)
  INTO conflicts
  FROM public.tournament_game_conflicts(
    ARRAY[saved.home_team_id, saved.away_team_id]::UUID[],
    saved.event_date,
    saved.event_time,
    saved.id
  ) c
  WHERE saved.event_type = 'game';

  RETURN jsonb_build_object('event', to_jsonb(saved), 'conflicts', COALESCE(conflicts, '[]'::JSONB));
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_tournament_event(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournament_events%ROWTYPE;
BEGIN
  SELECT * INTO event_row FROM public.tournament_events WHERE id = p_event_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF NOT public.is_tournament_staff(event_row.tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can change the tournament calendar.';
  END IF;
  PERFORM set_config('teamtango.tournament_sync', 'on', TRUE);
  DELETE FROM public.team_games WHERE tournament_event_id = event_row.id;
  DELETE FROM public.tournament_events WHERE id = event_row.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_tournament(p_tournament_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to manage tournaments.';
  END IF;
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can delete this tournament.';
  END IF;

  PERFORM set_config('teamtango.tournament_sync', 'on', TRUE);
  DELETE FROM public.team_games
  WHERE tournament_id = p_tournament_id
     OR tournament_event_id IN (
       SELECT id FROM public.tournament_events WHERE tournament_id = p_tournament_id
     );
  DELETE FROM public.feed_posts
  WHERE (owner_kind = 'tournament' AND owner_id = p_tournament_id)
     OR (from_kind = 'tournament' AND from_id = p_tournament_id);
  DELETE FROM public.follows
  WHERE target_kind = 'tournament' AND target_id = p_tournament_id;
  DELETE FROM public.assignment_hides
  WHERE assignment_kind = 'tournament' AND assignment_id = p_tournament_id;
  DELETE FROM public.tournaments WHERE id = p_tournament_id;
END;
$$;

DROP FUNCTION IF EXISTS public.record_tournament_outcome(UUID, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public.get_tournament_standings(UUID);

CREATE OR REPLACE FUNCTION public.record_tournament_outcome(
  p_event_id UUID,
  p_home_score INTEGER,
  p_away_score INTEGER,
  p_home_points INTEGER,
  p_away_points INTEGER
)
RETURNS public.tournament_events
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournament_events%ROWTYPE;
  home_name TEXT;
  away_name TEXT;
  result_word TEXT;
  body TEXT;
  post_id UUID;
BEGIN
  SELECT * INTO event_row FROM public.tournament_events WHERE id = p_event_id;
  IF NOT FOUND OR event_row.event_type <> 'game' THEN
    RAISE EXCEPTION 'Choose a tournament game.';
  END IF;
  IF NOT public.is_tournament_staff(event_row.tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can record the official score.';
  END IF;
  IF p_home_score IS NULL OR p_away_score IS NULL OR p_home_score < 0 OR p_away_score < 0 THEN
    RAISE EXCEPTION 'Enter both scores.';
  END IF;
  IF p_home_points IS NULL OR p_away_points IS NULL OR p_home_points < 0 OR p_away_points < 0 THEN
    RAISE EXCEPTION 'Assign points for both teams.';
  END IF;

  UPDATE public.tournament_events
  SET home_score = p_home_score,
      away_score = p_away_score,
      home_points = p_home_points,
      away_points = p_away_points,
      updated_at = NOW()
  WHERE id = event_row.id
  RETURNING * INTO event_row;

  PERFORM set_config('teamtango.tournament_sync', 'on', TRUE);
  PERFORM public.apply_tournament_official_result(event_row.id);

  SELECT name INTO home_name FROM public.teams WHERE id = event_row.home_team_id;
  SELECT name INTO away_name FROM public.teams WHERE id = event_row.away_team_id;
  result_word := CASE
    WHEN p_home_score > p_away_score THEN public.feed_team_tag(event_row.home_team_id, home_name)
      || ' win vs ' || public.feed_team_tag(event_row.away_team_id, away_name)
    WHEN p_home_score < p_away_score THEN public.feed_team_tag(event_row.away_team_id, away_name)
      || ' win vs ' || public.feed_team_tag(event_row.home_team_id, home_name)
    ELSE public.feed_team_tag(event_row.home_team_id, home_name)
      || ' tie vs ' || public.feed_team_tag(event_row.away_team_id, away_name)
  END;
  body := 'Official: ' || result_word || '. ' || p_home_score::TEXT || '-' || p_away_score::TEXT
    || E'\n[View standings](/tournaments/' || event_row.tournament_id::TEXT || '/standings)';

  IF event_row.outcome_post_id IS NULL THEN
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status
    ) VALUES (
      'tournament', event_row.tournament_id, auth.uid(), 'staff', 'feed', body,
      FALSE, FALSE, TRUE, TRUE, 'approved'
    )
    RETURNING id INTO post_id;
    UPDATE public.tournament_events SET outcome_post_id = post_id WHERE id = event_row.id;
  ELSE
    UPDATE public.feed_posts SET body = body, updated_at = NOW() WHERE id = event_row.outcome_post_id;
  END IF;

  RETURN event_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_tournament_standings(p_tournament_id UUID)
RETURNS TABLE (
  registration_id UUID,
  division_id UUID,
  age_group TEXT,
  division_name TEXT,
  team_id UUID,
  team_name TEXT,
  status TEXT,
  wins INTEGER,
  losses INTEGER,
  ties INTEGER,
  points_for INTEGER,
  points_against INTEGER,
  points INTEGER
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    r.id,
    d.id,
    r.age_group::TEXT,
    COALESCE(d.division_name, '')::TEXT,
    t.id,
    t.name::TEXT,
    r.status::TEXT,
    COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id AND e.home_score > e.away_score THEN 1
      WHEN e.away_team_id = t.id AND e.away_score > e.home_score THEN 1
      ELSE 0 END), 0)::INTEGER,
    COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id AND e.home_score < e.away_score THEN 1
      WHEN e.away_team_id = t.id AND e.away_score < e.home_score THEN 1
      ELSE 0 END), 0)::INTEGER,
    COALESCE(SUM(CASE
      WHEN e.id IS NOT NULL AND e.home_score = e.away_score THEN 1
      ELSE 0 END), 0)::INTEGER,
    COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id THEN e.home_score
      WHEN e.away_team_id = t.id THEN e.away_score
      ELSE 0 END), 0)::INTEGER,
    COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id THEN e.away_score
      WHEN e.away_team_id = t.id THEN e.home_score
      ELSE 0 END), 0)::INTEGER,
    COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id THEN COALESCE(e.home_points, 0)
      WHEN e.away_team_id = t.id THEN COALESCE(e.away_points, 0)
      ELSE 0 END), 0)::INTEGER
  FROM public.tournament_registrations r
  LEFT JOIN public.tournament_divisions d ON d.id = r.division_id
  JOIN public.teams t ON t.id = r.team_id
  LEFT JOIN public.tournament_events e
    ON e.tournament_id = r.tournament_id
   AND e.event_type = 'game'
   AND e.home_score IS NOT NULL
   AND e.away_score IS NOT NULL
   AND (e.home_team_id = t.id OR e.away_team_id = t.id)
  WHERE r.tournament_id = p_tournament_id
    AND r.status = 'registered'
    AND public.can_open_tournament(p_tournament_id)
  GROUP BY r.id, d.id, t.id
  ORDER BY r.age_group, COALESCE(d.division_name, ''), COALESCE(SUM(CASE
      WHEN e.home_team_id = t.id AND e.home_score > e.away_score THEN 1
      WHEN e.away_team_id = t.id AND e.away_score > e.home_score THEN 1
      ELSE 0 END), 0) DESC,
    COALESCE(SUM(CASE WHEN e.id IS NOT NULL AND e.home_score = e.away_score THEN 1 ELSE 0 END), 0) DESC,
    t.name;
$$;

CREATE OR REPLACE FUNCTION public.get_my_open_tournaments()
RETURNS SETOF public.tournaments
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.*
  FROM public.tournaments t
  WHERE public.is_tournament_staff(t.id)
     OR public.is_registered_tournament_member(t.id)
  ORDER BY t.start_date, t.name;
$$;

CREATE OR REPLACE FUNCTION public.get_my_assignment_roles()
RETURNS TABLE (
  assignment_kind TEXT,
  assignment_id UUID,
  role TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT 'team'::TEXT, team_id, role FROM public.team_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT 'tournament'::TEXT, tournament_id, role FROM public.tournament_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT DISTINCT 'team'::TEXT, tr.team_id,
    CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END
  FROM public.player_users pu
  JOIN public.team_roster tr ON tr.player_id = pu.player_id
  WHERE pu.user_id = auth.uid()
    AND NOT EXISTS (
      SELECT 1 FROM public.team_staff ts
      WHERE ts.team_id = tr.team_id AND ts.user_id = auth.uid()
    )
  UNION ALL
  SELECT DISTINCT 'tournament'::TEXT, r.tournament_id, public.registered_tournament_role(r.tournament_id, auth.uid())
  FROM public.tournament_registrations r
  WHERE r.status = 'registered'
    AND public.registered_tournament_role(r.tournament_id, auth.uid()) IS NOT NULL
    AND NOT public.is_tournament_staff(r.tournament_id);
$$;

CREATE OR REPLACE FUNCTION public.tournament_feed_role(tournament_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN user_uuid IS NULL THEN NULL
    WHEN public.is_tournament_staff(tournament_uuid) THEN 'staff'
    WHEN public.registered_tournament_role(tournament_uuid, user_uuid) IN ('director', 'manager', 'coach') THEN 'staff'
    ELSE public.registered_tournament_role(tournament_uuid, user_uuid)
  END;
$$;

CREATE OR REPLACE FUNCTION public.can_select_feed_post(post_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  reader UUID := auth.uid();
  role TEXT;
BEGIN
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  WHILE post.parent_id IS NOT NULL LOOP
    SELECT * INTO post FROM public.feed_posts WHERE id = post.parent_id;
    IF NOT FOUND THEN
      RETURN FALSE;
    END IF;
  END LOOP;

  IF post.post_kind = 'inquiry' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.author_id = reader THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'team' AND public.is_team_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'tournament' AND public.is_tournament_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'team' AND public.is_team_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'tournament' AND public.is_tournament_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.is_public THEN
      RETURN TRUE;
    END IF;
    RETURN public.is_tournament_staff(post.owner_id)
      OR public.is_private_post_recipient(post.id, post.owner_id);
  END IF;

  IF post.is_public AND public.team_is_publicly_listed(post.owner_id) THEN
    RETURN TRUE;
  END IF;

  IF reader IS NULL THEN
    RETURN FALSE;
  END IF;

  IF post.author_id = reader THEN
    RETURN TRUE;
  END IF;

  role := public.team_feed_role(post.owner_id, reader);
  IF role = 'staff' THEN
    RETURN TRUE;
  END IF;
  IF role = 'guardian' AND (post.audience_guardians OR post.is_public) THEN
    RETURN TRUE;
  END IF;
  IF role = 'player' AND (post.audience_players OR post.is_public) THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_mapped_game(
  p_team_id UUID,
  p_team_game_id UUID DEFAULT NULL,
  p_date DATE DEFAULT NULL,
  p_time TIME DEFAULT NULL,
  p_opponent_team_id UUID DEFAULT NULL,
  p_create_unofficial BOOLEAN DEFAULT FALSE,
  p_opponent_name TEXT DEFAULT NULL,
  p_contact_email TEXT DEFAULT NULL,
  p_home_or_away TEXT DEFAULT 'home',
  p_duration_minutes INTEGER DEFAULT 60,
  p_location TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_outcome TEXT DEFAULT NULL,
  p_team_score INTEGER DEFAULT NULL,
  p_opponent_score INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  opponent public.teams%ROWTYPE;
  opponent_id UUID := p_opponent_team_id;
  saved public.team_games%ROWTYPE;
  previous_game_id UUID;
  invite_token UUID;
  email_text TEXT := lower(btrim(COALESCE(p_contact_email, '')));
  home_side TEXT := CASE WHEN p_home_or_away = 'away' THEN 'away' ELSE 'home' END;
  outcome_text TEXT := NULLIF(btrim(COALESCE(p_outcome, '')), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to save a game';
  END IF;
  IF NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can save a game';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Event date is required';
  END IF;
  IF p_duration_minutes IS NULL OR p_duration_minutes < 1 OR p_duration_minutes > 720 THEN
    RAISE EXCEPTION 'Duration must be between 1 and 720 minutes';
  END IF;
  IF outcome_text IS NOT NULL AND outcome_text NOT IN ('win', 'loss', 'tie') THEN
    RAISE EXCEPTION 'Outcome must be win, loss, or tie';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  IF p_team_game_id IS NOT NULL THEN
    SELECT * INTO saved FROM public.team_games WHERE id = p_team_game_id AND team_id = p_team_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Scheduled game not found';
    END IF;
    previous_game_id := saved.game_id;
    IF saved.tournament_event_id IS NOT NULL THEN
      IF outcome_text IS NULL AND p_team_score IS NOT NULL AND p_opponent_score IS NOT NULL THEN
        outcome_text := CASE
          WHEN p_team_score > p_opponent_score THEN 'win'
          WHEN p_team_score < p_opponent_score THEN 'loss'
          ELSE 'tie'
        END;
      END IF;
      UPDATE public.team_games
      SET notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
          outcome = outcome_text,
          team_score = p_team_score,
          opponent_score = p_opponent_score,
          updated_at = NOW()
      WHERE id = saved.id
      RETURNING * INTO saved;
      PERFORM public.apply_tournament_official_result(saved.tournament_event_id);
      SELECT * INTO saved FROM public.team_games WHERE id = saved.id;
      RETURN jsonb_build_object(
        'game', to_jsonb(saved),
        'invite_token', NULL,
        'opponent_team_id', saved.opponent_team_id,
        'opponent_listing_status', 'official'
      );
    END IF;
    IF opponent_id IS NULL AND NOT COALESCE(p_create_unofficial, FALSE) THEN
      opponent_id := saved.opponent_team_id;
    END IF;
  END IF;

  IF opponent_id IS NULL AND COALESCE(p_create_unofficial, FALSE) THEN
    opponent_id := public.find_or_create_unofficial_opponent(p_team_id, p_opponent_name);
  END IF;

  IF opponent_id IS NULL AND NULLIF(btrim(COALESCE(p_opponent_name, '')), '') IS NOT NULL THEN
    SELECT t.id INTO opponent_id
    FROM public.teams t
    WHERE t.active = TRUE
      AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND t.season IS NOT DISTINCT FROM viewing.season
      AND t.season_year IS NOT DISTINCT FROM viewing.season_year
      AND t.age_group IS NOT DISTINCT FROM viewing.age_group
      AND public.normalize_team_name(t.name) = public.normalize_team_name(p_opponent_name)
    ORDER BY CASE WHEN t.listing_status = 'official' THEN 0 ELSE 1 END
    LIMIT 1;
  END IF;

  IF opponent_id IS NULL THEN
    RAISE EXCEPTION 'Choose an opponent or create a team';
  END IF;
  IF opponent_id = p_team_id THEN
    RAISE EXCEPTION 'A team cannot play itself';
  END IF;

  SELECT * INTO opponent FROM public.teams WHERE id = opponent_id AND active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Opponent team not found';
  END IF;
  IF opponent.sport_id IS DISTINCT FROM viewing.sport_id
     OR opponent.season IS DISTINCT FROM viewing.season
     OR opponent.season_year IS DISTINCT FROM viewing.season_year THEN
    RAISE EXCEPTION 'Opponent must share this team''s sport and season';
  END IF;

  IF outcome_text IS NULL AND p_team_score IS NOT NULL AND p_opponent_score IS NOT NULL THEN
    outcome_text := CASE
      WHEN p_team_score > p_opponent_score THEN 'win'
      WHEN p_team_score < p_opponent_score THEN 'loss'
      ELSE 'tie'
    END;
  END IF;

  IF p_team_game_id IS NULL THEN
    INSERT INTO public.team_games (
      team_id, date, time, event_type, opponent_name, opponent_team_id,
      location, notes, home_or_away, duration_minutes, outcome, team_score, opponent_score
    ) VALUES (
      p_team_id, p_date, p_time, 'game', opponent.name, opponent.id,
      NULLIF(btrim(COALESCE(p_location, '')), ''),
      NULLIF(btrim(COALESCE(p_notes, '')), ''),
      home_side, p_duration_minutes, outcome_text, p_team_score, p_opponent_score
    )
    RETURNING * INTO saved;
  ELSE
    UPDATE public.team_games
    SET date = p_date,
        time = p_time,
        event_type = 'game',
        opponent_name = opponent.name,
        opponent_team_id = opponent.id,
        location = NULLIF(btrim(COALESCE(p_location, '')), ''),
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        home_or_away = home_side,
        duration_minutes = p_duration_minutes,
        outcome = outcome_text,
        team_score = p_team_score,
        opponent_score = p_opponent_score,
        game_id = NULL,
        updated_at = NOW()
    WHERE id = p_team_game_id
    RETURNING * INTO saved;
  END IF;

  PERFORM public.match_calendar_game(saved.id);
  SELECT * INTO saved FROM public.team_games WHERE id = saved.id;

  IF previous_game_id IS NOT NULL AND previous_game_id IS DISTINCT FROM saved.game_id THEN
    PERFORM public.sync_shared_game_result(previous_game_id);
  END IF;

  IF email_text <> '' AND opponent.listing_status = 'unofficial' THEN
    UPDATE public.opponent_invites
    SET status = 'cancelled'
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) <> email_text;

    SELECT token INTO invite_token
    FROM public.opponent_invites
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) = email_text
    LIMIT 1;

    IF invite_token IS NULL THEN
      INSERT INTO public.opponent_invites (
        team_id, email, invited_by, scheduling_team_id, game_id, status
      ) VALUES (
        opponent.id, email_text, auth.uid(), p_team_id, saved.game_id, 'pending'
      )
      RETURNING token INTO invite_token;
    ELSE
      UPDATE public.opponent_invites
      SET game_id = COALESCE(saved.game_id, game_id),
          scheduling_team_id = COALESCE(scheduling_team_id, p_team_id)
      WHERE token = invite_token;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'game', to_jsonb(saved),
    'invite_token', invite_token,
    'opponent_team_id', opponent.id,
    'opponent_listing_status', opponent.listing_status
  );
END;
$$;

DROP POLICY IF EXISTS "Open tournament members can view divisions" ON public.tournament_divisions;
CREATE POLICY "Open tournament members can view divisions" ON public.tournament_divisions
  FOR SELECT USING (
    public.can_open_tournament(tournament_id)
    OR EXISTS (SELECT 1 FROM public.tournaments t WHERE t.id = tournament_id AND t.published = TRUE)
  );

DROP POLICY IF EXISTS "Tournament staff manage divisions" ON public.tournament_divisions;
CREATE POLICY "Tournament staff manage divisions" ON public.tournament_divisions
  FOR ALL USING (public.is_tournament_staff(tournament_id))
  WITH CHECK (public.is_tournament_staff(tournament_id));

DROP POLICY IF EXISTS "Open tournament members can view registrations" ON public.tournament_registrations;
CREATE POLICY "Open tournament members can view registrations" ON public.tournament_registrations
  FOR SELECT USING (public.can_open_tournament(tournament_id));

DROP POLICY IF EXISTS "Tournament staff manage registrations" ON public.tournament_registrations;
CREATE POLICY "Tournament staff manage registrations" ON public.tournament_registrations
  FOR ALL USING (public.is_tournament_staff(tournament_id))
  WITH CHECK (public.is_tournament_staff(tournament_id));

DROP POLICY IF EXISTS "Open tournament members can view events" ON public.tournament_events;
CREATE POLICY "Open tournament members can view events" ON public.tournament_events
  FOR SELECT USING (public.can_open_tournament(tournament_id));

DROP POLICY IF EXISTS "Tournament staff manage events" ON public.tournament_events;
CREATE POLICY "Tournament staff manage events" ON public.tournament_events
  FOR ALL USING (public.is_tournament_staff(tournament_id))
  WITH CHECK (public.is_tournament_staff(tournament_id));

DROP POLICY IF EXISTS "Registered members can view tournament" ON public.tournaments;
CREATE POLICY "Registered members can view tournament" ON public.tournaments
  FOR SELECT USING (public.can_open_tournament(id));

GRANT SELECT ON public.tournament_divisions TO authenticated, anon;
GRANT SELECT ON public.tournament_registrations TO authenticated;
GRANT SELECT ON public.tournament_events TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tournament_divisions TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tournament_registrations TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tournament_events TO authenticated;

REVOKE ALL ON FUNCTION public.user_team_ids_for_user(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_registered_tournament_member(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.registered_tournament_role(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_open_tournament(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_tournament_division(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.split_tournament_division(UUID, TEXT[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_tournament_division(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.register_tournament_team(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_tournament_registration_age(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.assign_tournament_team_division(UUID, UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.follow_registered_tournament_team(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.unfollow_registered_tournament_team(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.withdraw_tournament_team(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_tournament_points(UUID, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.lookup_tournament_team(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.tournament_game_conflicts(UUID[], DATE, TIME, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_tournament_event(UUID, UUID, TEXT, UUID, TEXT, DATE, TIME, INTEGER, TEXT, TEXT, UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_tournament_event(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_tournament(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_tournament_outcome(UUID, INTEGER, INTEGER, INTEGER, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_tournament_standings(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_open_tournaments() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_tournament_game_calendars(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_tournament_official_result(UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.can_open_tournament(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_tournament_division(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.split_tournament_division(UUID, TEXT[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_tournament_division(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.register_tournament_team(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_tournament_registration_age(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_tournament_team_division(UUID, UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.withdraw_tournament_team(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_tournament_points(UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.lookup_tournament_team(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.tournament_game_conflicts(UUID[], DATE, TIME, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_tournament_event(UUID, UUID, TEXT, UUID, TEXT, DATE, TIME, INTEGER, TEXT, TEXT, UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_tournament_event(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_tournament(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_tournament_outcome(UUID, INTEGER, INTEGER, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_standings(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_open_tournaments() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_assignment_roles() TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_mapped_game(UUID, UUID, DATE, TIME, UUID, BOOLEAN, TEXT, TEXT, TEXT, INTEGER, TEXT, TEXT, TEXT, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.tournament_has_divisions(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tournament_feed(
  tournament_uuid UUID,
  p_limit INTEGER DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_after_created_at TIMESTAMPTZ DEFAULT NULL,
  p_after_id UUID DEFAULT NULL,
  p_post_ids UUID[] DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT row.*
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  WHERE auth.uid() IS NOT NULL
    AND public.can_open_tournament(tournament_uuid)
    AND post.owner_kind = 'tournament'
    AND post.owner_id = tournament_uuid
    AND post.post_kind = 'feed'
    AND post.is_public = TRUE
    AND post.parent_id IS NULL
    AND public.can_select_feed_post(post.id)
    AND (p_post_ids IS NULL OR post.id = ANY (p_post_ids))
    AND (
      p_before_created_at IS NULL
      OR (post.created_at, post.id) < (
        p_before_created_at,
        COALESCE(p_before_id, '00000000-0000-0000-0000-000000000000'::uuid)
      )
    )
    AND (
      p_after_created_at IS NULL
      OR (post.created_at, post.id) > (
        p_after_created_at,
        COALESCE(p_after_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
      )
    )
  ORDER BY
    CASE WHEN p_after_created_at IS NOT NULL THEN post.created_at END ASC,
    CASE WHEN p_after_created_at IS NOT NULL THEN post.id END ASC,
    CASE WHEN p_after_created_at IS NULL THEN post.created_at END DESC,
    CASE WHEN p_after_created_at IS NULL THEN post.id END DESC
  LIMIT CASE
    WHEN p_post_ids IS NOT NULL OR p_limit IS NULL THEN NULL
    ELSE GREATEST(1, LEAST(p_limit, 100))
  END;
$$;

GRANT EXECUTE ON FUNCTION public.get_tournament_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) TO authenticated;

-- Existing tournament outcome posts used unofficial wording. Rewrite them as official
-- results and add the standings link when it is missing.
UPDATE public.feed_posts post
SET body = regexp_replace(post.body, '^Unofficial:', 'Official:')
  || CASE
    WHEN post.body LIKE '%[View standings](/tournaments/%' THEN ''
    ELSE E'\n[View standings](/tournaments/' || event.tournament_id::TEXT || '/standings)'
  END,
    updated_at = NOW()
FROM public.tournament_events event
WHERE event.outcome_post_id = post.id
  AND post.owner_kind = 'tournament'
  AND post.is_public = TRUE;

UPDATE public.feed_posts post
SET body = post.body || E'\n[View tournament](/tournaments/' || post.owner_id::TEXT || ')',
    updated_at = NOW()
WHERE post.owner_kind = 'tournament'
  AND post.is_public = TRUE
  AND post.post_kind = 'feed'
  AND post.parent_id IS NULL
  AND post.body LIKE '% is registered for %.'
  AND post.body NOT LIKE '%[View tournament](/tournaments/%';

UPDATE public.feed_posts post
SET body = regexp_replace(post.body, '^Unofficial:', 'Official:')
  || CASE
    WHEN post.body LIKE '%[View standings](/tournaments/%' THEN ''
    ELSE E'\n[View standings](/tournaments/' || post.owner_id::TEXT || '/standings)'
  END,
    updated_at = NOW()
WHERE post.owner_kind = 'tournament'
  AND post.is_public = TRUE
  AND post.post_kind = 'feed'
  AND post.parent_id IS NULL
  AND post.body LIKE 'Unofficial:%';

-- Store team names in generated posts as tags so the feed can render the shared team link.
UPDATE public.feed_posts post
SET body = 'Official: '
  || CASE
    WHEN event.home_score > event.away_score THEN public.feed_team_tag(event.home_team_id, home_team.name)
      || ' win vs ' || public.feed_team_tag(event.away_team_id, away_team.name)
    WHEN event.home_score < event.away_score THEN public.feed_team_tag(event.away_team_id, away_team.name)
      || ' win vs ' || public.feed_team_tag(event.home_team_id, home_team.name)
    ELSE public.feed_team_tag(event.home_team_id, home_team.name)
      || ' tie vs ' || public.feed_team_tag(event.away_team_id, away_team.name)
  END
  || '. ' || event.home_score::TEXT || '-' || event.away_score::TEXT
  || E'\n[View standings](/tournaments/' || event.tournament_id::TEXT || '/standings)',
    updated_at = NOW()
FROM public.tournament_events event
JOIN public.teams home_team ON home_team.id = event.home_team_id
JOIN public.teams away_team ON away_team.id = event.away_team_id
WHERE event.outcome_post_id = post.id
  AND event.home_score IS NOT NULL
  AND event.away_score IS NOT NULL
  AND post.owner_kind = 'tournament'
  AND post.is_public = TRUE;

UPDATE public.feed_posts post
SET body = public.feed_team_tag(team.id, team.name)
  || ' is registered for '
  || COALESCE(registration.age_group, 'the tournament')
  || '.'
  || E'\n[View tournament](/tournaments/' || post.owner_id::TEXT || ')',
    updated_at = NOW()
FROM public.tournament_registrations registration
JOIN public.teams team ON team.id = registration.team_id
WHERE post.owner_kind = 'tournament'
  AND post.is_public = TRUE
  AND post.owner_id = registration.tournament_id
  AND post.post_kind = 'feed'
  AND post.parent_id IS NULL
  AND post.body LIKE '% is registered for %'
  AND (
    post.body LIKE team.name || ' is registered for %'
    OR post.body LIKE public.feed_team_tag(team.id, team.name) || ' is registered for %'
  );

-- Older tournament result posts can outlive the event row that created them.
-- Unwrap tags, then tag registered team names from longest to shortest so a
-- shorter name is not matched inside a longer one.
DO $$
DECLARE
  post RECORD;
  team RECORD;
  next_body TEXT;
BEGIN
  FOR post IN
    SELECT feed_posts.id, feed_posts.owner_id, feed_posts.body
    FROM public.feed_posts
    WHERE owner_kind = 'tournament'
      AND is_public = TRUE
      AND post_kind = 'feed'
      AND parent_id IS NULL
      AND (
        body LIKE 'Official:%'
        OR body LIKE 'Unofficial:%'
        OR body LIKE '% is registered for %'
        OR body LIKE '%{{team:%'
      )
  LOOP
    next_body := public.feed_body_plain(post.body);
    FOR team IN
      SELECT teams.id, teams.name
      FROM public.tournament_registrations registration
      JOIN public.teams ON teams.id = registration.team_id
      WHERE registration.tournament_id = post.owner_id
      ORDER BY length(teams.name) DESC, teams.name
    LOOP
      next_body := public.feed_body_tag_name(next_body, team.id, team.name);
    END LOOP;
    IF next_body IS DISTINCT FROM post.body THEN
      UPDATE public.feed_posts
      SET body = next_body, updated_at = NOW()
      WHERE id = post.id;
    END IF;
  END LOOP;
END $$;

CREATE OR REPLACE FUNCTION public.user_belongs_to_tournament(user_uuid UUID, tournament_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_staff
    WHERE tournament_id = tournament_uuid AND user_id = user_uuid
  ) OR EXISTS (
    SELECT 1 FROM public.tournaments
    WHERE id = tournament_uuid AND user_id = user_uuid
  ) OR public.is_registered_tournament_member(tournament_uuid, user_uuid);
$$;

CREATE OR REPLACE FUNCTION public.sync_team_staff_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  tournament_row RECORD;
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ensure_assignment_follow(NEW.user_id, 'team', NEW.team_id);
    FOR tournament_row IN
      SELECT tournament_id FROM public.tournament_registrations
      WHERE team_id = NEW.team_id AND status = 'registered'
    LOOP
      PERFORM public.ensure_assignment_follow(NEW.user_id, 'tournament', tournament_row.tournament_id);
    END LOOP;
    RETURN NEW;
  END IF;
  PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'team', OLD.team_id);
  FOR tournament_row IN
    SELECT tournament_id FROM public.tournament_registrations
    WHERE team_id = OLD.team_id AND status = 'registered'
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'tournament', tournament_row.tournament_id);
  END LOOP;
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_player_link_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
  tournament_row RECORD;
BEGIN
  IF TG_OP = 'INSERT' THEN
    FOR team_row IN
      SELECT team_id FROM public.team_roster WHERE player_id = NEW.player_id
    LOOP
      PERFORM public.ensure_assignment_follow(NEW.user_id, 'team', team_row.team_id);
      FOR tournament_row IN
        SELECT tournament_id FROM public.tournament_registrations
        WHERE team_id = team_row.team_id AND status = 'registered'
      LOOP
        PERFORM public.ensure_assignment_follow(NEW.user_id, 'tournament', tournament_row.tournament_id);
      END LOOP;
    END LOOP;
    RETURN NEW;
  END IF;

  FOR team_row IN
    SELECT team_id FROM public.team_roster WHERE player_id = OLD.player_id
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'team', team_row.team_id);
    FOR tournament_row IN
      SELECT tournament_id FROM public.tournament_registrations
      WHERE team_id = team_row.team_id AND status = 'registered'
    LOOP
      PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'tournament', tournament_row.tournament_id);
    END LOOP;
  END LOOP;
  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_roster_assignment_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  link_row RECORD;
  tournament_row RECORD;
BEGIN
  IF TG_OP = 'INSERT' THEN
    FOR link_row IN
      SELECT user_id FROM public.player_users WHERE player_id = NEW.player_id
    LOOP
      PERFORM public.ensure_assignment_follow(link_row.user_id, 'team', NEW.team_id);
      FOR tournament_row IN
        SELECT tournament_id FROM public.tournament_registrations
        WHERE team_id = NEW.team_id AND status = 'registered'
      LOOP
        PERFORM public.ensure_assignment_follow(link_row.user_id, 'tournament', tournament_row.tournament_id);
      END LOOP;
    END LOOP;
    RETURN NEW;
  END IF;

  FOR link_row IN
    SELECT user_id FROM public.player_users WHERE player_id = OLD.player_id
  LOOP
    PERFORM public.drop_assignment_follow_if_unassigned(link_row.user_id, 'team', OLD.team_id);
    FOR tournament_row IN
      SELECT tournament_id FROM public.tournament_registrations
      WHERE team_id = OLD.team_id AND status = 'registered'
    LOOP
      PERFORM public.drop_assignment_follow_if_unassigned(link_row.user_id, 'tournament', tournament_row.tournament_id);
    END LOOP;
  END LOOP;
  RETURN OLD;
END;
$$;

INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
SELECT DISTINCT members.user_id, 'tournament', r.tournament_id, TRUE
FROM public.tournament_registrations r
JOIN (
  SELECT team_id, user_id FROM public.team_staff
  UNION
  SELECT id, user_id FROM public.teams WHERE user_id IS NOT NULL
  UNION
  SELECT tr.team_id, pu.user_id
  FROM public.team_roster tr
  JOIN public.player_users pu ON pu.player_id = tr.player_id
) members ON members.team_id = r.team_id
WHERE r.status = 'registered'
ON CONFLICT (user_id, target_kind, target_id)
DO UPDATE SET is_assignment = TRUE;

-- ---------------------------------------------------------------------------
-- Team and tournament gender.
-- Stored values: boys, girls, coed on teams. Tournaments: girls, boys, mix.
-- Co-ed maps to boys for search, discovery, ranking, lookup, and matching.
-- Safe to re-run. Does not wipe team, tournament, or account data.
-- ---------------------------------------------------------------------------

ALTER TABLE public.teams ADD COLUMN IF NOT EXISTS gender VARCHAR(10);
ALTER TABLE public.tournaments ADD COLUMN IF NOT EXISTS gender VARCHAR(10);
ALTER TABLE public.user_profiles ADD COLUMN IF NOT EXISTS rankings_gender TEXT;

CREATE OR REPLACE FUNCTION public.sport_team_gender(p_sport_name TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_sport_name
    WHEN 'Field Hockey' THEN 'girls'
    WHEN 'Softball' THEN 'girls'
    WHEN 'Football' THEN 'boys'
    WHEN 'Baseball' THEN 'boys'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.mapped_team_gender(p_gender TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_gender = 'girls' THEN 'girls'
    WHEN p_gender IN ('boys', 'coed') THEN 'boys'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.gender_post_label(p_gender TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_gender
    WHEN 'girls' THEN 'girls'
    WHEN 'boys' THEN 'boys'
    WHEN 'coed' THEN 'co-ed'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.assign_team_gender()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  sport_name TEXT;
  fixed TEXT;
BEGIN
  SELECT name INTO sport_name FROM public.sports WHERE id = NEW.sport_id;
  fixed := public.sport_team_gender(sport_name);
  IF fixed IS NOT NULL THEN
    NEW.gender := fixed;
  ELSIF NEW.gender IS NULL OR NEW.gender NOT IN ('boys', 'girls', 'coed') THEN
    NEW.gender := 'coed';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS teams_assign_gender ON public.teams;
CREATE TRIGGER teams_assign_gender
BEFORE INSERT OR UPDATE OF sport_id, gender ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.assign_team_gender();

CREATE OR REPLACE FUNCTION public.assign_tournament_gender()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  sport_name TEXT;
  fixed TEXT;
BEGIN
  IF COALESCE(NEW.event_kind, 'tournament') = 'training' THEN
    NEW.gender := NULL;
    RETURN NEW;
  END IF;
  SELECT name INTO sport_name FROM public.sports WHERE id = NEW.sport_id;
  fixed := public.sport_team_gender(sport_name);
  IF fixed = 'girls' THEN
    NEW.gender := 'girls';
  ELSIF fixed = 'boys' THEN
    IF NEW.gender IS DISTINCT FROM 'mix' THEN
      NEW.gender := 'boys';
    END IF;
  ELSIF NEW.gender IS NOT NULL AND NEW.gender NOT IN ('girls', 'boys', 'mix') THEN
    NEW.gender := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournaments_assign_gender ON public.tournaments;
CREATE TRIGGER tournaments_assign_gender
BEFORE INSERT OR UPDATE OF sport_id, gender, event_kind ON public.tournaments
FOR EACH ROW
EXECUTE FUNCTION public.assign_tournament_gender();

UPDATE public.teams AS t
SET gender = public.sport_team_gender(s.name)
FROM public.sports s
WHERE t.sport_id = s.id
  AND public.sport_team_gender(s.name) IS NOT NULL
  AND t.gender IS DISTINCT FROM public.sport_team_gender(s.name);

UPDATE public.teams
SET gender = 'coed'
WHERE gender IS NULL OR gender NOT IN ('boys', 'girls', 'coed');

UPDATE public.tournaments AS tr
SET gender = public.sport_team_gender(s.name)
FROM public.sports s
WHERE tr.sport_id = s.id
  AND COALESCE(tr.event_kind, 'tournament') = 'tournament'
  AND public.sport_team_gender(s.name) IS NOT NULL
  AND (
    tr.gender IS NULL
    OR (public.sport_team_gender(s.name) = 'girls' AND tr.gender IS DISTINCT FROM 'girls')
    OR (public.sport_team_gender(s.name) = 'boys' AND tr.gender NOT IN ('boys', 'mix'))
  );

ALTER TABLE public.teams DROP CONSTRAINT IF EXISTS teams_gender_check;
ALTER TABLE public.teams
  ADD CONSTRAINT teams_gender_check CHECK (gender IN ('boys', 'girls', 'coed'));

ALTER TABLE public.tournaments DROP CONSTRAINT IF EXISTS tournaments_gender_check;
ALTER TABLE public.tournaments
  ADD CONSTRAINT tournaments_gender_check CHECK (
    gender IS NULL OR gender IN ('girls', 'boys', 'mix')
  );

GRANT SELECT (gender) ON public.teams TO anon, authenticated;

-- Rank pool is sport, age, and mapped gender. Co-ed ranks with boys.
-- follower_rank stores the team's rank: highest rating first, then follower count.
-- Teams without a rating are not ranked.
DROP TRIGGER IF EXISTS teams_sync_follower_rank_pool ON public.teams;

DROP FUNCTION IF EXISTS public.refresh_team_follower_ranks(UUID, TEXT);
DROP FUNCTION IF EXISTS public.refresh_team_follower_ranks(UUID, TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.refresh_team_follower_ranks(p_sport_id UUID, p_age_group TEXT, p_mapped_gender TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_sport_id IS NULL OR p_age_group IS NULL OR p_age_group = '' OR p_mapped_gender IS NULL OR p_mapped_gender = '' THEN
    RETURN;
  END IF;

  UPDATE public.teams
  SET follower_rank = NULL
  WHERE sport_id = p_sport_id
    AND age_group = p_age_group
    AND public.mapped_team_gender(gender) = p_mapped_gender
    AND (
      active IS DISTINCT FROM TRUE
      OR status IS DISTINCT FROM 'Active'
      OR listing_status IS DISTINCT FROM 'official'
      OR rating IS NULL
    )
    AND follower_rank IS NOT NULL;

  WITH ranked AS (
    SELECT
      id,
      ROW_NUMBER() OVER (
        ORDER BY rating DESC, follower_count DESC, name ASC, id ASC
      ) AS next_rank
    FROM public.teams
    WHERE sport_id = p_sport_id
      AND age_group = p_age_group
      AND public.mapped_team_gender(gender) = p_mapped_gender
      AND active = TRUE
      AND status = 'Active'
      AND listing_status = 'official'
      AND rating IS NOT NULL
  )
  UPDATE public.teams AS teams
  SET follower_rank = ranked.next_rank
  FROM ranked
  WHERE teams.id = ranked.id
    AND teams.follower_rank IS DISTINCT FROM ranked.next_rank;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_all_team_follower_ranks()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  pool RECORD;
BEGIN
  UPDATE public.teams
  SET follower_rank = NULL
  WHERE follower_rank IS NOT NULL
    AND (
      active IS DISTINCT FROM TRUE
      OR status IS DISTINCT FROM 'Active'
      OR listing_status IS DISTINCT FROM 'official'
      OR rating IS NULL
      OR sport_id IS NULL
      OR age_group IS NULL
      OR age_group = ''
      OR public.mapped_team_gender(gender) IS NULL
    );

  FOR pool IN
    SELECT DISTINCT sport_id, age_group, public.mapped_team_gender(gender) AS mapped_gender
    FROM public.teams
    WHERE sport_id IS NOT NULL
      AND age_group IS NOT NULL
      AND age_group <> ''
      AND public.mapped_team_gender(gender) IS NOT NULL
  LOOP
    PERFORM public.refresh_team_follower_ranks(pool.sport_id, pool.age_group, pool.mapped_gender);
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_row RECORD;
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.target_kind = 'team' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = OLD.target_id
        AND is_assignment = FALSE
    )
    WHERE id = OLD.target_id;

    SELECT sport_id, age_group, gender INTO team_row
    FROM public.teams
    WHERE id = OLD.target_id;

    IF FOUND THEN
      PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group, public.mapped_team_gender(team_row.gender));
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.target_kind = 'team' THEN
    IF TG_OP = 'INSERT'
       OR OLD.target_kind IS DISTINCT FROM NEW.target_kind
       OR OLD.target_id IS DISTINCT FROM NEW.target_id
       OR OLD.is_assignment IS DISTINCT FROM NEW.is_assignment THEN
      UPDATE public.teams
      SET follower_count = (
        SELECT COUNT(*)::INTEGER
        FROM public.follows
        WHERE target_kind = 'team'
          AND target_id = NEW.target_id
          AND is_assignment = FALSE
      )
      WHERE id = NEW.target_id;

      SELECT sport_id, age_group, gender INTO team_row
      FROM public.teams
      WHERE id = NEW.target_id;

      IF FOUND THEN
        PERFORM public.refresh_team_follower_ranks(team_row.sport_id, team_row.age_group, public.mapped_team_gender(team_row.gender));
      END IF;
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_team_follower_rank_pool()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.teams
    SET follower_count = (
      SELECT COUNT(*)::INTEGER
      FROM public.follows
      WHERE target_kind = 'team'
        AND target_id = NEW.id
    )
    WHERE id = NEW.id;
    PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group, public.mapped_team_gender(NEW.gender));
    RETURN NEW;
  END IF;

  IF OLD.sport_id IS DISTINCT FROM NEW.sport_id
     OR OLD.age_group IS DISTINCT FROM NEW.age_group
     OR public.mapped_team_gender(OLD.gender) IS DISTINCT FROM public.mapped_team_gender(NEW.gender)
     OR OLD.name IS DISTINCT FROM NEW.name
     OR OLD.rating IS DISTINCT FROM NEW.rating
     OR OLD.status IS DISTINCT FROM NEW.status
     OR OLD.active IS DISTINCT FROM NEW.active
     OR OLD.listing_status IS DISTINCT FROM NEW.listing_status THEN
    PERFORM public.refresh_team_follower_ranks(OLD.sport_id, OLD.age_group, public.mapped_team_gender(OLD.gender));
    IF NEW.sport_id IS DISTINCT FROM OLD.sport_id
       OR NEW.age_group IS DISTINCT FROM OLD.age_group
       OR public.mapped_team_gender(NEW.gender) IS DISTINCT FROM public.mapped_team_gender(OLD.gender) THEN
      PERFORM public.refresh_team_follower_ranks(NEW.sport_id, NEW.age_group, public.mapped_team_gender(NEW.gender));
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER teams_sync_follower_rank_pool
AFTER INSERT OR UPDATE OF name, rating, sport_id, age_group, gender, status, active, listing_status ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.sync_team_follower_rank_pool();

DROP INDEX IF EXISTS idx_teams_follower_rank;
CREATE INDEX IF NOT EXISTS idx_teams_follower_rank
  ON public.teams (sport_id, age_group, follower_rank)
  WHERE active = TRUE AND status = 'Active';

REVOKE ALL ON FUNCTION public.refresh_team_follower_ranks(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sport_team_gender(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.mapped_team_gender(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mapped_team_gender(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sport_team_gender(TEXT) TO anon, authenticated;

SELECT public.refresh_all_team_follower_ranks();


DROP FUNCTION IF EXISTS public.teams_within_distance(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, UUID[], UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, UUID[]
);
DROP FUNCTION IF EXISTS public.teams_within_distance(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, UUID[], UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, UUID[], TEXT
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
  availability_filter TEXT DEFAULT NULL,
  team_id_filter UUID[] DEFAULT NULL,
  gender_filter TEXT DEFAULT NULL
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
  distance DOUBLE PRECISION,
  gender VARCHAR
)
LANGUAGE sql
STABLE
AS $$
  SELECT
    t.id, t.user_id, t.name, t.sport_id, t.age_group, t.skill_level, t.city, t.state, t.zip,
    t.home_venue, t.description, t.logo_url, t.status, t.active, t.latitude, t.longitude,
    t.geocoded_at, t.geocoding_failed, t.created_at, t.updated_at, t.season, t.season_year,
    s.name::TEXT AS sport_name,
    (
      3959 * ACOS(
        LEAST(1, GREATEST(-1,
          COS(RADIANS(user_lat)) * COS(RADIANS(t.latitude::DOUBLE PRECISION)) *
          COS(RADIANS(t.longitude::DOUBLE PRECISION) - RADIANS(user_lng)) +
          SIN(RADIANS(user_lat)) * SIN(RADIANS(t.latitude::DOUBLE PRECISION))
        ))
      )
    ) AS distance,
    t.gender
  FROM public.teams t
  LEFT JOIN public.sports s ON s.id = t.sport_id
  WHERE t.active = TRUE
    AND t.status = 'Active'
    AND t.listing_status = 'official'
    AND t.latitude IS NOT NULL
    AND t.longitude IS NOT NULL
    AND (user_id_to_exclude IS NULL OR t.user_id <> user_id_to_exclude)
    AND (sport_ids IS NULL OR t.sport_id = ANY (sport_ids))
    AND (age_group_filter IS NULL OR t.age_group = age_group_filter)
    AND (skill_level_filter IS NULL OR t.skill_level = skill_level_filter)
    AND (city_filter IS NULL OR t.city ILIKE '%' || city_filter || '%')
    AND (state_filter IS NULL OR t.state ILIKE '%' || state_filter || '%')
    AND (sport_name_filter IS NULL OR s.name = sport_name_filter)
    AND (team_id_filter IS NULL OR t.id = ANY (team_id_filter))
    AND (gender_filter IS NULL OR public.mapped_team_gender(t.gender) = gender_filter)
    AND (
      availability_filter IS NULL
      OR (availability_filter = 'host' AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = t.id AND a.type = 'available' AND a.date >= CURRENT_DATE
      ))
      OR (availability_filter = 'travel' AND EXISTS (
        SELECT 1 FROM public.team_availability a
        WHERE a.team_id = t.id AND a.type = 'travel' AND a.date >= CURRENT_DATE
      ))
      OR (availability_filter = 'both'
        AND EXISTS (SELECT 1 FROM public.team_availability a WHERE a.team_id = t.id AND a.type = 'available' AND a.date >= CURRENT_DATE)
        AND EXISTS (SELECT 1 FROM public.team_availability a WHERE a.team_id = t.id AND a.type = 'travel' AND a.date >= CURRENT_DATE)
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

REVOKE ALL ON FUNCTION public.teams_within_distance(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, UUID[], UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, UUID[], TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.teams_within_distance(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, UUID[], UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, UUID[], TEXT
) TO authenticated;


DROP FUNCTION IF EXISTS public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT);
DROP FUNCTION IF EXISTS public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.discover_for_team(
  p_team_id UUID,
  p_age_group TEXT DEFAULT NULL,
  p_skill_level TEXT DEFAULT NULL,
  p_distance_miles DOUBLE PRECISION DEFAULT NULL,
  p_availability TEXT DEFAULT NULL,
  p_gender TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  has_open BOOLEAN := FALSE;
  overlap_ids UUID[];
  team_rows JSONB := '[]'::JSONB;
  tournament_rows JSONB := '[]'::JSONB;
  use_distance BOOLEAN := FALSE;
  gender_filter TEXT := NULLIF(p_gender, '');
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Discover requires a team staff assignment';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;
  IF viewing.listing_status IS DISTINCT FROM 'official' THEN
    RAISE EXCEPTION 'Unofficial teams are not listed in Discover';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.team_availability a
    WHERE a.team_id = p_team_id AND a.date >= CURRENT_DATE AND a.type IN ('available', 'travel')
  ) INTO has_open;

  IF has_open THEN
    SELECT COALESCE(array_agg(DISTINCT other.team_id), ARRAY[]::UUID[])
    INTO overlap_ids
    FROM public.team_availability viewer
    JOIN public.team_availability other
      ON other.date = viewer.date
     AND other.team_id <> p_team_id
     AND other.type IN ('available', 'travel')
    WHERE viewer.team_id = p_team_id
      AND viewer.date >= CURRENT_DATE
      AND viewer.type IN ('available', 'travel')
      AND (
        (viewer.type = 'available' AND other.type = 'travel')
        OR (viewer.type = 'travel' AND other.type = 'available')
      );
  END IF;

  use_distance := p_distance_miles IS NOT NULL
    AND viewing.latitude IS NOT NULL
    AND viewing.longitude IS NOT NULL;

  IF use_distance THEN
    SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
    INTO team_rows
    FROM (
      SELECT jsonb_build_object(
        'id', d.id, 'user_id', d.user_id, 'name', d.name, 'sport_id', d.sport_id,
        'age_group', d.age_group, 'gender', d.gender, 'skill_level', d.skill_level,
        'city', d.city, 'state', d.state, 'zip', d.zip, 'home_venue', d.home_venue,
        'description', d.description, 'logo_url', d.logo_url, 'status', d.status, 'active', d.active,
        'latitude', d.latitude, 'longitude', d.longitude, 'geocoded_at', d.geocoded_at,
        'geocoding_failed', d.geocoding_failed, 'created_at', d.created_at, 'updated_at', d.updated_at,
        'season', d.season, 'season_year', d.season_year,
        'sport', jsonb_build_object('name', COALESCE(d.sport_name, 'Unknown')),
        'distance', d.distance,
        'overlapCount', COALESCE(overlap.overlap_count, 0),
        'sharedDate', COALESCE(overlap.shared_date::TEXT, '')
      ) AS team_json
      FROM public.teams_within_distance(
        viewing.latitude::DOUBLE PRECISION,
        viewing.longitude::DOUBLE PRECISION,
        p_distance_miles,
        CASE WHEN viewing.sport_id IS NULL THEN NULL ELSE ARRAY[viewing.sport_id] END,
        auth.uid(),
        NULLIF(p_age_group, ''),
        NULLIF(p_skill_level, ''),
        NULL, NULL, NULL,
        NULLIF(p_availability, ''),
        CASE WHEN has_open THEN overlap_ids ELSE NULL END,
        gender_filter
      ) d
      LEFT JOIN LATERAL (
        SELECT COUNT(*)::INTEGER AS overlap_count, MIN(other.date) AS shared_date
        FROM public.team_availability viewer
        JOIN public.team_availability other
          ON other.date = viewer.date AND other.team_id = d.id AND other.type IN ('available', 'travel')
        WHERE viewer.team_id = p_team_id
          AND viewer.date >= CURRENT_DATE
          AND viewer.type IN ('available', 'travel')
          AND (
            (viewer.type = 'available' AND other.type = 'travel')
            OR (viewer.type = 'travel' AND other.type = 'available')
          )
      ) overlap ON TRUE
    ) listed;
  ELSE
    SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
    INTO team_rows
    FROM (
      SELECT jsonb_build_object(
        'id', t.id, 'user_id', t.user_id, 'name', t.name, 'sport_id', t.sport_id,
        'age_group', t.age_group, 'gender', t.gender, 'skill_level', t.skill_level,
        'city', t.city, 'state', t.state, 'zip', t.zip, 'home_venue', t.home_venue,
        'description', t.description, 'logo_url', t.logo_url, 'status', t.status, 'active', t.active,
        'latitude', t.latitude, 'longitude', t.longitude, 'geocoded_at', t.geocoded_at,
        'geocoding_failed', t.geocoding_failed, 'created_at', t.created_at, 'updated_at', t.updated_at,
        'season', t.season, 'season_year', t.season_year,
        'sport', jsonb_build_object('name', COALESCE(s.name, 'Sport not set')),
        'sport_details', t.sport_details,
        'rating', t.rating,
        'distance', public.discover_miles(
          viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
          t.latitude::DOUBLE PRECISION, t.longitude::DOUBLE PRECISION
        ),
        'overlapCount', COALESCE(overlap.overlap_count, 0),
        'sharedDate', COALESCE(overlap.shared_date::TEXT, '')
      ) AS team_json
      FROM public.teams t
      LEFT JOIN public.sports s ON s.id = t.sport_id
      LEFT JOIN LATERAL (
        SELECT COUNT(*)::INTEGER AS overlap_count, MIN(other.date) AS shared_date
        FROM public.team_availability viewer
        JOIN public.team_availability other
          ON other.date = viewer.date AND other.team_id = t.id AND other.type IN ('available', 'travel')
        WHERE viewer.team_id = p_team_id
          AND viewer.date >= CURRENT_DATE
          AND viewer.type IN ('available', 'travel')
          AND (
            (viewer.type = 'available' AND other.type = 'travel')
            OR (viewer.type = 'travel' AND other.type = 'available')
          )
      ) overlap ON TRUE
      WHERE t.active = TRUE
        AND t.status = 'Active'
        AND t.listing_status = 'official'
        AND t.user_id <> auth.uid()
        AND (viewing.sport_id IS NULL OR t.sport_id = viewing.sport_id)
        AND (NULLIF(p_age_group, '') IS NULL OR t.age_group = p_age_group)
        AND (NULLIF(p_skill_level, '') IS NULL OR t.skill_level = p_skill_level)
        AND (gender_filter IS NULL OR public.mapped_team_gender(t.gender) = gender_filter)
        AND public.team_matches_availability(t.id, NULLIF(p_availability, ''))
        AND (NOT has_open OR t.id = ANY (overlap_ids))
      LIMIT 50
    ) listed;
  END IF;

  SELECT COALESCE(jsonb_agg(tournament_json), '[]'::JSONB)
  INTO tournament_rows
  FROM (
    SELECT jsonb_build_object(
      'id', tr.id, 'user_id', tr.user_id, 'name', tr.name, 'sport_id', tr.sport_id,
      'start_date', tr.start_date, 'end_date', tr.end_date, 'city', tr.city, 'state', tr.state,
      'venue', tr.venue, 'registration', tr.registration, 'details', tr.details,
      'published', tr.published, 'latitude', tr.latitude, 'longitude', tr.longitude,
      'created_at', tr.created_at, 'updated_at', tr.updated_at,
      'gender', tr.gender,
      'age_groups', tr.age_groups,
      'sports', jsonb_build_object('name', s.name),
      'distance', public.discover_miles(
        viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
        tr.latitude::DOUBLE PRECISION, tr.longitude::DOUBLE PRECISION
      ),
      'overlappingDates', CASE WHEN has_open THEN COALESCE(overlap_dates.dates, '[]'::JSONB) ELSE NULL END
    ) AS tournament_json
    FROM public.tournaments tr
    LEFT JOIN public.sports s ON s.id = tr.sport_id
    LEFT JOIN LATERAL (
      SELECT jsonb_agg(viewer.date ORDER BY viewer.date) AS dates
      FROM public.team_availability viewer
      WHERE viewer.team_id = p_team_id
        AND viewer.date >= CURRENT_DATE
        AND viewer.type IN ('available', 'travel')
        AND viewer.date BETWEEN tr.start_date AND tr.end_date
    ) overlap_dates ON TRUE
    WHERE tr.published = TRUE
      AND COALESCE(tr.event_kind, 'tournament') = 'tournament'
      AND tr.user_id <> auth.uid()
      AND tr.end_date >= CURRENT_DATE
      AND (viewing.sport_id IS NULL OR tr.sport_id = viewing.sport_id OR tr.sport_id IS NULL)
      AND (
        gender_filter IS NULL
        OR tr.gender IS NULL
        OR tr.gender = 'mix'
        OR tr.gender = gender_filter
      )
      AND (
        NOT has_open
        OR EXISTS (
          SELECT 1 FROM public.team_availability viewer
          WHERE viewer.team_id = p_team_id
            AND viewer.date >= CURRENT_DATE
            AND viewer.type IN ('available', 'travel')
            AND viewer.date BETWEEN tr.start_date AND tr.end_date
        )
      )
      AND (
        p_distance_miles IS NULL
        OR viewing.latitude IS NULL
        OR viewing.longitude IS NULL
        OR (
          public.discover_miles(
            viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
            tr.latitude::DOUBLE PRECISION, tr.longitude::DOUBLE PRECISION
          ) IS NOT NULL
          AND public.discover_miles(
            viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
            tr.latitude::DOUBLE PRECISION, tr.longitude::DOUBLE PRECISION
          ) <= p_distance_miles
        )
      )
    ORDER BY tr.start_date
    LIMIT 50
  ) listed;

  RETURN jsonb_build_object(
    'hasOpenDates', has_open,
    'teams', team_rows,
    'tournaments', tournament_rows
  );
END;
$$;

DROP FUNCTION IF EXISTS public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT);
DROP FUNCTION IF EXISTS public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.discover_for_tournament(
  p_tournament_id UUID,
  p_age_group TEXT DEFAULT NULL,
  p_skill_level TEXT DEFAULT NULL,
  p_distance_miles DOUBLE PRECISION DEFAULT NULL,
  p_availability TEXT DEFAULT NULL,
  p_gender TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.tournaments%ROWTYPE;
  team_rows JSONB := '[]'::JSONB;
  types TEXT[];
  gender_filter TEXT := NULLIF(p_gender, '');
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Discover requires a tournament staff assignment';
  END IF;

  SELECT * INTO viewing FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tournament not found';
  END IF;
  IF viewing.start_date IS NULL OR viewing.end_date IS NULL THEN
    RETURN jsonb_build_object('teams', '[]'::JSONB);
  END IF;

  types := CASE
    WHEN p_availability = 'host' THEN ARRAY['available']
    WHEN p_availability = 'travel' THEN ARRAY['travel']
    ELSE ARRAY['available', 'travel']
  END;

  SELECT COALESCE(jsonb_agg(team_json), '[]'::JSONB)
  INTO team_rows
  FROM (
    SELECT jsonb_build_object(
      'id', t.id, 'user_id', t.user_id, 'name', t.name, 'sport_id', t.sport_id,
      'age_group', t.age_group, 'gender', t.gender, 'skill_level', t.skill_level,
      'city', t.city, 'state', t.state, 'zip', t.zip, 'home_venue', t.home_venue,
      'description', t.description, 'logo_url', t.logo_url, 'status', t.status, 'active', t.active,
      'latitude', t.latitude, 'longitude', t.longitude, 'created_at', t.created_at, 'updated_at', t.updated_at,
      'season', t.season, 'season_year', t.season_year,
      'sport', jsonb_build_object('name', COALESCE(s.name, 'Sport not set')),
      'distance', public.discover_miles(
        viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
        t.latitude::DOUBLE PRECISION, t.longitude::DOUBLE PRECISION
      ),
      'availableDates', dates.available_dates
    ) AS team_json
    FROM public.teams t
    LEFT JOIN public.sports s ON s.id = t.sport_id
    JOIN LATERAL (
      SELECT jsonb_agg(jsonb_build_object('date', a.date, 'type', a.type) ORDER BY a.date) AS available_dates,
             BOOL_OR(a.type = 'available') AS has_host,
             BOOL_OR(a.type = 'travel') AS has_travel
      FROM public.team_availability a
      WHERE a.team_id = t.id
        AND a.date >= viewing.start_date
        AND a.date <= viewing.end_date
        AND a.type = ANY (types)
    ) dates ON dates.available_dates IS NOT NULL
    WHERE t.active = TRUE
      AND t.status = 'Active'
      AND t.listing_status = 'official'
      AND t.user_id <> auth.uid()
      AND (viewing.sport_id IS NULL OR t.sport_id = viewing.sport_id)
      AND (NULLIF(p_age_group, '') IS NULL OR t.age_group = p_age_group)
      AND (NULLIF(p_skill_level, '') IS NULL OR t.skill_level = p_skill_level)
      AND (gender_filter IS NULL OR public.mapped_team_gender(t.gender) = gender_filter)
      AND (p_availability IS DISTINCT FROM 'both' OR (dates.has_host AND dates.has_travel))
      AND (
        p_distance_miles IS NULL
        OR viewing.latitude IS NULL
        OR viewing.longitude IS NULL
        OR (
          public.discover_miles(
            viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
            t.latitude::DOUBLE PRECISION, t.longitude::DOUBLE PRECISION
          ) IS NOT NULL
          AND public.discover_miles(
            viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
            t.latitude::DOUBLE PRECISION, t.longitude::DOUBLE PRECISION
          ) <= p_distance_miles
        )
      )
    LIMIT 50
  ) listed;

  RETURN jsonb_build_object('teams', team_rows);
END;
$$;

REVOKE ALL ON FUNCTION public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discover_for_team(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT) TO authenticated;


DROP FUNCTION IF EXISTS public.lookup_opponents(UUID, TEXT, BOOLEAN);
DROP FUNCTION IF EXISTS public.lookup_opponents(UUID, TEXT, BOOLEAN, BOOLEAN);

CREATE OR REPLACE FUNCTION public.lookup_opponents(
  p_team_id UUID,
  p_query TEXT DEFAULT '',
  p_all_ages BOOLEAN DEFAULT FALSE,
  p_all_genders BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
  id UUID,
  name VARCHAR,
  age_group VARCHAR,
  skill_level VARCHAR,
  season VARCHAR,
  season_year INTEGER,
  sport VARCHAR,
  listing_status VARCHAR,
  gender VARCHAR
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  query_text TEXT := btrim(COALESCE(p_query, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to look up opponents';
  END IF;
  IF NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can look up opponents';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE teams.id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  RETURN QUERY
  SELECT
    t.id, t.name, t.age_group, t.skill_level, t.season, t.season_year, s.name, t.listing_status, t.gender
  FROM public.teams t
  LEFT JOIN public.sports s ON s.id = t.sport_id
  WHERE t.id <> viewing.id
    AND t.active = TRUE
    AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
    AND t.season IS NOT DISTINCT FROM viewing.season
    AND t.season_year IS NOT DISTINCT FROM viewing.season_year
    AND (p_all_ages OR t.age_group IS NOT DISTINCT FROM viewing.age_group)
    AND (
      p_all_genders
      OR public.mapped_team_gender(t.gender) IS NOT DISTINCT FROM public.mapped_team_gender(viewing.gender)
    )
    AND (query_text = '' OR t.name ILIKE '%' || query_text || '%')
  ORDER BY
    CASE WHEN public.normalize_team_name(t.name) = public.normalize_team_name(query_text) THEN 0 ELSE 1 END,
    t.listing_status ASC,
    t.name ASC
  LIMIT 25;
END;
$$;

CREATE OR REPLACE FUNCTION public.find_or_create_unofficial_opponent(
  p_scheduler_id UUID,
  p_name TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  existing_id UUID;
  created_id UUID;
  clean_name TEXT := btrim(COALESCE(p_name, ''));
BEGIN
  IF clean_name = '' THEN
    RAISE EXCEPTION 'Opponent name is required';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_scheduler_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  SELECT t.id INTO existing_id
  FROM public.teams t
  WHERE t.active = TRUE
    AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
    AND t.season IS NOT DISTINCT FROM viewing.season
    AND t.season_year IS NOT DISTINCT FROM viewing.season_year
    AND t.age_group IS NOT DISTINCT FROM viewing.age_group
    AND public.mapped_team_gender(t.gender) IS NOT DISTINCT FROM public.mapped_team_gender(viewing.gender)
    AND public.normalize_team_name(t.name) = public.normalize_team_name(clean_name)
  ORDER BY CASE WHEN t.listing_status = 'official' THEN 0 ELSE 1 END, t.created_at ASC
  LIMIT 1;

  IF existing_id IS NOT NULL THEN
    RETURN existing_id;
  END IF;

  INSERT INTO public.teams (
    user_id, name, sport_id, age_group, gender, skill_level, listing_status, created_by,
    season, season_year, status, active
  ) VALUES (
    NULL, clean_name, viewing.sport_id, viewing.age_group, viewing.gender, NULL, 'unofficial', viewing.user_id,
    viewing.season, viewing.season_year, 'Active', TRUE
  )
  RETURNING id INTO created_id;

  RETURN created_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.backfill_name_only_games()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cal RECORD;
  viewing public.teams%ROWTYPE;
  stub_id UUID;
  filled INTEGER := 0;
BEGIN
  FOR cal IN
    SELECT * FROM public.team_games
    WHERE event_type = 'game'
      AND opponent_team_id IS NULL
      AND opponent_name IS NOT NULL
      AND length(btrim(opponent_name)) > 0
  LOOP
    SELECT * INTO viewing FROM public.teams WHERE id = cal.team_id;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    SELECT t.id INTO stub_id
    FROM public.teams t
    WHERE t.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND t.season IS NOT DISTINCT FROM viewing.season
      AND t.season_year IS NOT DISTINCT FROM viewing.season_year
      AND t.age_group IS NOT DISTINCT FROM viewing.age_group
      AND t.gender IS NOT DISTINCT FROM viewing.gender
      AND public.normalize_team_name(t.name) = public.normalize_team_name(cal.opponent_name)
      AND t.listing_status = 'unofficial'
      AND t.active = TRUE
    ORDER BY t.created_at
    LIMIT 1;

    IF stub_id IS NULL THEN
      INSERT INTO public.teams (
        user_id, name, sport_id, age_group, gender, skill_level, listing_status, created_by,
        season, season_year, status, active
      ) VALUES (
        NULL, btrim(cal.opponent_name), viewing.sport_id, viewing.age_group, viewing.gender, NULL, 'unofficial', viewing.user_id,
        viewing.season, viewing.season_year, 'Active', TRUE
      )
      RETURNING id INTO stub_id;
    END IF;

    UPDATE public.team_games SET opponent_team_id = stub_id WHERE id = cal.id;
    PERFORM public.match_calendar_game(cal.id);
    filled := filled + 1;
  END LOOP;

  RETURN filled;
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_opponents(UUID, TEXT, BOOLEAN, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_opponents(UUID, TEXT, BOOLEAN, BOOLEAN) TO authenticated;

DROP FUNCTION IF EXISTS public.lookup_tournament_team(UUID, TEXT);
CREATE FUNCTION public.lookup_tournament_team(
  p_tournament_id UUID,
  p_query TEXT
)
RETURNS TABLE (
  team_id UUID,
  team_name TEXT,
  team_join_code TEXT,
  team_age_group TEXT,
  team_skill_level TEXT,
  team_city TEXT,
  team_state TEXT,
  team_gender TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  query_text TEXT := btrim(COALESCE(p_query, ''));
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can look up a team.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF query_text = '' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT t.id, t.name::TEXT, t.join_code::TEXT, t.age_group::TEXT, t.skill_level::TEXT, t.city::TEXT, t.state::TEXT, t.gender::TEXT
  FROM public.teams t
  WHERE t.active = TRUE
    AND t.listing_status = 'official'
    AND (event_row.sport_id IS NULL OR t.sport_id = event_row.sport_id)
    AND (t.join_code = upper(query_text) OR t.name ILIKE '%' || query_text || '%')
  ORDER BY CASE WHEN t.join_code = upper(query_text) THEN 0 ELSE 1 END, t.name
  LIMIT 20;
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_tournament_team(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_tournament_team(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.register_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID,
  p_age_group TEXT
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  team_row public.teams%ROWTYPE;
  saved public.tournament_registrations%ROWTYPE;
  age_text TEXT := btrim(COALESCE(p_age_group, ''));
  was_registered BOOLEAN := FALSE;
  gender_text TEXT;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can register a team.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND OR event_row.event_kind <> 'tournament' THEN
    RAISE EXCEPTION 'Teams register for a tournament.';
  END IF;
  IF age_text = '' THEN
    RAISE EXCEPTION 'Choose an age group.';
  END IF;
  SELECT * INTO team_row FROM public.teams WHERE id = p_team_id AND active = TRUE AND listing_status = 'official';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Choose an official team.';
  END IF;
  IF event_row.sport_id IS NOT NULL AND team_row.sport_id IS DISTINCT FROM event_row.sport_id THEN
    RAISE EXCEPTION 'That team plays a different sport.';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered'
  ) INTO was_registered;

  INSERT INTO public.tournament_registrations (tournament_id, team_id, age_group, division_id, status, updated_at)
  VALUES (p_tournament_id, p_team_id, age_text, NULL, 'registered', NOW())
  ON CONFLICT (tournament_id, team_id) DO UPDATE
    SET age_group = EXCLUDED.age_group,
        division_id = CASE
          WHEN public.tournament_registrations.status = 'withdrawn' THEN NULL
          ELSE public.tournament_registrations.division_id
        END,
        status = 'registered',
        updated_at = NOW()
  RETURNING * INTO saved;

  PERFORM public.follow_registered_tournament_team(p_tournament_id, p_team_id);

  gender_text := public.gender_post_label(team_row.gender);

  IF NOT was_registered THEN
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status
    ) VALUES (
      'tournament', p_tournament_id, auth.uid(), 'staff', 'feed',
      public.feed_team_tag(team_row.id, team_row.name) || ' is registered for ' || age_text
        || CASE WHEN gender_text IS NULL THEN '' ELSE ' (' || gender_text || ')' END
        || '.'
        || E'\n[View tournament](/tournaments/' || p_tournament_id::TEXT || ')',
      FALSE, FALSE, TRUE, TRUE, 'approved'
    );
  END IF;

  RETURN saved;
END;
$$;

DROP FUNCTION IF EXISTS public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN);

CREATE OR REPLACE FUNCTION public.save_mapped_game(
  p_team_id UUID,
  p_team_game_id UUID DEFAULT NULL,
  p_date DATE DEFAULT NULL,
  p_time TIME DEFAULT NULL,
  p_opponent_team_id UUID DEFAULT NULL,
  p_create_unofficial BOOLEAN DEFAULT FALSE,
  p_opponent_name TEXT DEFAULT NULL,
  p_contact_email TEXT DEFAULT NULL,
  p_home_or_away TEXT DEFAULT 'home',
  p_duration_minutes INTEGER DEFAULT 60,
  p_location TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_outcome TEXT DEFAULT NULL,
  p_team_score INTEGER DEFAULT NULL,
  p_opponent_score INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.teams%ROWTYPE;
  opponent public.teams%ROWTYPE;
  opponent_id UUID := p_opponent_team_id;
  saved public.team_games%ROWTYPE;
  previous_game_id UUID;
  invite_token UUID;
  email_text TEXT := lower(btrim(COALESCE(p_contact_email, '')));
  home_side TEXT := CASE WHEN p_home_or_away = 'away' THEN 'away' ELSE 'home' END;
  outcome_text TEXT := NULLIF(btrim(COALESCE(p_outcome, '')), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to save a game';
  END IF;
  IF NOT public.is_team_staff(p_team_id) THEN
    RAISE EXCEPTION 'Only team staff can save a game';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Event date is required';
  END IF;
  IF p_duration_minutes IS NULL OR p_duration_minutes < 1 OR p_duration_minutes > 720 THEN
    RAISE EXCEPTION 'Duration must be between 1 and 720 minutes';
  END IF;
  IF outcome_text IS NOT NULL AND outcome_text NOT IN ('win', 'loss', 'tie') THEN
    RAISE EXCEPTION 'Outcome must be win, loss, or tie';
  END IF;

  SELECT * INTO viewing FROM public.teams WHERE id = p_team_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Team not found';
  END IF;

  IF p_team_game_id IS NOT NULL THEN
    SELECT * INTO saved FROM public.team_games WHERE id = p_team_game_id AND team_id = p_team_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Scheduled game not found';
    END IF;
    previous_game_id := saved.game_id;
    IF saved.tournament_event_id IS NOT NULL THEN
      IF outcome_text IS NULL AND p_team_score IS NOT NULL AND p_opponent_score IS NOT NULL THEN
        outcome_text := CASE
          WHEN p_team_score > p_opponent_score THEN 'win'
          WHEN p_team_score < p_opponent_score THEN 'loss'
          ELSE 'tie'
        END;
      END IF;
      UPDATE public.team_games
      SET notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
          outcome = outcome_text,
          team_score = p_team_score,
          opponent_score = p_opponent_score,
          updated_at = NOW()
      WHERE id = saved.id
      RETURNING * INTO saved;
      PERFORM public.apply_tournament_official_result(saved.tournament_event_id);
      SELECT * INTO saved FROM public.team_games WHERE id = saved.id;
      RETURN jsonb_build_object(
        'game', to_jsonb(saved),
        'invite_token', NULL,
        'opponent_team_id', saved.opponent_team_id,
        'opponent_listing_status', 'official'
      );
    END IF;
    IF opponent_id IS NULL AND NOT COALESCE(p_create_unofficial, FALSE) THEN
      opponent_id := saved.opponent_team_id;
    END IF;
  END IF;

  IF opponent_id IS NULL AND COALESCE(p_create_unofficial, FALSE) THEN
    opponent_id := public.find_or_create_unofficial_opponent(p_team_id, p_opponent_name);
  END IF;

  IF opponent_id IS NULL AND NULLIF(btrim(COALESCE(p_opponent_name, '')), '') IS NOT NULL THEN
    SELECT t.id INTO opponent_id
    FROM public.teams t
    WHERE t.active = TRUE
      AND t.sport_id IS NOT DISTINCT FROM viewing.sport_id
      AND t.season IS NOT DISTINCT FROM viewing.season
      AND t.season_year IS NOT DISTINCT FROM viewing.season_year
      AND t.age_group IS NOT DISTINCT FROM viewing.age_group
      AND public.mapped_team_gender(t.gender) IS NOT DISTINCT FROM public.mapped_team_gender(viewing.gender)
      AND public.normalize_team_name(t.name) = public.normalize_team_name(p_opponent_name)
    ORDER BY CASE WHEN t.listing_status = 'official' THEN 0 ELSE 1 END
    LIMIT 1;
  END IF;

  IF opponent_id IS NULL THEN
    RAISE EXCEPTION 'Choose an opponent or create a team';
  END IF;
  IF opponent_id = p_team_id THEN
    RAISE EXCEPTION 'A team cannot play itself';
  END IF;

  SELECT * INTO opponent FROM public.teams WHERE id = opponent_id AND active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Opponent team not found';
  END IF;
  IF opponent.sport_id IS DISTINCT FROM viewing.sport_id
     OR opponent.season IS DISTINCT FROM viewing.season
     OR opponent.season_year IS DISTINCT FROM viewing.season_year THEN
    RAISE EXCEPTION 'Opponent must share this team''s sport and season';
  END IF;

  IF outcome_text IS NULL AND p_team_score IS NOT NULL AND p_opponent_score IS NOT NULL THEN
    outcome_text := CASE
      WHEN p_team_score > p_opponent_score THEN 'win'
      WHEN p_team_score < p_opponent_score THEN 'loss'
      ELSE 'tie'
    END;
  END IF;

  IF p_team_game_id IS NULL THEN
    INSERT INTO public.team_games (
      team_id, date, time, event_type, opponent_name, opponent_team_id,
      location, notes, home_or_away, duration_minutes, outcome, team_score, opponent_score
    ) VALUES (
      p_team_id, p_date, p_time, 'game', opponent.name, opponent.id,
      NULLIF(btrim(COALESCE(p_location, '')), ''),
      NULLIF(btrim(COALESCE(p_notes, '')), ''),
      home_side, p_duration_minutes, outcome_text, p_team_score, p_opponent_score
    )
    RETURNING * INTO saved;
  ELSE
    UPDATE public.team_games
    SET date = p_date,
        time = p_time,
        event_type = 'game',
        opponent_name = opponent.name,
        opponent_team_id = opponent.id,
        location = NULLIF(btrim(COALESCE(p_location, '')), ''),
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        home_or_away = home_side,
        duration_minutes = p_duration_minutes,
        outcome = outcome_text,
        team_score = p_team_score,
        opponent_score = p_opponent_score,
        game_id = NULL,
        updated_at = NOW()
    WHERE id = p_team_game_id
    RETURNING * INTO saved;
  END IF;

  PERFORM public.match_calendar_game(saved.id);
  SELECT * INTO saved FROM public.team_games WHERE id = saved.id;

  IF previous_game_id IS NOT NULL AND previous_game_id IS DISTINCT FROM saved.game_id THEN
    PERFORM public.sync_shared_game_result(previous_game_id);
  END IF;

  IF email_text <> '' AND opponent.listing_status = 'unofficial' THEN
    UPDATE public.opponent_invites
    SET status = 'cancelled'
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) <> email_text;

    SELECT token INTO invite_token
    FROM public.opponent_invites
    WHERE team_id = opponent.id
      AND status = 'pending'
      AND lower(email) = email_text
    LIMIT 1;

    IF invite_token IS NULL THEN
      INSERT INTO public.opponent_invites (
        team_id, email, invited_by, scheduling_team_id, game_id, status
      ) VALUES (
        opponent.id, email_text, auth.uid(), p_team_id, saved.game_id, 'pending'
      )
      RETURNING token INTO invite_token;
    ELSE
      UPDATE public.opponent_invites
      SET game_id = COALESCE(saved.game_id, game_id),
          scheduling_team_id = COALESCE(scheduling_team_id, p_team_id)
      WHERE token = invite_token;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'game', to_jsonb(saved),
    'invite_token', invite_token,
    'opponent_team_id', opponent.id,
    'opponent_listing_status', opponent.listing_status
  );
END;
$$;


-- Resolving into an official team requires a rating. When the caller omits p_rating,
-- the surviving team's stored rating is used.
DROP FUNCTION IF EXISTS public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN, TEXT);

CREATE OR REPLACE FUNCTION public.resolve_unofficial_team(
  p_stub_id UUID,
  p_target_id UUID,
  p_name TEXT,
  p_sport_id UUID,
  p_age_group TEXT,
  p_skill_level TEXT,
  p_phone TEXT,
  p_city TEXT,
  p_state TEXT,
  p_zip TEXT,
  p_home_venue TEXT,
  p_venue_address TEXT DEFAULT NULL,
  p_description TEXT DEFAULT NULL,
  p_season TEXT DEFAULT NULL,
  p_season_year INTEGER DEFAULT NULL,
  p_sport_details JSONB DEFAULT '{}'::jsonb,
  p_requires_guardian BOOLEAN DEFAULT TRUE,
  p_gender TEXT DEFAULT NULL,
  p_rating NUMERIC DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  stub public.teams%ROWTYPE;
  target public.teams%ROWTYPE;
  surviving UUID;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_team_manager(p_stub_id) THEN
    RAISE EXCEPTION 'Only a manager of the unofficial team can resolve it';
  END IF;

  SELECT * INTO stub FROM public.teams WHERE id = p_stub_id;
  IF NOT FOUND OR stub.listing_status <> 'unofficial' OR stub.active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Unofficial team not found';
  END IF;

  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_skill_level, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_phone, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_city, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_state, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_zip, '')), '') IS NULL
     OR NULLIF(btrim(COALESCE(p_home_venue, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Fill the official team fields before resolving';
  END IF;

  IF p_target_id IS NULL OR p_target_id = p_stub_id THEN
    IF COALESCE(p_rating, stub.rating) IS NULL THEN
      RAISE EXCEPTION 'Rating is required';
    END IF;
    UPDATE public.teams
    SET name = btrim(p_name),
        sport_id = COALESCE(p_sport_id, stub.sport_id),
        age_group = COALESCE(NULLIF(btrim(p_age_group), ''), stub.age_group),
        gender = COALESCE(NULLIF(btrim(p_gender), ''), stub.gender),
        skill_level = btrim(p_skill_level),
        phone = btrim(p_phone),
        city = btrim(p_city),
        state = btrim(p_state),
        zip = btrim(p_zip),
        home_venue = btrim(p_home_venue),
        venue_address = NULLIF(btrim(COALESCE(p_venue_address, '')), ''),
        description = NULLIF(btrim(COALESCE(p_description, '')), ''),
        season = COALESCE(NULLIF(btrim(p_season), ''), stub.season),
        season_year = COALESCE(p_season_year, stub.season_year),
        sport_details = COALESCE(p_sport_details, '{}'::jsonb),
        rating = COALESCE(p_rating, stub.rating),
        requires_guardian = COALESCE(p_requires_guardian, TRUE),
        requires_guardian_confirmed = TRUE,
        user_id = COALESCE(user_id, auth.uid()),
        listing_status = 'official',
        status = 'Active',
        active = TRUE
    WHERE id = p_stub_id;
    surviving := p_stub_id;
  ELSE
    SELECT * INTO target FROM public.teams WHERE id = p_target_id;
    IF NOT FOUND OR target.listing_status <> 'official' OR NOT public.is_team_manager(p_target_id) THEN
      RAISE EXCEPTION 'Match this unofficial team to an official team you manage';
    END IF;
    IF target.sport_id IS DISTINCT FROM stub.sport_id
       OR target.season IS DISTINCT FROM stub.season
       OR target.season_year IS DISTINCT FROM stub.season_year THEN
      RAISE EXCEPTION 'The official team must share this sport and season';
    END IF;

    IF COALESCE(p_rating, target.rating) IS NULL THEN
      RAISE EXCEPTION 'Rating is required';
    END IF;

    UPDATE public.teams
    SET name = btrim(p_name),
        sport_id = COALESCE(p_sport_id, target.sport_id),
        age_group = COALESCE(NULLIF(btrim(p_age_group), ''), target.age_group),
        gender = COALESCE(NULLIF(btrim(p_gender), ''), target.gender),
        skill_level = btrim(p_skill_level),
        phone = btrim(p_phone),
        city = btrim(p_city),
        state = btrim(p_state),
        zip = btrim(p_zip),
        home_venue = btrim(p_home_venue),
        venue_address = NULLIF(btrim(COALESCE(p_venue_address, '')), ''),
        description = NULLIF(btrim(COALESCE(p_description, '')), ''),
        season = COALESCE(NULLIF(btrim(p_season), ''), target.season),
        season_year = COALESCE(p_season_year, target.season_year),
        sport_details = COALESCE(p_sport_details, target.sport_details),
        rating = COALESCE(p_rating, target.rating),
        requires_guardian = COALESCE(p_requires_guardian, target.requires_guardian),
        requires_guardian_confirmed = TRUE
    WHERE id = p_target_id;

    PERFORM public.rewrite_team_reference(p_stub_id, p_target_id);

    INSERT INTO public.team_staff (team_id, user_id, role)
    SELECT p_target_id, ts.user_id, ts.role
    FROM public.team_staff ts
    WHERE ts.team_id = p_stub_id
    ON CONFLICT (team_id, user_id) DO NOTHING;

    UPDATE public.teams
    SET active = FALSE,
        status = 'Inactive',
        listing_status = 'unofficial',
        follower_rank = NULL
    WHERE id = p_stub_id;

    surviving := p_target_id;
  END IF;

  UPDATE public.team_games tg
  SET opponent_name = official.name
  FROM public.teams official
  WHERE official.id = surviving
    AND tg.opponent_team_id = surviving;

  PERFORM public.ensure_resolved_team_calendar_rows(surviving);
  PERFORM public.rematch_games_for_team(surviving);
  RETURN surviving;
END;
$$;



REVOKE ALL ON FUNCTION public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN, TEXT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_unofficial_team(UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, JSONB, BOOLEAN, TEXT, NUMERIC) TO authenticated;

UPDATE public.feed_posts post
SET body = public.feed_team_tag(team.id, team.name)
  || ' is registered for '
  || COALESCE(registration.age_group, 'the tournament')
  || CASE
       WHEN public.gender_post_label(team.gender) IS NULL THEN ''
       ELSE ' (' || public.gender_post_label(team.gender) || ')'
     END
  || '.'
  || E'\n[View tournament](/tournaments/' || post.owner_id::TEXT || ')',
    updated_at = NOW()
FROM public.tournament_registrations registration
JOIN public.teams team ON team.id = registration.team_id
WHERE post.owner_kind = 'tournament'
  AND post.is_public = TRUE
  AND post.owner_id = registration.tournament_id
  AND post.post_kind = 'feed'
  AND post.parent_id IS NULL
  AND post.body LIKE '% is registered for %'
  AND (
    post.body LIKE team.name || ' is registered for %'
    OR post.body LIKE public.feed_team_tag(team.id, team.name) || ' is registered for %'
  );


-- ---------------------------------------------------------------------------
-- Team rating.
-- Teams of every sport give themselves a rating from 50 to 100.
-- New official teams need one. Unofficial stubs and older teams may have none.
-- Values from the retired sport_details.mhr key move onto teams.rating.
-- An out-of-range legacy value stops the script so it is not dropped or changed.
-- Safe to re-run.
-- ---------------------------------------------------------------------------

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS rating NUMERIC;

DO $$
DECLARE
  legacy RECORD;
  invalid TEXT;
  has_updated_at_trigger BOOLEAN;
BEGIN
  FOR legacy IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.teams'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) LIKE '%''mhr''%'
  LOOP
    EXECUTE format('ALTER TABLE public.teams DROP CONSTRAINT %I', legacy.conname);
  END LOOP;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.teams'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) LIKE '%jsonb_typeof(sport_details)%'
  ) THEN
    ALTER TABLE public.teams
      ADD CONSTRAINT teams_sport_details_object CHECK (jsonb_typeof(sport_details) = 'object');
  END IF;

  SELECT string_agg(format('%s (%s): %s', name, id, sport_details -> 'mhr'), ', ' ORDER BY name)
  INTO invalid
  FROM public.teams
  WHERE sport_details ? 'mhr'
    AND CASE
      WHEN jsonb_typeof(sport_details -> 'mhr') = 'number'
        THEN (sport_details ->> 'mhr')::numeric NOT BETWEEN 50 AND 100
      ELSE TRUE
    END;

  IF invalid IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy team ratings outside 50 to 100 need a decision before migrating: %', invalid;
  END IF;

  IF EXISTS (SELECT 1 FROM public.teams WHERE sport_details ? 'mhr') THEN
    has_updated_at_trigger := EXISTS (
      SELECT 1 FROM pg_trigger
      WHERE tgrelid = 'public.teams'::regclass AND tgname = 'update_teams_updated_at'
    );
    IF has_updated_at_trigger THEN
      ALTER TABLE public.teams DISABLE TRIGGER update_teams_updated_at;
    END IF;

    UPDATE public.teams
    SET rating = (sport_details ->> 'mhr')::numeric,
        sport_details = sport_details - 'mhr'
    WHERE sport_details ? 'mhr';

    IF has_updated_at_trigger THEN
      ALTER TABLE public.teams ENABLE TRIGGER update_teams_updated_at;
    END IF;
  END IF;
END;
$$;

ALTER TABLE public.teams DROP CONSTRAINT IF EXISTS teams_rating_check;
ALTER TABLE public.teams
  ADD CONSTRAINT teams_rating_check CHECK (rating IS NULL OR (rating >= 50 AND rating <= 100));

GRANT SELECT (rating) ON public.teams TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.require_team_rating()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.listing_status = 'official' AND NEW.rating IS NULL THEN
    IF TG_OP = 'INSERT'
       OR OLD.rating IS NOT NULL
       OR OLD.listing_status IS DISTINCT FROM 'official' THEN
      RAISE EXCEPTION 'Rating is required' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS teams_require_rating ON public.teams;
CREATE TRIGGER teams_require_rating
BEFORE INSERT OR UPDATE OF rating, listing_status ON public.teams
FOR EACH ROW
EXECUTE FUNCTION public.require_team_rating();

CREATE INDEX IF NOT EXISTS idx_teams_rating_rank
  ON public.teams (sport_id, rating DESC, follower_count DESC, name)
  WHERE active = TRUE AND status = 'Active' AND listing_status = 'official' AND follower_rank IS NOT NULL;

SELECT public.refresh_all_team_follower_ranks();

-- Ranked team counts for each age and mapped gender group of a sport.
CREATE OR REPLACE FUNCTION public.ranking_groups(p_sport_id UUID)
RETURNS TABLE (age_group TEXT, gender TEXT, team_count INTEGER)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT t.age_group::TEXT, public.mapped_team_gender(t.gender), COUNT(*)::INTEGER
  FROM public.teams t
  WHERE t.sport_id = p_sport_id
    AND t.active = TRUE
    AND t.status = 'Active'
    AND t.listing_status = 'official'
    AND t.follower_rank IS NOT NULL
  GROUP BY 1, 2;
$$;

REVOKE ALL ON FUNCTION public.ranking_groups(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ranking_groups(UUID) TO anon, authenticated;

-- Unpublished tournaments: the creator can read back a new row before staff exists,
-- and other users cannot see the tournament or its posts until it is published.
DROP POLICY IF EXISTS "Owners can view own tournaments" ON public.tournaments;
CREATE POLICY "Owners can view own tournaments" ON public.tournaments
  FOR SELECT USING (auth.uid() = user_id OR public.is_tournament_staff(id));

DROP POLICY IF EXISTS "Owners can manage tournaments" ON public.tournaments;
CREATE POLICY "Owners can manage tournaments" ON public.tournaments
  FOR ALL USING (auth.uid() = user_id OR public.is_tournament_staff(id))
  WITH CHECK (public.is_tournament_staff(id) OR auth.uid() = user_id);

DROP POLICY IF EXISTS "Users insert own outside follows" ON public.follows;
CREATE POLICY "Users insert own outside follows" ON public.follows
  FOR INSERT WITH CHECK (
    user_id = auth.uid()
    AND is_assignment = FALSE
    AND (
      target_kind <> 'team'
      OR EXISTS (
        SELECT 1 FROM public.teams
        WHERE teams.id = target_id
          AND teams.listing_status = 'official'
          AND teams.active = TRUE
      )
    )
    AND (
      target_kind <> 'tournament'
      OR EXISTS (SELECT 1 FROM public.tournaments WHERE tournaments.id = target_id)
    )
  );

CREATE OR REPLACE FUNCTION public.can_select_feed_post(post_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  reader UUID := auth.uid();
  role TEXT;
BEGIN
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  WHILE post.parent_id IS NOT NULL LOOP
    SELECT * INTO post FROM public.feed_posts WHERE id = post.parent_id;
    IF NOT FOUND THEN
      RETURN FALSE;
    END IF;
  END LOOP;

  IF post.post_kind = 'inquiry' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.author_id = reader THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'team' AND public.is_team_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'tournament' AND public.is_tournament_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'team' AND public.is_team_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'tournament' AND public.is_tournament_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.is_public THEN
      RETURN public.can_open_tournament(post.owner_id);
    END IF;
    RETURN public.is_tournament_staff(post.owner_id)
      OR public.is_private_post_recipient(post.id, post.owner_id);
  END IF;

  IF post.is_public AND public.team_is_publicly_listed(post.owner_id) THEN
    RETURN TRUE;
  END IF;

  IF reader IS NULL THEN
    RETURN FALSE;
  END IF;

  IF post.author_id = reader THEN
    RETURN TRUE;
  END IF;

  role := public.team_feed_role(post.owner_id, reader);
  IF role = 'staff' THEN
    RETURN TRUE;
  END IF;
  IF role = 'guardian' AND (post.audience_guardians OR post.is_public) THEN
    RETURN TRUE;
  END IF;
  IF role = 'player' AND (post.audience_players OR post.is_public) THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_for_you_feed()
RETURNS TABLE (
  item_kind TEXT,
  item_id UUID,
  owner_kind TEXT,
  owner_id UUID,
  owner_name TEXT,
  author_name TEXT,
  body TEXT,
  created_at TIMESTAMPTZ,
  payload JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to open Feed.';
  END IF;

  RETURN QUERY
  SELECT *
  FROM (
    SELECT
      'post'::TEXT AS item_kind,
      post.id AS item_id,
      post.owner_kind::TEXT,
      post.owner_id,
      CASE
        WHEN post.owner_kind = 'team' THEN teams.name
        ELSE tournaments.name
      END::TEXT AS owner_name,
      CASE
        WHEN post.team_game_id IS NOT NULL THEN COALESCE(teams.name, 'TeamTango user')
        ELSE COALESCE(public.user_display_name(post.author_id), 'TeamTango user')
      END::TEXT AS author_name,
      post.body::TEXT,
      post.created_at,
      jsonb_build_object(
        'author_role', post.author_role,
        'is_public', post.is_public,
        'team_game_id', post.team_game_id,
        'audience_players', post.audience_players,
        'audience_guardians', post.audience_guardians,
        'audience_staff', post.audience_staff,
        'reaction_up', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'up'),
        'reaction_down', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'down'),
        'reaction_heart', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'heart'),
        'my_reaction_up', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'up'),
        'my_reaction_down', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'down'),
        'my_reaction_heart', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'heart'),
        'reply_count', (SELECT COUNT(*) FROM public.feed_posts reply WHERE reply.parent_id = post.id),
        'author_id', post.author_id,
        'author_avatar_url', public.user_avatar_url(post.author_id),
        'owner_avatar_url', CASE WHEN post.owner_kind = 'team' THEN teams.logo_url ELSE NULL END
      ) AS payload
    FROM public.feed_posts post
    LEFT JOIN public.teams ON post.owner_kind = 'team' AND teams.id = post.owner_id
    LEFT JOIN public.tournaments ON post.owner_kind = 'tournament' AND tournaments.id = post.owner_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = post.owner_kind
     AND follows.target_id = post.owner_id
    WHERE post.post_kind = 'feed'
      AND post.parent_id IS NULL
      AND post.is_public = TRUE
      AND (
        (post.owner_kind = 'tournament' AND public.can_open_tournament(post.owner_id))
        OR public.team_is_publicly_listed(post.owner_id)
      )

    UNION ALL

    SELECT
      'score'::TEXT,
      games.id,
      'team'::TEXT,
      games.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (COALESCE(games.opponent_name, 'Opponent') || ': ' ||
        COALESCE(games.team_score::TEXT, '-') || '-' || COALESCE(games.opponent_score::TEXT, '-') ||
        COALESCE(' · ' || games.outcome, ''))::TEXT,
      COALESCE(games.updated_at, games.created_at),
      jsonb_build_object(
        'opponent_name', games.opponent_name,
        'team_score', games.team_score,
        'opponent_score', games.opponent_score,
        'outcome', games.outcome,
        'date', games.date,
        'location', games.location
      )
    FROM public.team_games games
    JOIN public.teams ON teams.id = games.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = games.team_id
    WHERE games.event_type = 'game'
      AND (games.outcome IS NOT NULL OR games.team_score IS NOT NULL OR games.opponent_score IS NOT NULL)
      AND public.team_is_publicly_listed(games.team_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.feed_posts outcome_post
        WHERE outcome_post.team_game_id = games.id
          AND outcome_post.parent_id IS NULL
          AND outcome_post.is_public = TRUE
      )

    UNION ALL

    SELECT
      'availability'::TEXT,
      slots.id,
      'team'::TEXT,
      slots.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (slots.date::TEXT || ' · ' || CASE WHEN slots.type = 'travel' THEN 'Available to Travel' ELSE 'Available to Host' END)::TEXT,
      slots.created_at,
      jsonb_build_object(
        'date', slots.date,
        'type', slots.type,
        'time', slots.time,
        'all_day', slots.all_day,
        'notes', slots.notes
      )
    FROM public.team_availability slots
    JOIN public.teams ON teams.id = slots.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = slots.team_id
    WHERE slots.type IN ('available', 'travel')
      AND slots.date >= CURRENT_DATE
      AND public.team_is_publicly_listed(slots.team_id)
  ) items
  ORDER BY items.created_at DESC
  LIMIT 200;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_feed_audience(post public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_name TEXT;
  tournament_name TEXT;
  author_name TEXT;
BEGIN
  author_name := COALESCE(public.user_display_name(post.author_id), 'TeamTango user');

  IF post.post_kind = 'inquiry' THEN
    IF post.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(team_name, 'your team'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.team_staff staff
      WHERE staff.team_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(tournament_name, 'your tournament'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    END IF;
    RETURN;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF NOT post.is_public THEN
      PERFORM public.notify_tournament_private_post(post, NULL);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id,
           'feed',
           COALESCE(tournament_name, 'A tournament') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'tournament',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id
      AND (public.is_published_tournament(post.owner_id) OR public.user_belongs_to_tournament(follows.user_id, post.owner_id));
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;

  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id,
         CASE WHEN post.promotion_status = 'pending' THEN 'promotion_request' ELSE 'feed' END,
         CASE
           WHEN post.promotion_status = 'pending' THEN 'Promotion requested on ' || COALESCE(team_name, 'your team')
           ELSE COALESCE(team_name, 'A team') || ' posted'
         END,
         left(public.feed_body_plain(post.body), 140),
         post.owner_id,
         jsonb_build_object(
           'post_id', post.id,
           'owner_kind', 'team',
           'owner_id', post.owner_id,
           'is_public', post.is_public
         )
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = post.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = post.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = post.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM post.author_id
    AND (
      public.team_feed_role(post.owner_id, members.user_id) = 'staff'
      OR post.is_public
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'guardian'
        AND post.audience_guardians
      )
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'player'
        AND post.audience_players
      )
    );

  IF post.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id,
           'feed',
           COALESCE(team_name, 'A team') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'team',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, post.owner_id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_feed_reply(reply public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  root public.feed_posts%ROWTYPE;
  team_name TEXT;
  tournament_name TEXT;
BEGIN
  SELECT * INTO root FROM public.feed_posts WHERE id = reply.parent_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  WHILE root.parent_id IS NOT NULL LOOP
    SELECT * INTO root FROM public.feed_posts WHERE id = root.parent_id;
    IF NOT FOUND THEN
      RETURN;
    END IF;
  END LOOP;

  IF root.post_kind = 'inquiry' THEN
    IF root.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(team_name, 'your team'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(tournament_name, 'your tournament'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;

    IF root.from_kind = 'team' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSIF root.from_kind = 'tournament' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;
    RETURN;
  END IF;

  IF root.owner_kind = 'tournament' THEN
    IF NOT root.is_public THEN
      PERFORM public.notify_tournament_private_post(root, reply);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id, 'feed',
           COALESCE(tournament_name, 'A tournament') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'tournament', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id
      AND (public.is_published_tournament(root.owner_id) OR public.user_belongs_to_tournament(follows.user_id, root.owner_id));
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id, 'feed',
         COALESCE(team_name, 'A team') || ' reply',
         left(reply.body, 140), root.owner_id,
         jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', root.is_public)
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = root.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = root.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = root.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM reply.author_id
    AND (
      public.team_feed_role(root.owner_id, members.user_id) = 'staff'
      OR root.is_public
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'guardian' AND root.audience_guardians)
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'player' AND root.audience_players)
    );

  IF root.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id, 'feed',
           COALESCE(team_name, 'A team') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, root.owner_id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_follower_summary(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  summary JSONB;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION 'Sign in to view this follower.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.notifications
    WHERE user_id = auth.uid()
      AND kind = 'follow'
      AND payload ->> 'follower_id' = p_user_id::text
  ) AND NOT EXISTS (
    SELECT 1
    FROM public.follows f
    WHERE f.user_id = p_user_id
      AND f.target_kind = 'team'
      AND f.is_assignment = FALSE
      AND public.is_team_staff(f.target_id)
  ) THEN
    RAISE EXCEPTION 'You can only view followers of teams you staff.';
  END IF;

  SELECT jsonb_build_object(
    'display_name', COALESCE(public.user_display_name(p_user_id), 'TeamTango user'),
    'assignments', COALESCE((
      SELECT jsonb_agg(item ORDER BY item ->> 'name')
      FROM (
        SELECT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', ts.role,
          'season', t.season,
          'season_year', t.season_year
        ) AS item
        FROM public.team_staff ts
        JOIN public.teams t ON t.id = ts.team_id
        WHERE ts.user_id = p_user_id

        UNION ALL

        SELECT jsonb_build_object(
          'kind', 'tournament',
          'name', tn.name,
          'role', tns.role,
          'season', NULL,
          'season_year', NULL
        )
        FROM public.tournament_staff tns
        JOIN public.tournaments tn ON tn.id = tns.tournament_id
        WHERE tns.user_id = p_user_id
          AND public.can_open_tournament(tn.id)

        UNION ALL

        SELECT DISTINCT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END,
          'season', t.season,
          'season_year', t.season_year
        )
        FROM public.player_users pu
        JOIN public.team_roster tr ON tr.player_id = pu.player_id
        JOIN public.teams t ON t.id = tr.team_id
        WHERE pu.user_id = p_user_id
          AND NOT EXISTS (
            SELECT 1 FROM public.team_staff ts
            WHERE ts.team_id = tr.team_id AND ts.user_id = p_user_id
          )
      ) assignments
    ), '[]'::jsonb)
  )
  INTO summary;

  RETURN summary;
END;
$$;

-- ---------------------------------------------------------------------------
-- Tournament Discover: matching teams in availability tiers
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_team_games_team_date ON public.team_games (team_id, date);
CREATE INDEX IF NOT EXISTS idx_teams_discover_match ON public.teams (sport_id, age_group, skill_level)
  WHERE active = TRUE AND status = 'Active' AND listing_status = 'official';

DROP FUNCTION IF EXISTS public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT, TEXT);

-- p_team_name is optional so callers that pass only the earlier arguments keep working.
CREATE OR REPLACE FUNCTION public.discover_for_tournament(
  p_tournament_id UUID,
  p_age_group TEXT DEFAULT NULL,
  p_skill_level TEXT DEFAULT NULL,
  p_distance_miles DOUBLE PRECISION DEFAULT NULL,
  p_availability TEXT DEFAULT NULL,
  p_gender TEXT DEFAULT NULL,
  p_team_name TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  viewing public.tournaments%ROWTYPE;
  team_rows JSONB := '[]'::JSONB;
  types TEXT[];
  gender_filter TEXT := NULLIF(p_gender, '');
  availability_filter TEXT := NULLIF(p_availability, '');
  age_filter TEXT := NULLIF(p_age_group, '');
  level_filter TEXT := NULLIF(p_skill_level, '');
  name_filter TEXT := NULLIF(lower(btrim(COALESCE(p_team_name, ''))), '');
  advertised_ages TEXT[];
  advertised_levels TEXT[];
  max_miles DOUBLE PRECISION;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Discover requires a tournament staff assignment';
  END IF;

  SELECT * INTO viewing FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tournament not found';
  END IF;
  IF viewing.start_date IS NULL OR viewing.end_date IS NULL THEN
    RETURN jsonb_build_object('teams', '[]'::JSONB);
  END IF;

  types := CASE
    WHEN availability_filter = 'host' THEN ARRAY['available']
    WHEN availability_filter = 'travel' THEN ARRAY['travel']
    ELSE ARRAY['available', 'travel']
  END;
  advertised_ages := CASE WHEN cardinality(viewing.age_groups) > 0 THEN viewing.age_groups::TEXT[] END;
  advertised_levels := CASE WHEN cardinality(viewing.skill_levels) > 0 THEN viewing.skill_levels::TEXT[] END;
  max_miles := CASE WHEN viewing.latitude IS NOT NULL AND viewing.longitude IS NOT NULL THEN p_distance_miles END;

  WITH candidates AS MATERIALIZED (
    SELECT t.id, t.name,
      public.discover_miles(
        viewing.latitude::DOUBLE PRECISION, viewing.longitude::DOUBLE PRECISION,
        t.latitude::DOUBLE PRECISION, t.longitude::DOUBLE PRECISION
      ) AS distance
    FROM public.teams t
    WHERE t.active = TRUE
      AND t.status = 'Active'
      AND t.listing_status = 'official'
      AND t.user_id <> auth.uid()
      AND (viewing.sport_id IS NULL OR t.sport_id = viewing.sport_id)
      AND (advertised_ages IS NULL OR t.age_group = ANY (advertised_ages))
      AND (advertised_levels IS NULL OR t.skill_level = ANY (advertised_levels))
      AND (age_filter IS NULL OR t.age_group = age_filter)
      AND (level_filter IS NULL OR t.skill_level = level_filter)
      AND (gender_filter IS NULL OR public.mapped_team_gender(t.gender) = gender_filter)
      AND (name_filter IS NULL OR strpos(lower(t.name), name_filter) > 0)
  ),
  ranked AS (
    SELECT c.id, c.name, c.distance, tier.rank, tier.status
    FROM candidates c
    CROSS JOIN LATERAL (
      SELECT
        COALESCE(BOOL_OR(a.type = 'available'), FALSE) AS has_host,
        COALESCE(BOOL_OR(a.type = 'travel'), FALSE) AS has_travel,
        COALESCE(BOOL_OR(a.type = 'unavailable'), FALSE) AS has_unavailable
      FROM public.team_availability a
      WHERE a.team_id = c.id
        AND a.date >= viewing.start_date
        AND a.date <= viewing.end_date
    ) slots
    CROSS JOIN LATERAL (
      SELECT
        CASE WHEN slots.has_host OR slots.has_travel THEN 1
             WHEN busy.scheduled OR slots.has_unavailable THEN 3
             ELSE 2 END AS rank,
        CASE WHEN slots.has_host OR slots.has_travel THEN 'available'
             WHEN busy.scheduled THEN 'scheduled'
             WHEN slots.has_unavailable THEN 'unavailable'
             ELSE 'open' END AS status
      FROM (
        SELECT NOT (slots.has_host OR slots.has_travel) AND EXISTS (
          SELECT 1 FROM public.team_games g
          WHERE g.team_id = c.id
            AND g.date >= viewing.start_date
            AND g.date <= viewing.end_date
        ) AS scheduled
      ) busy
    ) tier
    WHERE (max_miles IS NULL OR (c.distance IS NOT NULL AND c.distance <= max_miles))
      AND (
        availability_filter IS NULL
        OR (availability_filter = 'host' AND slots.has_host)
        OR (availability_filter = 'travel' AND slots.has_travel)
        OR (availability_filter = 'both' AND slots.has_host AND slots.has_travel)
        OR (availability_filter NOT IN ('host', 'travel', 'both') AND tier.rank = 1)
      )
    ORDER BY tier.rank, c.distance ASC NULLS LAST, c.name, c.id
    LIMIT 50
  )
  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', t.id, 'user_id', t.user_id, 'name', t.name, 'sport_id', t.sport_id,
      'age_group', t.age_group, 'gender', t.gender, 'skill_level', t.skill_level,
      'city', t.city, 'state', t.state, 'zip', t.zip, 'home_venue', t.home_venue,
      'description', t.description, 'logo_url', t.logo_url, 'status', t.status, 'active', t.active,
      'latitude', t.latitude, 'longitude', t.longitude, 'created_at', t.created_at, 'updated_at', t.updated_at,
      'season', t.season, 'season_year', t.season_year,
      'sport', jsonb_build_object('name', COALESCE(s.name, 'Sport not set')),
      'distance', r.distance,
      'availableDates', COALESCE(dates.available_dates, '[]'::JSONB),
      'scheduleTier', r.rank,
      'scheduleStatus', r.status
    )
    ORDER BY r.rank, r.distance ASC NULLS LAST, r.name, r.id
  ), '[]'::JSONB)
  INTO team_rows
  FROM ranked r
  JOIN public.teams t ON t.id = r.id
  LEFT JOIN public.sports s ON s.id = t.sport_id
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(jsonb_build_object('date', a.date, 'type', a.type) ORDER BY a.date) AS available_dates
    FROM public.team_availability a
    WHERE r.rank = 1
      AND a.team_id = r.id
      AND a.date >= viewing.start_date
      AND a.date <= viewing.end_date
      AND a.type = ANY (types)
  ) dates ON TRUE;

  RETURN jsonb_build_object('teams', team_rows);
END;
$$;

REVOKE ALL ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discover_for_tournament(UUID, TEXT, TEXT, DOUBLE PRECISION, TEXT, TEXT, TEXT) TO authenticated;
-- Private tournament posts addressed to registered teams.
CREATE OR REPLACE FUNCTION public.guard_multi_team_post_reply()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.parent_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.feed_posts parent WHERE parent.id = NEW.parent_id AND parent.multi_team
  ) THEN
    RAISE EXCEPTION 'Posts sent to several teams do not take replies. Start a new private post.';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.guard_multi_team_post_reply() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS feed_posts_guard_multi_team_reply ON public.feed_posts;
CREATE TRIGGER feed_posts_guard_multi_team_reply
BEFORE INSERT OR UPDATE OF parent_id ON public.feed_posts
FOR EACH ROW EXECUTE FUNCTION public.guard_multi_team_post_reply();

CREATE OR REPLACE FUNCTION public.create_tournament_private_post(
  tournament_uuid UUID,
  post_body TEXT,
  p_team_ids UUID[] DEFAULT NULL,
  p_as_team_id UUID DEFAULT NULL
)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
  team_ids UUID[];
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to post.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.tournaments WHERE id = tournament_uuid AND event_kind = 'tournament') THEN
    RAISE EXCEPTION 'Private team posts are for tournaments.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Posts can be up to 2000 characters.';
  END IF;

  IF p_as_team_id IS NOT NULL THEN
    IF NOT public.is_team_staff(p_as_team_id) THEN
      RAISE EXCEPTION 'Only that team''s staff can post for it.';
    END IF;
    team_ids := ARRAY[p_as_team_id];
  ELSE
    IF NOT public.is_tournament_staff(tournament_uuid) THEN
      RAISE EXCEPTION 'Only tournament staff can post to teams.';
    END IF;
    SELECT COALESCE(array_agg(DISTINCT ids.id), ARRAY[]::UUID[]) INTO team_ids
    FROM unnest(COALESCE(p_team_ids, ARRAY[]::UUID[])) AS ids(id)
    WHERE ids.id IS NOT NULL;
  END IF;

  IF cardinality(team_ids) = 0 THEN
    RAISE EXCEPTION 'Choose at least one team.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(team_ids) AS ids(id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.tournament_registrations registration
      WHERE registration.tournament_id = tournament_uuid
        AND registration.team_id = ids.id
        AND registration.status = 'registered'
    )
  ) THEN
    RAISE EXCEPTION 'Choose teams registered in this tournament.';
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status,
    origin_team_id, multi_team
  ) VALUES (
    'tournament', tournament_uuid, auth.uid(), 'staff', 'feed', cleaned,
    FALSE, FALSE, TRUE, FALSE, 'none',
    p_as_team_id, cardinality(team_ids) > 1
  )
  RETURNING * INTO created;

  INSERT INTO public.feed_post_teams (post_id, team_id)
  SELECT created.id, ids.id FROM unnest(team_ids) AS ids(id);

  PERFORM public.notify_feed_audience(created);
  RETURN created;
END;
$$;

-- Tournament home feed: public posts, private team posts, and inquiries with registered teams.
-- Inquiries stay stored as inquiries so older clients keep reading them.
DROP FUNCTION IF EXISTS public.get_tournament_home_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[], TEXT, UUID);
CREATE FUNCTION public.get_tournament_home_feed(
  tournament_uuid UUID,
  p_limit INTEGER DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_after_created_at TIMESTAMPTZ DEFAULT NULL,
  p_after_id UUID DEFAULT NULL,
  p_post_ids UUID[] DEFAULT NULL,
  p_scope TEXT DEFAULT 'all',
  p_team_id UUID DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT,
  audience_teams JSONB,
  origin_team_id UUID,
  multi_team BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH viewer AS (
    SELECT public.is_tournament_staff(tournament_uuid) AS staff
  ),
  candidates AS (
    SELECT post.id, NULL::UUID AS inquiry_team_id
    FROM public.feed_posts post
    WHERE post.owner_kind = 'tournament'
      AND post.owner_id = tournament_uuid
      AND post.post_kind = 'feed'
      AND post.parent_id IS NULL
      AND (
        (post.is_public AND p_team_id IS NULL AND COALESCE(p_scope, 'all') IN ('all', 'public'))
        OR (
          NOT post.is_public
          AND COALESCE(p_scope, 'all') IN ('all', 'private')
          AND (p_team_id IS NULL OR EXISTS (
            SELECT 1 FROM public.feed_post_teams audience
            WHERE audience.post_id = post.id
              AND audience.team_id = p_team_id
              AND ((SELECT staff FROM viewer) OR public.is_team_staff(p_team_id))
          ))
        )
      )
    UNION ALL
    SELECT post.id, registration.team_id
    FROM public.tournament_registrations registration
    JOIN public.feed_posts post
      ON post.post_kind = 'inquiry'
     AND post.parent_id IS NULL
     AND (
       (post.owner_kind = 'tournament' AND post.owner_id = tournament_uuid AND post.from_kind = 'team' AND post.from_id = registration.team_id)
       OR (post.owner_kind = 'team' AND post.owner_id = registration.team_id AND post.from_kind = 'tournament' AND post.from_id = tournament_uuid)
     )
    WHERE registration.tournament_id = tournament_uuid
      AND COALESCE(p_scope, 'all') IN ('all', 'private')
      AND (p_team_id IS NULL OR registration.team_id = p_team_id)
      AND (
        (SELECT staff FROM viewer)
        OR (registration.status = 'registered' AND public.is_team_staff(registration.team_id))
      )
      AND NOT (
        post.body = 'Staff thread for this registered team.'
        AND NOT EXISTS (SELECT 1 FROM public.feed_posts child WHERE child.parent_id = post.id)
      )
  ),
  page AS (
    SELECT post.id, candidates.inquiry_team_id
    FROM candidates
    JOIN public.feed_posts post ON post.id = candidates.id
    WHERE auth.uid() IS NOT NULL
      AND public.can_open_tournament(tournament_uuid)
      AND (p_post_ids IS NULL OR post.id = ANY (p_post_ids))
      AND (
        p_before_created_at IS NULL
        OR (post.created_at, post.id) < (
          p_before_created_at,
          COALESCE(p_before_id, '00000000-0000-0000-0000-000000000000'::uuid)
        )
      )
      AND (
        p_after_created_at IS NULL
        OR (post.created_at, post.id) > (
          p_after_created_at,
          COALESCE(p_after_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
        )
      )
      AND public.can_select_feed_post(post.id)
    ORDER BY
      CASE WHEN p_after_created_at IS NOT NULL THEN post.created_at END ASC,
      CASE WHEN p_after_created_at IS NOT NULL THEN post.id END ASC,
      CASE WHEN p_after_created_at IS NULL THEN post.created_at END DESC,
      CASE WHEN p_after_created_at IS NULL THEN post.id END DESC
    LIMIT CASE
      WHEN p_post_ids IS NOT NULL OR p_limit IS NULL THEN NULL
      ELSE GREATEST(1, LEAST(p_limit, 100))
    END
  )
  SELECT row.*,
    CASE WHEN post.is_public THEN '[]'::JSONB ELSE COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', team.id,
        'name', team.name,
        'withdrawn', registration.status IS DISTINCT FROM 'registered'
      ) ORDER BY team.name, team.id)
      FROM public.teams team
      LEFT JOIN public.tournament_registrations registration
        ON registration.tournament_id = tournament_uuid AND registration.team_id = team.id
      WHERE (
          team.id = page.inquiry_team_id
          OR team.id IN (SELECT audience.team_id FROM public.feed_post_teams audience WHERE audience.post_id = post.id)
        )
        AND ((SELECT staff FROM viewer) OR (registration.status = 'registered' AND public.is_team_staff(team.id)))
    ), '[]'::JSONB) END,
    CASE
      WHEN page.inquiry_team_id IS NOT NULL AND post.from_kind = 'team'
        AND post.body <> 'Staff thread for this registered team.' THEN page.inquiry_team_id
      WHEN (SELECT staff FROM viewer) OR public.is_team_staff(post.origin_team_id) THEN post.origin_team_id
      ELSE NULL
    END,
    post.multi_team
  FROM page
  JOIN public.feed_posts post ON post.id = page.id
  CROSS JOIN LATERAL public.feed_post_row(post) row
  ORDER BY
    CASE WHEN p_after_created_at IS NOT NULL THEN post.created_at END ASC,
    CASE WHEN p_after_created_at IS NOT NULL THEN post.id END ASC,
    CASE WHEN p_after_created_at IS NULL THEN post.created_at END DESC,
    CASE WHEN p_after_created_at IS NULL THEN post.id END DESC;
$$;

-- Empty placeholder threads from the old Team threads tab.
DELETE FROM public.feed_posts post
WHERE post.post_kind = 'inquiry'
  AND post.parent_id IS NULL
  AND post.owner_kind = 'tournament'
  AND post.body = 'Staff thread for this registered team.'
  AND NOT EXISTS (SELECT 1 FROM public.feed_posts child WHERE child.parent_id = post.id)
  AND NOT EXISTS (SELECT 1 FROM public.feed_reactions reaction WHERE reaction.post_id = post.id);

REVOKE ALL ON FUNCTION public.create_tournament_private_post(UUID, TEXT, UUID[], UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_tournament_home_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[], TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_tournament_private_post(UUID, TEXT, UUID[], UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_home_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[], TEXT, UUID) TO authenticated;

-- ---------------------------------------------------------------------------
-- Training
-- Safe to re-run. Existing team and tournament behavior stays in place.
-- ---------------------------------------------------------------------------

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS home_location_label TEXT,
  ADD COLUMN IF NOT EXISTS home_place_id TEXT,
  ADD COLUMN IF NOT EXISTS home_latitude DECIMAL(10, 8),
  ADD COLUMN IF NOT EXISTS home_longitude DECIMAL(11, 8);

CREATE TABLE IF NOT EXISTS public.trainings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  name VARCHAR(120) NOT NULL,
  sport_id UUID REFERENCES public.sports(id) NOT NULL,
  description TEXT,
  logo_url TEXT,
  join_code VARCHAR(12),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT trainings_name_present CHECK (length(btrim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.training_staff (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  role VARCHAR(20) NOT NULL CHECK (role IN ('head_trainer', 'trainer')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (training_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.training_events (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE NOT NULL,
  event_date DATE NOT NULL,
  event_time TIME,
  location VARCHAR(200) NOT NULL,
  place_id TEXT,
  latitude DECIMAL(10, 8),
  longitude DECIMAL(11, 8),
  age_group VARCHAR(40) NOT NULL,
  age_groups TEXT[] NOT NULL DEFAULT '{}',
  gender VARCHAR(20) NOT NULL CHECK (gender IN ('boys', 'girls', 'coed')),
  skill_levels TEXT[] NOT NULL DEFAULT '{}',
  cost NUMERIC(10, 2),
  max_players INTEGER NOT NULL CHECK (max_players >= 1),
  description TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT training_events_location_present CHECK (length(btrim(location)) > 0),
  CONSTRAINT training_events_skills_present CHECK (cardinality(skill_levels) >= 1)
);

ALTER TABLE public.training_events ADD COLUMN IF NOT EXISTS age_groups TEXT[] NOT NULL DEFAULT '{}';

UPDATE public.training_events
SET age_groups = ARRAY[age_group]
WHERE cardinality(age_groups) = 0
  AND age_group IS NOT NULL
  AND btrim(age_group) <> '';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'training_events_ages_present'
  ) THEN
    ALTER TABLE public.training_events
      ADD CONSTRAINT training_events_ages_present CHECK (cardinality(age_groups) >= 1);
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.training_event_trainers (
  event_id UUID REFERENCES public.training_events(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  PRIMARY KEY (event_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.training_roster (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (training_id, player_id)
);

CREATE TABLE IF NOT EXISTS public.training_registrations (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  event_id UUID REFERENCES public.training_events(id) ON DELETE CASCADE NOT NULL,
  training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  status VARCHAR(20) NOT NULL CHECK (status IN ('registered', 'waitlisted', 'cancelled')),
  signed_up_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (event_id, player_id)
);

ALTER TABLE public.training_registrations
  ADD COLUMN IF NOT EXISTS payment_status TEXT NOT NULL DEFAULT 'unpaid',
  ADD COLUMN IF NOT EXISTS amount_cents INTEGER,
  ADD COLUMN IF NOT EXISTS stripe_checkout_session_id TEXT,
  ADD COLUMN IF NOT EXISTS stripe_payment_intent_id TEXT,
  ADD COLUMN IF NOT EXISTS stripe_refund_id TEXT,
  ADD COLUMN IF NOT EXISTS pay_token TEXT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'training_registrations_payment_status_check'
  ) THEN
    ALTER TABLE public.training_registrations
      ADD CONSTRAINT training_registrations_payment_status_check
      CHECK (payment_status IN ('unpaid', 'paid', 'refunded'));
  END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_training_registrations_pay_token
  ON public.training_registrations (pay_token)
  WHERE pay_token IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.training_stripe_accounts (
  training_id UUID PRIMARY KEY REFERENCES public.trainings(id) ON DELETE CASCADE,
  stripe_account_id TEXT NOT NULL UNIQUE,
  charges_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  details_submitted BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- One Stripe Connect account per user. Shared by every training, team, and
-- tournament that person heads or directs. A training that already connected
-- keeps its own training_stripe_accounts row so charges stay on that account.
CREATE TABLE IF NOT EXISTS public.user_stripe_accounts (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  stripe_account_id TEXT NOT NULL UNIQUE,
  charges_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  details_submitted BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_training_events_training_date
  ON public.training_events (training_id, event_date);
CREATE INDEX IF NOT EXISTS idx_training_registrations_event_status
  ON public.training_registrations (event_id, status);
CREATE INDEX IF NOT EXISTS idx_training_roster_training
  ON public.training_roster (training_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_trainings_join_code ON public.trainings(join_code);

ALTER TABLE public.staff_invites
  ADD COLUMN IF NOT EXISTS training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE;

ALTER TABLE public.staff_invites DROP CONSTRAINT IF EXISTS staff_invite_target;
ALTER TABLE public.staff_invites
  ADD CONSTRAINT staff_invite_target CHECK (
    (team_id IS NOT NULL AND tournament_id IS NULL AND training_id IS NULL AND role IN ('director', 'manager', 'coach'))
    OR (tournament_id IS NOT NULL AND team_id IS NULL AND training_id IS NULL AND role IN ('director', 'staff'))
    OR (training_id IS NOT NULL AND team_id IS NULL AND tournament_id IS NULL AND role IN ('head_trainer', 'trainer'))
  );

ALTER TABLE public.assignment_hides DROP CONSTRAINT IF EXISTS assignment_hides_assignment_kind_check;
ALTER TABLE public.assignment_hides
  ADD CONSTRAINT assignment_hides_assignment_kind_check
  CHECK (assignment_kind IN ('team', 'tournament', 'training'));

ALTER TABLE public.follows DROP CONSTRAINT IF EXISTS follows_target_kind_check;
ALTER TABLE public.follows
  ADD CONSTRAINT follows_target_kind_check
  CHECK (target_kind IN ('team', 'tournament', 'training'));

ALTER TABLE public.feed_posts DROP CONSTRAINT IF EXISTS feed_posts_owner_kind_check;
ALTER TABLE public.feed_posts
  ADD CONSTRAINT feed_posts_owner_kind_check
  CHECK (owner_kind IN ('team', 'tournament', 'training'));

ALTER TABLE public.feed_posts
  ADD COLUMN IF NOT EXISTS training_player_id UUID REFERENCES public.players(id) ON DELETE SET NULL;

ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS training_id UUID REFERENCES public.trainings(id) ON DELETE CASCADE;

CREATE OR REPLACE FUNCTION public.generate_join_code()
RETURNS VARCHAR
LANGUAGE plpgsql
AS $$
DECLARE
  candidate VARCHAR(8);
BEGIN
  LOOP
    candidate := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.teams WHERE join_code = candidate)
      AND NOT EXISTS (SELECT 1 FROM public.tournaments WHERE join_code = candidate)
      AND NOT EXISTS (SELECT 1 FROM public.trainings WHERE join_code = candidate);
  END LOOP;
  RETURN candidate;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_training_assignment_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.join_code IS NULL THEN
    NEW.join_code := public.generate_join_code();
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trainings_assignment_defaults ON public.trainings;
CREATE TRIGGER trainings_assignment_defaults
BEFORE INSERT OR UPDATE ON public.trainings
FOR EACH ROW
EXECUTE FUNCTION public.ensure_training_assignment_defaults();

CREATE OR REPLACE FUNCTION public.add_training_creator_staff()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.training_staff (training_id, user_id, role)
  VALUES (NEW.id, NEW.user_id, 'head_trainer')
  ON CONFLICT (training_id, user_id) DO NOTHING;
  PERFORM public.ensure_assignment_follow(NEW.user_id, 'training', NEW.id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trainings_add_creator_staff ON public.trainings;
CREATE TRIGGER trainings_add_creator_staff
AFTER INSERT ON public.trainings
FOR EACH ROW
EXECUTE FUNCTION public.add_training_creator_staff();

CREATE OR REPLACE FUNCTION public.is_training_staff(training_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.training_staff
    WHERE training_id = training_uuid
      AND user_id = user_uuid
  );
$$;

CREATE OR REPLACE FUNCTION public.is_training_head(training_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.training_staff
    WHERE training_id = training_uuid
      AND user_id = user_uuid
      AND role = 'head_trainer'
  );
$$;

CREATE OR REPLACE FUNCTION public.training_player_ids_for_user(training_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS SETOF UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT DISTINCT pu.player_id
  FROM public.player_users pu
  WHERE pu.user_id = user_uuid
    AND (
      EXISTS (
        SELECT 1 FROM public.training_roster roster
        WHERE roster.training_id = training_uuid AND roster.player_id = pu.player_id
      )
      OR EXISTS (
        SELECT 1
        FROM public.training_registrations registration
        JOIN public.training_events event ON event.id = registration.event_id
        WHERE registration.training_id = training_uuid
          AND registration.player_id = pu.player_id
          AND registration.status IN ('registered', 'waitlisted')
          AND event.event_date >= CURRENT_DATE
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.user_belongs_to_training(user_uuid UUID, training_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_training_staff(training_uuid, user_uuid)
    OR EXISTS (
      SELECT 1 FROM public.training_player_ids_for_user(training_uuid, user_uuid)
    );
$$;

CREATE OR REPLACE FUNCTION public.training_feed_role(training_uuid UUID, user_uuid UUID DEFAULT auth.uid())
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN user_uuid IS NULL THEN NULL
    WHEN public.is_training_staff(training_uuid, user_uuid) THEN 'staff'
    WHEN EXISTS (
      SELECT 1
      FROM public.player_users pu
      WHERE pu.user_id = user_uuid
        AND pu.relationship = 'player'
        AND pu.player_id IN (SELECT public.training_player_ids_for_user(training_uuid, user_uuid))
    ) THEN 'player'
    WHEN EXISTS (SELECT 1 FROM public.training_player_ids_for_user(training_uuid, user_uuid)) THEN 'guardian'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.can_open_training(training_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT auth.uid() IS NOT NULL AND (
    public.user_belongs_to_training(auth.uid(), training_uuid)
    OR EXISTS (
      SELECT 1 FROM public.follows
      WHERE user_id = auth.uid()
        AND target_kind = 'training'
        AND target_id = training_uuid
    )
    OR EXISTS (SELECT 1 FROM public.trainings WHERE id = training_uuid)
  );
$$;

CREATE OR REPLACE FUNCTION public.training_registered_count(event_uuid UUID)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COUNT(*)::INTEGER
  FROM public.training_registrations
  WHERE event_id = event_uuid
    AND status = 'registered';
$$;

CREATE OR REPLACE FUNCTION public.sync_training_staff_follow()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.drop_assignment_follow_if_unassigned(OLD.user_id, 'training', OLD.training_id);
    RETURN OLD;
  END IF;
  PERFORM public.ensure_assignment_follow(NEW.user_id, 'training', NEW.training_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_staff_assignment_follow ON public.training_staff;
CREATE TRIGGER training_staff_assignment_follow
AFTER INSERT OR DELETE ON public.training_staff
FOR EACH ROW
EXECUTE FUNCTION public.sync_training_staff_follow();

CREATE OR REPLACE FUNCTION public.sync_training_member_follows(training_uuid UUID, player_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  linked UUID;
BEGIN
  FOR linked IN
    SELECT user_id FROM public.player_users WHERE player_id = player_uuid
  LOOP
    IF public.user_belongs_to_training(linked, training_uuid) THEN
      PERFORM public.ensure_assignment_follow(linked, 'training', training_uuid);
    ELSE
      PERFORM public.drop_assignment_follow_if_unassigned(linked, 'training', training_uuid);
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.training_roster_follow_sync()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.sync_training_member_follows(OLD.training_id, OLD.player_id);
    RETURN OLD;
  END IF;
  PERFORM public.sync_training_member_follows(NEW.training_id, NEW.player_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_roster_assignment_follow ON public.training_roster;
CREATE TRIGGER training_roster_assignment_follow
AFTER INSERT OR DELETE ON public.training_roster
FOR EACH ROW
EXECUTE FUNCTION public.training_roster_follow_sync();

CREATE OR REPLACE FUNCTION public.training_registration_follow_sync()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.sync_training_member_follows(OLD.training_id, OLD.player_id);
    RETURN OLD;
  END IF;
  PERFORM public.sync_training_member_follows(NEW.training_id, NEW.player_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_registration_assignment_follow ON public.training_registrations;
CREATE TRIGGER training_registration_assignment_follow
AFTER INSERT OR UPDATE OR DELETE ON public.training_registrations
FOR EACH ROW
EXECUTE FUNCTION public.training_registration_follow_sync();

-- Membership, follows, and feed visibility

CREATE OR REPLACE FUNCTION public.claim_pending_staff_invites()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  invite_row public.staff_invites%ROWTYPE;
  claimed INTEGER := 0;
  user_email TEXT;
BEGIN
  SELECT email INTO user_email FROM public.user_profiles WHERE id = auth.uid();
  IF user_email IS NULL THEN
    RETURN 0;
  END IF;

  FOR invite_row IN
    SELECT * FROM public.staff_invites
    WHERE status = 'pending'
      AND lower(email) = lower(user_email)
  LOOP
    IF invite_row.team_id IS NOT NULL THEN
      INSERT INTO public.team_staff (team_id, user_id, role)
      VALUES (invite_row.team_id, auth.uid(), invite_row.role)
      ON CONFLICT (team_id, user_id) DO UPDATE SET role = EXCLUDED.role;
    ELSIF invite_row.training_id IS NOT NULL THEN
      INSERT INTO public.training_staff (training_id, user_id, role)
      VALUES (invite_row.training_id, auth.uid(), invite_row.role)
      ON CONFLICT (training_id, user_id) DO UPDATE SET role = EXCLUDED.role;
    ELSE
      INSERT INTO public.tournament_staff (tournament_id, user_id, role)
      VALUES (invite_row.tournament_id, auth.uid(), invite_row.role)
      ON CONFLICT (tournament_id, user_id) DO UPDATE SET role = EXCLUDED.role;
    END IF;
    UPDATE public.staff_invites SET status = 'accepted' WHERE id = invite_row.id;
    claimed := claimed + 1;
  END LOOP;

  RETURN claimed;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_assignment_roles()
RETURNS TABLE (
  assignment_kind TEXT,
  assignment_id UUID,
  role TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT 'team'::TEXT, team_id, role FROM public.team_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT 'tournament'::TEXT, tournament_id, role FROM public.tournament_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT 'training'::TEXT, training_id, role FROM public.training_staff WHERE user_id = auth.uid()
  UNION ALL
  SELECT DISTINCT 'team'::TEXT, tr.team_id,
    CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END
  FROM public.player_users pu
  JOIN public.team_roster tr ON tr.player_id = pu.player_id
  WHERE pu.user_id = auth.uid()
    AND NOT EXISTS (
      SELECT 1 FROM public.team_staff ts
      WHERE ts.team_id = tr.team_id AND ts.user_id = auth.uid()
    )
  UNION ALL
  SELECT DISTINCT 'tournament'::TEXT, r.tournament_id,
    CASE
      WHEN public.registered_tournament_role(r.tournament_id, auth.uid()) = 'director' THEN 'manager'
      ELSE public.registered_tournament_role(r.tournament_id, auth.uid())
    END
  FROM public.tournament_registrations r
  WHERE r.status = 'registered'
    AND public.registered_tournament_role(r.tournament_id, auth.uid()) IS NOT NULL
    AND NOT public.is_tournament_staff(r.tournament_id)
  UNION ALL
  SELECT DISTINCT 'training'::TEXT, training.id,
    CASE
      WHEN EXISTS (
        SELECT 1 FROM public.player_users pu
        WHERE pu.user_id = auth.uid()
          AND pu.relationship = 'player'
          AND pu.player_id IN (SELECT public.training_player_ids_for_user(training.id, auth.uid()))
      ) THEN 'player'
      ELSE 'guardian'
    END
  FROM public.trainings training
  WHERE EXISTS (SELECT 1 FROM public.training_player_ids_for_user(training.id, auth.uid()))
    AND NOT public.is_training_staff(training.id, auth.uid());
$$;

CREATE OR REPLACE FUNCTION public.drop_assignment_follow_if_unassigned(user_uuid UUID, kind TEXT, target_uuid UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF user_uuid IS NULL OR target_uuid IS NULL THEN
    RETURN;
  END IF;
  IF kind = 'team' AND public.user_belongs_to_team(user_uuid, target_uuid) THEN
    RETURN;
  END IF;
  IF kind = 'tournament' AND public.user_belongs_to_tournament(user_uuid, target_uuid) THEN
    RETURN;
  END IF;
  IF kind = 'training' AND public.user_belongs_to_training(user_uuid, target_uuid) THEN
    RETURN;
  END IF;
  DELETE FROM public.follows
  WHERE user_id = user_uuid
    AND target_kind = kind
    AND target_id = target_uuid
    AND is_assignment = TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_follow_of_own_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;
  IF NEW.target_kind = 'team' AND public.user_belongs_to_team(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this team';
  END IF;
  IF NEW.target_kind = 'tournament' AND public.user_belongs_to_tournament(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this tournament';
  END IF;
  IF NEW.target_kind = 'training' AND public.user_belongs_to_training(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this training';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_follow_created()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  follower_name TEXT;
  target_name TEXT;
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;

  follower_name := COALESCE(public.user_display_name(NEW.user_id), 'TeamTango user');

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'team', 'target_id', NEW.target_id)
    FROM public.team_staff staff
    WHERE staff.team_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSIF NEW.target_kind = 'training' THEN
    SELECT name INTO target_name FROM public.trainings WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, training_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your training'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'training', 'target_id', NEW.target_id)
    FROM public.training_staff staff
    WHERE staff.training_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSE
    SELECT name INTO target_name FROM public.tournaments WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your tournament'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'tournament', 'target_id', NEW.target_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id,
         CASE
           WHEN p_kind = 'team' THEN COALESCE(teams.follower_count, 0)::BIGINT
           ELSE COUNT(follows.id)
         END AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.teams
    ON p_kind = 'team'
   AND teams.id = ids.id
  LEFT JOIN public.follows
    ON p_kind IN ('tournament', 'training')
   AND follows.target_kind = p_kind
   AND follows.target_id = ids.id
   AND follows.is_assignment = FALSE
  WHERE p_kind IN ('team', 'tournament', 'training')
  GROUP BY ids.id, teams.follower_count;
$$;

CREATE OR REPLACE FUNCTION public.can_select_feed_post(post_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
  reader UUID := auth.uid();
  role TEXT;
BEGIN
  SELECT * INTO post FROM public.feed_posts WHERE id = post_uuid;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  WHILE post.parent_id IS NOT NULL LOOP
    SELECT * INTO post FROM public.feed_posts WHERE id = post.parent_id;
    IF NOT FOUND THEN
      RETURN FALSE;
    END IF;
  END LOOP;

  IF post.post_kind = 'inquiry' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.author_id = reader THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'team' AND public.is_team_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.owner_kind = 'tournament' AND public.is_tournament_staff(post.owner_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'team' AND public.is_team_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    IF post.from_kind = 'tournament' AND public.is_tournament_staff(post.from_id) THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END IF;

  IF post.owner_kind = 'training' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.is_public THEN
      RETURN public.can_open_training(post.owner_id);
    END IF;
    IF public.is_training_staff(post.owner_id, reader) THEN
      RETURN TRUE;
    END IF;
    RETURN post.training_player_id IS NOT NULL
      AND EXISTS (
        SELECT 1 FROM public.player_users
        WHERE user_id = reader AND player_id = post.training_player_id
      );
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF reader IS NULL THEN
      RETURN FALSE;
    END IF;
    IF post.is_public THEN
      RETURN public.can_open_tournament(post.owner_id);
    END IF;
    RETURN public.is_tournament_staff(post.owner_id)
      OR public.is_private_post_recipient(post.id, post.owner_id);
  END IF;

  IF post.is_public AND public.team_is_publicly_listed(post.owner_id) THEN
    RETURN TRUE;
  END IF;

  IF reader IS NULL THEN
    RETURN FALSE;
  END IF;

  IF post.author_id = reader THEN
    RETURN TRUE;
  END IF;

  role := public.team_feed_role(post.owner_id, reader);
  IF role = 'staff' THEN
    RETURN TRUE;
  END IF;
  IF role = 'guardian' AND (post.audience_guardians OR post.is_public) THEN
    RETURN TRUE;
  END IF;
  IF role = 'player' AND (post.audience_players OR post.is_public) THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;


CREATE OR REPLACE FUNCTION public.notify_training_feed(post public.feed_posts, reply public.feed_posts DEFAULT NULL)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  training_name TEXT;
  actor UUID := COALESCE(reply.author_id, post.author_id);
  body_text TEXT := left(public.feed_body_plain(COALESCE(reply.body, post.body)), 140);
  title_text TEXT;
BEGIN
  SELECT name INTO training_name FROM public.trainings WHERE id = post.owner_id;
  title_text := COALESCE(training_name, 'A training') || CASE WHEN reply.id IS NULL THEN ' posted' ELSE ' reply' END;

  IF post.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, training_id, payload)
    SELECT DISTINCT follows.user_id, 'feed', title_text, body_text, post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'reply_id', reply.id,
             'owner_kind', 'training',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'training'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM actor;
    RETURN;
  END IF;

  INSERT INTO public.notifications (user_id, kind, title, body, training_id, payload)
  SELECT DISTINCT recipients.user_id, 'feed', title_text, body_text, post.owner_id,
         jsonb_build_object(
           'post_id', post.id,
           'reply_id', reply.id,
           'owner_kind', 'training',
           'owner_id', post.owner_id,
           'is_public', FALSE
         )
  FROM (
    SELECT user_id FROM public.training_staff WHERE training_id = post.owner_id
    UNION
    SELECT user_id FROM public.player_users WHERE player_id = post.training_player_id
  ) recipients
  WHERE recipients.user_id IS DISTINCT FROM actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_trainings()
RETURNS SETOF public.trainings
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT training.*
  FROM public.trainings training
  WHERE public.user_belongs_to_training(auth.uid(), training.id)
  ORDER BY training.name;
$$;

CREATE OR REPLACE FUNCTION public.get_training(training_uuid UUID)
RETURNS public.trainings
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  row public.trainings%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to open training.';
  END IF;
  SELECT * INTO row FROM public.trainings WHERE id = training_uuid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Training not found.';
  END IF;
  RETURN row;
END;
$$;

DROP FUNCTION IF EXISTS public.save_training_event(UUID, UUID, DATE, TIME, TEXT, TEXT, DECIMAL, DECIMAL, TEXT, TEXT, TEXT[], NUMERIC, INTEGER, TEXT, UUID[]);
DROP FUNCTION IF EXISTS public.save_training_event(UUID, UUID, DATE, TIME, TEXT, TEXT, DECIMAL, DECIMAL, TEXT, TEXT, TEXT[], NUMERIC, INTEGER, TEXT, UUID[], TEXT[]);

CREATE OR REPLACE FUNCTION public.save_training_event(
  p_training_id UUID,
  p_event_id UUID,
  p_event_date DATE,
  p_event_time TIME,
  p_location TEXT,
  p_place_id TEXT,
  p_latitude DECIMAL,
  p_longitude DECIMAL,
  p_age_group TEXT,
  p_gender TEXT,
  p_skill_levels TEXT[],
  p_cost NUMERIC,
  p_max_players INTEGER,
  p_description TEXT,
  p_trainer_ids UUID[],
  p_age_groups TEXT[] DEFAULT NULL
)
RETURNS public.training_events
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.training_events%ROWTYPE;
  trainer UUID;
  ages TEXT[];
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_training_head(p_training_id) THEN
    RAISE EXCEPTION 'Only a head trainer can save an event.';
  END IF;
  ages := ARRAY(
    SELECT btrim(age)
    FROM unnest(
      COALESCE(p_age_groups, ARRAY[]::TEXT[])
      || CASE WHEN btrim(COALESCE(p_age_group, '')) = '' THEN ARRAY[]::TEXT[] ELSE ARRAY[p_age_group] END
    ) WITH ORDINALITY AS selected(age, n)
    WHERE btrim(COALESCE(age, '')) <> ''
    GROUP BY btrim(age)
    ORDER BY MIN(n)
  );
  IF p_event_date IS NULL OR btrim(COALESCE(p_location, '')) = '' OR cardinality(ages) < 1 THEN
    RAISE EXCEPTION 'Date, location, and age are required.';
  END IF;
  IF p_gender NOT IN ('boys', 'girls', 'coed') THEN
    RAISE EXCEPTION 'Choose a gender.';
  END IF;
  IF p_max_players IS NULL OR p_max_players < 1 THEN
    RAISE EXCEPTION 'Max players is required.';
  END IF;
  IF p_skill_levels IS NULL OR cardinality(p_skill_levels) < 1 THEN
    RAISE EXCEPTION 'Choose a skill range.';
  END IF;
  IF p_trainer_ids IS NULL OR cardinality(p_trainer_ids) < 1 THEN
    RAISE EXCEPTION 'Choose a trainer.';
  END IF;

  IF p_event_id IS NULL THEN
    INSERT INTO public.training_events (
      training_id, event_date, event_time, location, place_id, latitude, longitude,
      age_group, age_groups, gender, skill_levels, cost, max_players, description
    ) VALUES (
      p_training_id, p_event_date, p_event_time, btrim(p_location), p_place_id, p_latitude, p_longitude,
      ages[1], ages, p_gender, p_skill_levels, p_cost, p_max_players, NULLIF(btrim(COALESCE(p_description, '')), '')
    )
    RETURNING * INTO saved;
  ELSE
    UPDATE public.training_events
    SET event_date = p_event_date,
        event_time = p_event_time,
        location = btrim(p_location),
        place_id = p_place_id,
        latitude = p_latitude,
        longitude = p_longitude,
        age_group = ages[1],
        age_groups = ages,
        gender = p_gender,
        skill_levels = p_skill_levels,
        cost = p_cost,
        max_players = p_max_players,
        description = NULLIF(btrim(COALESCE(p_description, '')), ''),
        updated_at = NOW()
    WHERE id = p_event_id AND training_id = p_training_id
    RETURNING * INTO saved;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Event not found.';
    END IF;
    DELETE FROM public.training_event_trainers WHERE event_id = saved.id;
  END IF;

  FOREACH trainer IN ARRAY p_trainer_ids LOOP
    IF NOT public.is_training_staff(p_training_id, trainer) THEN
      RAISE EXCEPTION 'Trainers must be staff on this training.';
    END IF;
    INSERT INTO public.training_event_trainers (event_id, user_id)
    VALUES (saved.id, trainer)
    ON CONFLICT DO NOTHING;
  END LOOP;

  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_training_event(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.training_events%ROWTYPE;
BEGIN
  SELECT * INTO event_row FROM public.training_events WHERE id = p_event_id;
  IF NOT FOUND OR NOT public.is_training_head(event_row.training_id) THEN
    RAISE EXCEPTION 'Only a head trainer can delete an event.';
  END IF;
  DELETE FROM public.training_events WHERE id = p_event_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_training(p_training_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to manage trainings.';
  END IF;
  IF NOT public.is_training_head(p_training_id) THEN
    RAISE EXCEPTION 'Only a head trainer can delete this training.';
  END IF;

  DELETE FROM public.feed_posts
  WHERE owner_kind = 'training' AND owner_id = p_training_id;
  DELETE FROM public.follows
  WHERE target_kind = 'training' AND target_id = p_training_id;
  DELETE FROM public.assignment_hides
  WHERE assignment_kind = 'training' AND assignment_id = p_training_id;
  DELETE FROM public.trainings WHERE id = p_training_id;
END;
$$;

-- Posts and follows have no foreign key to trainings, so a deleted training
-- would otherwise leave them behind.
DELETE FROM public.feed_posts post
WHERE post.owner_kind = 'training'
  AND NOT EXISTS (SELECT 1 FROM public.trainings training WHERE training.id = post.owner_id);
DELETE FROM public.follows follow
WHERE follow.target_kind = 'training'
  AND NOT EXISTS (SELECT 1 FROM public.trainings training WHERE training.id = follow.target_id);
DELETE FROM public.assignment_hides hide
WHERE hide.assignment_kind = 'training'
  AND NOT EXISTS (SELECT 1 FROM public.trainings training WHERE training.id = hide.assignment_id);

CREATE OR REPLACE FUNCTION public.ensure_training_player(
  p_player_id UUID,
  p_first_name TEXT,
  p_last_name TEXT,
  p_relationship TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  player_uuid UUID := p_player_id;
  relation TEXT := CASE WHEN p_relationship = 'player' THEN 'player' ELSE 'guardian' END;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to register.';
  END IF;
  IF player_uuid IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.player_users
      WHERE player_id = player_uuid AND user_id = auth.uid()
    ) THEN
      RAISE EXCEPTION 'Choose one of your players.';
    END IF;
    RETURN player_uuid;
  END IF;
  IF btrim(COALESCE(p_first_name, '')) = '' OR btrim(COALESCE(p_last_name, '')) = '' THEN
    RAISE EXCEPTION 'Enter the player name.';
  END IF;
  INSERT INTO public.players (first_name, last_name, created_by)
  VALUES (btrim(p_first_name), btrim(p_last_name), auth.uid())
  RETURNING id INTO player_uuid;
  INSERT INTO public.player_users (player_id, user_id, relationship)
  VALUES (player_uuid, auth.uid(), relation);
  RETURN player_uuid;
END;
$$;

CREATE OR REPLACE FUNCTION public.add_training_roster_player(p_training_id UUID, p_player_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.training_roster (training_id, player_id)
  VALUES (p_training_id, p_player_id)
  ON CONFLICT (training_id, player_id) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.register_training_event(
  p_event_id UUID,
  p_player_id UUID DEFAULT NULL,
  p_first_name TEXT DEFAULT NULL,
  p_last_name TEXT DEFAULT NULL,
  p_relationship TEXT DEFAULT 'guardian'
)
RETURNS public.training_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.training_events%ROWTYPE;
  player_uuid UUID;
  next_status TEXT;
  saved public.training_registrations%ROWTYPE;
BEGIN
  SELECT * INTO event_row FROM public.training_events WHERE id = p_event_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Event not found.';
  END IF;
  IF event_row.event_date < CURRENT_DATE THEN
    RAISE EXCEPTION 'That event has already happened.';
  END IF;
  player_uuid := public.ensure_training_player(p_player_id, p_first_name, p_last_name, p_relationship);
  next_status := CASE
    WHEN public.training_registered_count(event_row.id) >= event_row.max_players THEN 'waitlisted'
    ELSE 'registered'
  END;

  INSERT INTO public.training_registrations (
    event_id, training_id, player_id, status, signed_up_by,
    payment_status, amount_cents, pay_token,
    stripe_checkout_session_id, stripe_payment_intent_id, stripe_refund_id
  )
  VALUES (
    event_row.id, event_row.training_id, player_uuid, next_status, auth.uid(),
    'unpaid',
    CASE WHEN event_row.cost IS NOT NULL AND event_row.cost > 0 THEN ROUND(event_row.cost * 100)::INTEGER ELSE NULL END,
    CASE
      WHEN next_status = 'registered' AND event_row.cost IS NOT NULL AND event_row.cost > 0
        THEN replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      ELSE NULL
    END,
    NULL, NULL, NULL
  )
  ON CONFLICT (event_id, player_id) DO UPDATE
    SET status = EXCLUDED.status,
        signed_up_by = auth.uid(),
        updated_at = NOW(),
        payment_status = 'unpaid',
        amount_cents = EXCLUDED.amount_cents,
        pay_token = EXCLUDED.pay_token,
        stripe_checkout_session_id = NULL,
        stripe_payment_intent_id = NULL,
        stripe_refund_id = NULL
    WHERE public.training_registrations.status = 'cancelled'
  RETURNING * INTO saved;

  IF saved.id IS NULL THEN
    SELECT * INTO saved FROM public.training_registrations
    WHERE event_id = event_row.id AND player_id = player_uuid;
    IF saved.status <> 'cancelled' THEN
      RAISE EXCEPTION 'That player is already signed up for this event.';
    END IF;
  END IF;

  PERFORM public.add_training_roster_player(event_row.training_id, player_uuid);
  INSERT INTO public.follows (user_id, target_kind, target_id, is_assignment)
  VALUES (auth.uid(), 'training', event_row.training_id, TRUE)
  ON CONFLICT (user_id, target_kind, target_id) DO UPDATE SET is_assignment = TRUE;
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.staff_register_training_player(p_event_id UUID, p_player_id UUID)
RETURNS public.training_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.training_events%ROWTYPE;
  saved public.training_registrations%ROWTYPE;
BEGIN
  SELECT * INTO event_row FROM public.training_events WHERE id = p_event_id;
  IF NOT FOUND OR NOT public.is_training_staff(event_row.training_id) THEN
    RAISE EXCEPTION 'Only training staff can register a player.';
  END IF;
  IF p_player_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.players WHERE id = p_player_id
  ) THEN
    RAISE EXCEPTION 'Choose a player.';
  END IF;

  INSERT INTO public.training_registrations (
    event_id, training_id, player_id, status, signed_up_by,
    payment_status, amount_cents, pay_token
  )
  VALUES (
    event_row.id, event_row.training_id, p_player_id, 'registered', auth.uid(),
    'unpaid',
    CASE WHEN event_row.cost IS NOT NULL AND event_row.cost > 0 THEN ROUND(event_row.cost * 100)::INTEGER ELSE NULL END,
    CASE WHEN event_row.cost IS NOT NULL AND event_row.cost > 0 THEN replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') ELSE NULL END
  )
  ON CONFLICT (event_id, player_id) DO UPDATE
    SET status = 'registered',
        signed_up_by = auth.uid(),
        updated_at = NOW(),
        payment_status = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN 'paid'
          ELSE 'unpaid'
        END,
        amount_cents = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN public.training_registrations.amount_cents
          WHEN event_row.cost IS NOT NULL AND event_row.cost > 0 THEN ROUND(event_row.cost * 100)::INTEGER
          ELSE NULL
        END,
        pay_token = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN public.training_registrations.pay_token
          WHEN event_row.cost IS NOT NULL AND event_row.cost > 0
            THEN COALESCE(public.training_registrations.pay_token, replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''))
          ELSE NULL
        END,
        stripe_checkout_session_id = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN public.training_registrations.stripe_checkout_session_id
          ELSE NULL
        END,
        stripe_payment_intent_id = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN public.training_registrations.stripe_payment_intent_id
          ELSE NULL
        END,
        stripe_refund_id = CASE
          WHEN public.training_registrations.payment_status = 'paid' THEN public.training_registrations.stripe_refund_id
          ELSE NULL
        END
  RETURNING * INTO saved;

  PERFORM public.add_training_roster_player(event_row.training_id, p_player_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.staff_add_training_roster_player(
  p_training_id UUID,
  p_first_name TEXT,
  p_last_name TEXT,
  p_player_id UUID DEFAULT NULL
)
RETURNS public.players
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  player_row public.players%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to roster a player.';
  END IF;
  IF NOT public.is_training_staff(p_training_id) THEN
    RAISE EXCEPTION 'Only training staff can roster a player.';
  END IF;
  IF p_player_id IS NOT NULL THEN
    SELECT * INTO player_row FROM public.players WHERE id = p_player_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Choose a player.';
    END IF;
  ELSE
    IF btrim(COALESCE(p_first_name, '')) = '' OR btrim(COALESCE(p_last_name, '')) = '' THEN
      RAISE EXCEPTION 'Enter the player name.';
    END IF;
    INSERT INTO public.players (first_name, last_name, created_by)
    VALUES (btrim(p_first_name), btrim(p_last_name), auth.uid())
    RETURNING * INTO player_row;
  END IF;
  PERFORM public.add_training_roster_player(p_training_id, player_row.id);
  RETURN player_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_training_registration(p_event_id UUID, p_player_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.training_events%ROWTYPE;
BEGIN
  SELECT * INTO event_row FROM public.training_events WHERE id = p_event_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Event not found.';
  END IF;
  IF NOT public.is_training_staff(event_row.training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users
       WHERE player_id = p_player_id AND user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot cancel that signup.';
  END IF;
  UPDATE public.training_registrations
  SET status = 'cancelled', updated_at = NOW()
  WHERE event_id = p_event_id AND player_id = p_player_id
    AND status IN ('registered', 'waitlisted');
  PERFORM public.sync_training_member_follows(event_row.training_id, p_player_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_training_roster_player(p_training_id UUID, p_player_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_training_staff(p_training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users
       WHERE player_id = p_player_id AND user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot remove that player.';
  END IF;
  DELETE FROM public.training_roster
  WHERE training_id = p_training_id AND player_id = p_player_id;
  PERFORM public.sync_training_member_follows(p_training_id, p_player_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.unfollow_training(p_training_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  player_uuid UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to unfollow.';
  END IF;
  IF public.is_training_staff(p_training_id) THEN
    RAISE EXCEPTION 'Staff stay on this training.';
  END IF;

  FOR player_uuid IN
    SELECT player_id FROM public.player_users WHERE user_id = auth.uid()
  LOOP
    DELETE FROM public.training_roster
    WHERE training_id = p_training_id AND player_id = player_uuid;
    PERFORM public.sync_training_member_follows(p_training_id, player_uuid);
  END LOOP;

  IF public.user_belongs_to_training(auth.uid(), p_training_id) THEN
    UPDATE public.follows
    SET is_assignment = TRUE
    WHERE user_id = auth.uid() AND target_kind = 'training' AND target_id = p_training_id;
  ELSE
    DELETE FROM public.follows
    WHERE user_id = auth.uid() AND target_kind = 'training' AND target_id = p_training_id;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.discover_trainings(
  p_lat DECIMAL DEFAULT NULL,
  p_lng DECIMAL DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_age TEXT DEFAULT NULL,
  p_gender TEXT DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  name TEXT,
  logo_url TEXT,
  sport_name TEXT,
  upcoming_count INTEGER,
  distance_miles DOUBLE PRECISION,
  closest_location TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    training.id,
    training.name::TEXT,
    training.logo_url,
    sports.name::TEXT,
    COUNT(event.id)::INTEGER,
    MIN(
      CASE
        WHEN p_lat IS NULL OR p_lng IS NULL OR event.latitude IS NULL OR event.longitude IS NULL THEN NULL
        ELSE (
          3959 * acos(
            least(1, greatest(-1,
              cos(radians(p_lat)) * cos(radians(event.latitude::DOUBLE PRECISION))
              * cos(radians(event.longitude::DOUBLE PRECISION) - radians(p_lng))
              + sin(radians(p_lat)) * sin(radians(event.latitude::DOUBLE PRECISION))
            ))
          )
        )
      END
    ),
    (ARRAY_AGG(event.location ORDER BY event.event_date, event.event_time))[1]
  FROM public.trainings training
  LEFT JOIN public.sports ON sports.id = training.sport_id
  JOIN public.training_events event
    ON event.training_id = training.id
   AND event.event_date >= CURRENT_DATE
  WHERE (p_name IS NULL OR btrim(p_name) = '' OR training.name ILIKE '%' || btrim(p_name) || '%')
    AND (
      p_age IS NULL OR btrim(p_age) = ''
      OR btrim(p_age) = ANY (event.age_groups)
      OR event.age_group = btrim(p_age)
    )
    AND (
      p_gender IS NULL OR btrim(p_gender) = ''
      OR event.gender = p_gender
      OR (p_gender = 'boys' AND event.gender = 'coed')
    )
  GROUP BY training.id, training.name, training.logo_url, sports.name
  ORDER BY
    CASE WHEN p_lat IS NULL OR p_lng IS NULL THEN 1 ELSE 0 END,
    MIN(
      CASE
        WHEN p_lat IS NULL OR p_lng IS NULL OR event.latitude IS NULL OR event.longitude IS NULL THEN NULL
        ELSE (
          3959 * acos(
            least(1, greatest(-1,
              cos(radians(p_lat)) * cos(radians(event.latitude::DOUBLE PRECISION))
              * cos(radians(event.longitude::DOUBLE PRECISION) - radians(p_lng))
              + sin(radians(p_lat)) * sin(radians(event.latitude::DOUBLE PRECISION))
            ))
          )
        )
      END
    ) NULLS LAST,
    training.name;
$$;

DROP FUNCTION IF EXISTS public.list_training_events(UUID, BOOLEAN);

CREATE OR REPLACE FUNCTION public.list_training_events(p_training_id UUID, p_upcoming_only BOOLEAN DEFAULT FALSE)
RETURNS TABLE (
  id UUID,
  training_id UUID,
  event_date DATE,
  event_time TIME,
  location TEXT,
  place_id TEXT,
  latitude DECIMAL,
  longitude DECIMAL,
  age_group TEXT,
  age_groups TEXT[],
  gender TEXT,
  skill_levels TEXT[],
  cost NUMERIC,
  max_players INTEGER,
  description TEXT,
  registered_count INTEGER,
  trainer_ids UUID[],
  my_status TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    event.id,
    event.training_id,
    event.event_date,
    event.event_time,
    event.location::TEXT,
    event.place_id,
    event.latitude,
    event.longitude,
    event.age_group::TEXT,
    CASE
      WHEN cardinality(event.age_groups) >= 1 THEN event.age_groups
      WHEN btrim(COALESCE(event.age_group, '')) = '' THEN ARRAY[]::TEXT[]
      ELSE ARRAY[event.age_group::TEXT]
    END,
    event.gender::TEXT,
    event.skill_levels,
    event.cost,
    event.max_players,
    event.description,
    public.training_registered_count(event.id),
    COALESCE((
      SELECT array_agg(trainer.user_id)
      FROM public.training_event_trainers trainer
      WHERE trainer.event_id = event.id
    ), ARRAY[]::UUID[]),
    (
      SELECT registration.status
      FROM public.training_registrations registration
      JOIN public.player_users pu ON pu.player_id = registration.player_id
      WHERE registration.event_id = event.id
        AND pu.user_id = auth.uid()
        AND registration.status IN ('registered', 'waitlisted')
      ORDER BY registration.created_at
      LIMIT 1
    )
  FROM public.training_events event
  WHERE event.training_id = p_training_id
    AND (NOT p_upcoming_only OR event.event_date >= CURRENT_DATE)
  ORDER BY event.event_date, event.event_time;
$$;

CREATE OR REPLACE FUNCTION public.create_training_feed_post(
  p_training_id UUID,
  p_body TEXT,
  p_public BOOLEAN DEFAULT FALSE,
  p_player_id UUID DEFAULT NULL
)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(p_body, ''));
  role TEXT;
  player_uuid UUID := p_player_id;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to post.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a post first.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Posts can be up to 2000 characters.';
  END IF;
  role := public.training_feed_role(p_training_id, auth.uid());
  IF role IS NULL AND NOT EXISTS (
    SELECT 1 FROM public.follows
    WHERE user_id = auth.uid() AND target_kind = 'training' AND target_id = p_training_id
  ) THEN
    RAISE EXCEPTION 'You cannot post on this training.';
  END IF;

  IF role = 'staff' AND COALESCE(p_public, FALSE) THEN
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status
    ) VALUES (
      'training', p_training_id, auth.uid(), 'staff', 'feed', cleaned,
      FALSE, FALSE, TRUE, TRUE, 'approved'
    )
    RETURNING * INTO created;
  ELSE
    IF role = 'staff' THEN
      IF player_uuid IS NULL THEN
        RAISE EXCEPTION 'Choose a player for a private post.';
      END IF;
    ELSE
      IF player_uuid IS NULL THEN
        SELECT ids INTO player_uuid
        FROM public.training_player_ids_for_user(p_training_id, auth.uid()) AS ids
        LIMIT 1;
      END IF;
      IF player_uuid IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.player_users
        WHERE user_id = auth.uid() AND player_id = player_uuid
      ) THEN
        RAISE EXCEPTION 'You can post privately to training staff.';
      END IF;
    END IF;
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status,
      training_player_id
    ) VALUES (
      'training', p_training_id, auth.uid(), COALESCE(role, 'guardian'), 'feed', cleaned,
      TRUE, TRUE, TRUE, FALSE, 'none', player_uuid
    )
    RETURNING * INTO created;
  END IF;

  PERFORM public.notify_feed_audience(created);
  RETURN created;
END;
$$;

CREATE OR REPLACE FUNCTION public.promote_training_post(p_post_id UUID)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  post public.feed_posts%ROWTYPE;
BEGIN
  SELECT * INTO post FROM public.feed_posts WHERE id = p_post_id;
  IF NOT FOUND OR post.owner_kind <> 'training' OR post.parent_id IS NOT NULL THEN
    RAISE EXCEPTION 'That post cannot be promoted.';
  END IF;
  IF NOT public.is_training_staff(post.owner_id) THEN
    RAISE EXCEPTION 'Only training staff can promote a post.';
  END IF;
  UPDATE public.feed_posts
  SET is_public = TRUE, promotion_status = 'approved', updated_at = NOW()
  WHERE id = p_post_id
  RETURNING * INTO post;
  PERFORM public.notify_feed_audience(post);
  RETURN post;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_training_home_feed(
  p_training_id UUID,
  p_limit INTEGER DEFAULT 50,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_player_name TEXT DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  owner_kind TEXT,
  owner_id UUID,
  author_id UUID,
  author_name TEXT,
  author_role TEXT,
  post_kind TEXT,
  body TEXT,
  audience_players BOOLEAN,
  audience_guardians BOOLEAN,
  audience_staff BOOLEAN,
  is_public BOOLEAN,
  promotion_status TEXT,
  from_kind TEXT,
  from_id UUID,
  from_name TEXT,
  owner_name TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  parent_id UUID,
  reply_count INTEGER,
  reaction_up INTEGER,
  reaction_down INTEGER,
  reaction_heart INTEGER,
  my_reaction_up BOOLEAN,
  my_reaction_down BOOLEAN,
  my_reaction_heart BOOLEAN,
  team_game_id UUID,
  author_avatar_url TEXT,
  training_player_id UUID,
  training_player_name TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    row.id, row.owner_kind, row.owner_id, row.author_id, row.author_name, row.author_role,
    row.post_kind, row.body, row.audience_players, row.audience_guardians, row.audience_staff,
    row.is_public, row.promotion_status, row.from_kind, row.from_id, row.from_name,
    (SELECT name FROM public.trainings WHERE id = post.owner_id),
    row.created_at, row.updated_at, row.parent_id, row.reply_count, row.reaction_up, row.reaction_down,
    row.reaction_heart, row.my_reaction_up, row.my_reaction_down, row.my_reaction_heart,
    row.team_game_id, row.author_avatar_url,
    post.training_player_id,
    CASE WHEN player.id IS NULL THEN NULL ELSE btrim(player.first_name || ' ' || player.last_name) END
  FROM public.feed_posts post
  CROSS JOIN LATERAL public.feed_post_row(post) row
  LEFT JOIN public.players player ON player.id = post.training_player_id
  WHERE post.owner_kind = 'training'
    AND post.owner_id = p_training_id
    AND post.parent_id IS NULL
    AND post.post_kind = 'feed'
    AND public.can_select_feed_post(post.id)
    AND (
      p_player_name IS NULL OR btrim(p_player_name) = ''
      OR (
        post.is_public = FALSE
        AND player.id IS NOT NULL
        AND (player.first_name || ' ' || player.last_name) ILIKE '%' || btrim(p_player_name) || '%'
      )
    )
    AND (
      p_before_created_at IS NULL
      OR post.created_at < p_before_created_at
      OR (post.created_at = p_before_created_at AND post.id < p_before_id)
    )
  ORDER BY post.created_at DESC, post.id DESC
  LIMIT GREATEST(COALESCE(p_limit, 50), 1);
$$;

CREATE OR REPLACE FUNCTION public.get_training_followers(p_training_id UUID)
RETURNS TABLE(user_id UUID, display_name TEXT, avatar_url TEXT, followed_at TIMESTAMPTZ)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_training_staff(p_training_id) THEN
    RAISE EXCEPTION 'Only training staff can see followers.';
  END IF;
  RETURN QUERY
  SELECT follows.user_id,
         COALESCE(public.user_display_name(follows.user_id), 'TeamTango user'),
         public.user_avatar_url(follows.user_id),
         follows.created_at
  FROM public.follows
  WHERE follows.target_kind = 'training'
    AND follows.target_id = p_training_id
    AND follows.is_assignment = FALSE
  ORDER BY follows.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_home_location(
  p_label TEXT,
  p_place_id TEXT,
  p_latitude DECIMAL,
  p_longitude DECIMAL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to save a home location.';
  END IF;
  UPDATE public.user_profiles
  SET home_location_label = NULLIF(btrim(COALESCE(p_label, '')), ''),
      home_place_id = p_place_id,
      home_latitude = p_latitude,
      home_longitude = p_longitude,
      updated_at = NOW()
  WHERE id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.training_discover_origin()
RETURNS TABLE(label TEXT, latitude DECIMAL, longitude DECIMAL)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  profile public.user_profiles%ROWTYPE;
BEGIN
  SELECT * INTO profile FROM public.user_profiles WHERE id = auth.uid();
  IF profile.home_latitude IS NOT NULL AND profile.home_longitude IS NOT NULL THEN
    RETURN QUERY SELECT profile.home_location_label, profile.home_latitude, profile.home_longitude;
    RETURN;
  END IF;
  RETURN QUERY
  SELECT (teams.city || ', ' || teams.state)::TEXT, teams.latitude, teams.longitude
  FROM public.teams
  WHERE teams.latitude IS NOT NULL
    AND teams.longitude IS NOT NULL
    AND (
      teams.user_id = auth.uid()
      OR EXISTS (SELECT 1 FROM public.team_staff WHERE team_id = teams.id AND user_id = auth.uid())
      OR EXISTS (
        SELECT 1
        FROM public.team_roster roster
        JOIN public.player_users pu ON pu.player_id = roster.player_id
        WHERE roster.team_id = teams.id AND pu.user_id = auth.uid()
      )
    )
  ORDER BY teams.created_at
  LIMIT 1;
END;
$$;

-- RLS
ALTER TABLE public.trainings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.training_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.training_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.training_event_trainers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.training_roster ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.training_registrations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Signed-in users can view trainings" ON public.trainings;
CREATE POLICY "Signed-in users can view trainings" ON public.trainings
  FOR SELECT TO authenticated USING (TRUE);

DROP POLICY IF EXISTS "Users can create trainings" ON public.trainings;
CREATE POLICY "Users can create trainings" ON public.trainings
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Head trainers can update trainings" ON public.trainings;
CREATE POLICY "Head trainers can update trainings" ON public.trainings
  FOR UPDATE TO authenticated USING (public.is_training_head(id)) WITH CHECK (public.is_training_head(id));

DROP POLICY IF EXISTS "Head trainers can delete trainings" ON public.trainings;
CREATE POLICY "Head trainers can delete trainings" ON public.trainings
  FOR DELETE TO authenticated USING (public.is_training_head(id));

DROP POLICY IF EXISTS "Users can view training staff" ON public.training_staff;
CREATE POLICY "Users can view training staff" ON public.training_staff
  FOR SELECT TO authenticated USING (public.can_open_training(training_id));

DROP POLICY IF EXISTS "Head trainers manage training staff" ON public.training_staff;
CREATE POLICY "Head trainers manage training staff" ON public.training_staff
  FOR ALL TO authenticated USING (public.is_training_head(training_id)) WITH CHECK (public.is_training_head(training_id));

DROP POLICY IF EXISTS "Signed-in users can view training events" ON public.training_events;
CREATE POLICY "Signed-in users can view training events" ON public.training_events
  FOR SELECT TO authenticated USING (TRUE);

DROP POLICY IF EXISTS "Signed-in users can view event trainers" ON public.training_event_trainers;
CREATE POLICY "Signed-in users can view event trainers" ON public.training_event_trainers
  FOR SELECT TO authenticated USING (TRUE);

DROP POLICY IF EXISTS "Training members can view roster" ON public.training_roster;
CREATE POLICY "Training members can view roster" ON public.training_roster
  FOR SELECT TO authenticated USING (
    public.is_training_staff(training_id)
    OR EXISTS (
      SELECT 1 FROM public.player_users
      WHERE player_id = training_roster.player_id AND user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Training members can view registrations" ON public.training_registrations;
CREATE POLICY "Training members can view registrations" ON public.training_registrations
  FOR SELECT TO authenticated USING (
    public.is_training_staff(training_id)
    OR EXISTS (
      SELECT 1 FROM public.player_users
      WHERE player_id = training_registrations.player_id AND user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Staff can view invites" ON public.staff_invites;
CREATE POLICY "Staff can view invites" ON public.staff_invites
  FOR SELECT USING (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
    OR (training_id IS NOT NULL AND public.is_training_staff(training_id))
    OR email = lower(auth.jwt() ->> 'email')
  );

DROP POLICY IF EXISTS "Staff can create invites" ON public.staff_invites;
CREATE POLICY "Staff can create invites" ON public.staff_invites
  FOR INSERT WITH CHECK (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
    OR (training_id IS NOT NULL AND public.is_training_head(training_id))
  );

DROP POLICY IF EXISTS "Staff can update invites" ON public.staff_invites;
CREATE POLICY "Staff can update invites" ON public.staff_invites
  FOR UPDATE USING (
    (team_id IS NOT NULL AND public.is_team_staff(team_id))
    OR (tournament_id IS NOT NULL AND public.is_tournament_staff(tournament_id))
    OR (training_id IS NOT NULL AND public.is_training_staff(training_id))
  );

GRANT SELECT, INSERT, UPDATE, DELETE ON public.trainings TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.training_staff TO authenticated;
GRANT SELECT ON public.training_events TO authenticated;
GRANT SELECT ON public.training_event_trainers TO authenticated;
GRANT SELECT ON public.training_roster TO authenticated;
GRANT SELECT ON public.training_registrations TO authenticated;
GRANT SELECT (home_location_label, home_place_id, home_latitude, home_longitude) ON public.user_profiles TO authenticated;

REVOKE ALL ON FUNCTION public.get_my_trainings() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_training(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_training_event(UUID, UUID, DATE, TIME, TEXT, TEXT, DECIMAL, DECIMAL, TEXT, TEXT, TEXT[], NUMERIC, INTEGER, TEXT, UUID[], TEXT[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_training_event(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_training(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.register_training_event(UUID, UUID, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.staff_register_training_player(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.staff_add_training_roster_player(UUID, TEXT, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_training_registration(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.remove_training_roster_player(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unfollow_training(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.discover_trainings(DECIMAL, DECIMAL, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_training_events(UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_training_feed_post(UUID, TEXT, BOOLEAN, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.promote_training_post(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_training_home_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_training_followers(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_home_location(TEXT, TEXT, DECIMAL, DECIMAL) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.training_discover_origin() FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_my_trainings() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_training_event(UUID, UUID, DATE, TIME, TEXT, TEXT, DECIMAL, DECIMAL, TEXT, TEXT, TEXT[], NUMERIC, INTEGER, TEXT, UUID[], TEXT[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_training_event(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_training(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.register_training_event(UUID, UUID, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_register_training_player(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.staff_add_training_roster_player(UUID, TEXT, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_training_registration(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.remove_training_roster_player(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unfollow_training(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.discover_trainings(DECIMAL, DECIMAL, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_training_events(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_training_feed_post(UUID, TEXT, BOOLEAN, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.promote_training_post(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training_home_feed(UUID, INTEGER, TIMESTAMPTZ, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training_followers(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_home_location(TEXT, TEXT, DECIMAL, DECIMAL) TO authenticated;
GRANT EXECUTE ON FUNCTION public.training_discover_origin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_training_staff(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_training_head(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.training_feed_role(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_open_training(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.user_belongs_to_training(UUID, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.notify_feed_audience(post public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  team_name TEXT;
  tournament_name TEXT;
  author_name TEXT;
BEGIN
  author_name := COALESCE(public.user_display_name(post.author_id), 'TeamTango user');

  IF post.post_kind = 'inquiry' THEN
    IF post.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(team_name, 'your team'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.team_staff staff
      WHERE staff.team_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id,
             'inquiry',
             'Staff inquiry for ' || COALESCE(tournament_name, 'your tournament'),
             left(public.feed_body_plain(post.body), 140),
             post.owner_id,
             jsonb_build_object(
               'post_id', post.id,
               'owner_kind', post.owner_kind,
               'owner_id', post.owner_id,
               'from_kind', post.from_kind,
               'from_id', post.from_id
             )
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = post.owner_id
        AND staff.user_id IS DISTINCT FROM post.author_id;
    END IF;
    RETURN;
  END IF;

  IF post.owner_kind = 'training' THEN
    PERFORM public.notify_training_feed(post, NULL);
    RETURN;
  END IF;

  IF post.owner_kind = 'tournament' THEN
    IF NOT post.is_public THEN
      PERFORM public.notify_tournament_private_post(post, NULL);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = post.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id,
           'feed',
           COALESCE(tournament_name, 'A tournament') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'tournament',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id
      AND (public.is_published_tournament(post.owner_id) OR public.user_belongs_to_tournament(follows.user_id, post.owner_id));
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = post.owner_id;

  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id,
         CASE WHEN post.promotion_status = 'pending' THEN 'promotion_request' ELSE 'feed' END,
         CASE
           WHEN post.promotion_status = 'pending' THEN 'Promotion requested on ' || COALESCE(team_name, 'your team')
           ELSE COALESCE(team_name, 'A team') || ' posted'
         END,
         left(public.feed_body_plain(post.body), 140),
         post.owner_id,
         jsonb_build_object(
           'post_id', post.id,
           'owner_kind', 'team',
           'owner_id', post.owner_id,
           'is_public', post.is_public
         )
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = post.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = post.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = post.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM post.author_id
    AND (
      public.team_feed_role(post.owner_id, members.user_id) = 'staff'
      OR post.is_public
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'guardian'
        AND post.audience_guardians
      )
      OR (
        public.team_feed_role(post.owner_id, members.user_id) = 'player'
        AND post.audience_players
      )
    );

  IF post.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id,
           'feed',
           COALESCE(team_name, 'A team') || ' posted',
           left(public.feed_body_plain(post.body), 140),
           post.owner_id,
           jsonb_build_object(
             'post_id', post.id,
             'owner_kind', 'team',
             'owner_id', post.owner_id,
             'is_public', TRUE
           )
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = post.owner_id
      AND follows.user_id IS DISTINCT FROM post.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, post.owner_id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_feed_reply(reply public.feed_posts)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  root public.feed_posts%ROWTYPE;
  team_name TEXT;
  tournament_name TEXT;
BEGIN
  SELECT * INTO root FROM public.feed_posts WHERE id = reply.parent_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  WHILE root.parent_id IS NOT NULL LOOP
    SELECT * INTO root FROM public.feed_posts WHERE id = root.parent_id;
    IF NOT FOUND THEN
      RETURN;
    END IF;
  END LOOP;

  IF root.post_kind = 'inquiry' THEN
    IF root.owner_kind = 'team' THEN
      SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(team_name, 'your team'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSE
      SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply for ' || COALESCE(tournament_name, 'your tournament'),
             left(reply.body, 140), root.owner_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.owner_kind, 'owner_id', root.owner_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.owner_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;

    IF root.from_kind = 'team' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.team_staff staff
      WHERE staff.team_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    ELSIF root.from_kind = 'tournament' THEN
      INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
      SELECT staff.user_id, 'inquiry',
             'Staff inquiry reply',
             left(reply.body, 140), root.from_id,
             jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', root.from_kind, 'owner_id', root.from_id)
      FROM public.tournament_staff staff
      WHERE staff.tournament_id = root.from_id AND staff.user_id IS DISTINCT FROM reply.author_id;
    END IF;
    RETURN;
  END IF;

  IF root.owner_kind = 'training' THEN
    PERFORM public.notify_training_feed(root, reply);
    RETURN;
  END IF;

  IF root.owner_kind = 'tournament' THEN
    IF NOT root.is_public THEN
      PERFORM public.notify_tournament_private_post(root, reply);
      RETURN;
    END IF;
    SELECT name INTO tournament_name FROM public.tournaments WHERE id = root.owner_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT DISTINCT follows.user_id, 'feed',
           COALESCE(tournament_name, 'A tournament') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'tournament', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'tournament'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id
      AND (public.is_published_tournament(root.owner_id) OR public.user_belongs_to_tournament(follows.user_id, root.owner_id));
    RETURN;
  END IF;

  SELECT name INTO team_name FROM public.teams WHERE id = root.owner_id;
  INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
  SELECT DISTINCT members.user_id, 'feed',
         COALESCE(team_name, 'A team') || ' reply',
         left(reply.body, 140), root.owner_id,
         jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', root.is_public)
  FROM (
    SELECT user_id FROM public.team_staff WHERE team_id = root.owner_id
    UNION
    SELECT user_id FROM public.teams WHERE id = root.owner_id AND user_id IS NOT NULL
    UNION
    SELECT pu.user_id
    FROM public.team_roster tr
    JOIN public.player_users pu ON pu.player_id = tr.player_id
    WHERE tr.team_id = root.owner_id
  ) members
  WHERE members.user_id IS DISTINCT FROM reply.author_id
    AND (
      public.team_feed_role(root.owner_id, members.user_id) = 'staff'
      OR root.is_public
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'guardian' AND root.audience_guardians)
      OR (public.team_feed_role(root.owner_id, members.user_id) = 'player' AND root.audience_players)
    );

  IF root.is_public THEN
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT follows.user_id, 'feed',
           COALESCE(team_name, 'A team') || ' reply',
           left(reply.body, 140), root.owner_id,
           jsonb_build_object('post_id', root.id, 'reply_id', reply.id, 'owner_kind', 'team', 'owner_id', root.owner_id, 'is_public', TRUE)
    FROM public.follows
    WHERE follows.target_kind = 'team'
      AND follows.target_id = root.owner_id
      AND follows.user_id IS DISTINCT FROM reply.author_id
      AND NOT public.user_belongs_to_team(follows.user_id, root.owner_id);
  END IF;
END;
$$;

DROP FUNCTION IF EXISTS public.get_for_you_feed(INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]);
DROP FUNCTION IF EXISTS public.get_for_you_feed();

CREATE OR REPLACE FUNCTION public.get_for_you_feed(
  p_limit INTEGER DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_after_created_at TIMESTAMPTZ DEFAULT NULL,
  p_after_id UUID DEFAULT NULL,
  p_item_ids UUID[] DEFAULT NULL
)
RETURNS TABLE (
  item_kind TEXT,
  item_id UUID,
  owner_kind TEXT,
  owner_id UUID,
  owner_name TEXT,
  author_name TEXT,
  body TEXT,
  created_at TIMESTAMPTZ,
  payload JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to open Feed.';
  END IF;

  RETURN QUERY
  SELECT items.item_kind, items.item_id, items.owner_kind, items.owner_id, items.owner_name,
    items.author_name, items.body, items.created_at, items.payload
  FROM (
    SELECT
      'post'::TEXT AS item_kind,
      post.id AS item_id,
      post.owner_kind::TEXT,
      post.owner_id,
      CASE
        WHEN post.owner_kind = 'team' THEN teams.name
        WHEN post.owner_kind = 'training' THEN trainings.name
        ELSE tournaments.name
      END::TEXT AS owner_name,
      CASE
        WHEN post.team_game_id IS NOT NULL THEN COALESCE(teams.name, 'TeamTango user')
        ELSE COALESCE(public.user_display_name(post.author_id), 'TeamTango user')
      END::TEXT AS author_name,
      post.body::TEXT,
      post.created_at,
      jsonb_build_object(
        'author_role', post.author_role,
        'is_public', post.is_public,
        'team_game_id', post.team_game_id,
        'audience_players', post.audience_players,
        'audience_guardians', post.audience_guardians,
        'audience_staff', post.audience_staff,
        'reaction_up', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'up'),
        'reaction_down', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'down'),
        'reaction_heart', (SELECT COUNT(*) FROM public.feed_reactions r WHERE r.post_id = post.id AND r.emoji = 'heart'),
        'my_reaction_up', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'up'),
        'my_reaction_down', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'down'),
        'my_reaction_heart', EXISTS (SELECT 1 FROM public.feed_reactions r WHERE r.post_id = post.id AND r.user_id = auth.uid() AND r.emoji = 'heart'),
        'reply_count', (SELECT COUNT(*) FROM public.feed_posts reply WHERE reply.parent_id = post.id),
        'author_id', post.author_id,
        'author_avatar_url', public.user_avatar_url(post.author_id),
        'owner_avatar_url', CASE
          WHEN post.owner_kind = 'team' THEN teams.logo_url
          WHEN post.owner_kind = 'training' THEN trainings.logo_url
          ELSE NULL
        END
      ) AS payload
    FROM public.feed_posts post
    LEFT JOIN public.teams ON post.owner_kind = 'team' AND teams.id = post.owner_id
    LEFT JOIN public.tournaments ON post.owner_kind = 'tournament' AND tournaments.id = post.owner_id
    LEFT JOIN public.trainings ON post.owner_kind = 'training' AND trainings.id = post.owner_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = post.owner_kind
     AND follows.target_id = post.owner_id
    WHERE post.post_kind = 'feed'
      AND post.parent_id IS NULL
      AND post.is_public = TRUE
      AND (
        (post.owner_kind = 'tournament' AND public.can_open_tournament(post.owner_id))
        OR (post.owner_kind = 'training' AND public.can_open_training(post.owner_id))
        OR (post.owner_kind = 'team' AND public.team_is_publicly_listed(post.owner_id))
      )

    UNION ALL

    SELECT
      'score'::TEXT,
      games.id,
      'team'::TEXT,
      games.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (COALESCE(games.opponent_name, 'Opponent') || ': ' ||
        COALESCE(games.team_score::TEXT, '-') || '-' || COALESCE(games.opponent_score::TEXT, '-') ||
        COALESCE(' · ' || games.outcome, ''))::TEXT,
      COALESCE(games.updated_at, games.created_at),
      jsonb_build_object(
        'opponent_name', games.opponent_name,
        'team_score', games.team_score,
        'opponent_score', games.opponent_score,
        'outcome', games.outcome,
        'date', games.date,
        'location', games.location
      )
    FROM public.team_games games
    JOIN public.teams ON teams.id = games.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = games.team_id
    WHERE games.event_type = 'game'
      AND (games.outcome IS NOT NULL OR games.team_score IS NOT NULL OR games.opponent_score IS NOT NULL)
      AND public.team_is_publicly_listed(games.team_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.feed_posts outcome_post
        WHERE outcome_post.team_game_id = games.id
          AND outcome_post.parent_id IS NULL
          AND outcome_post.is_public = TRUE
      )

    UNION ALL

    SELECT
      'availability'::TEXT,
      slots.id,
      'team'::TEXT,
      slots.team_id,
      teams.name::TEXT,
      teams.name::TEXT,
      (slots.date::TEXT || ' · ' || CASE WHEN slots.type = 'travel' THEN 'Available to Travel' ELSE 'Available to Host' END)::TEXT,
      slots.created_at,
      jsonb_build_object(
        'date', slots.date,
        'type', slots.type,
        'time', slots.time,
        'all_day', slots.all_day,
        'notes', slots.notes
      )
    FROM public.team_availability slots
    JOIN public.teams ON teams.id = slots.team_id
    JOIN public.follows
      ON follows.user_id = auth.uid()
     AND follows.target_kind = 'team'
     AND follows.target_id = slots.team_id
    WHERE slots.type IN ('available', 'travel')
      AND slots.date >= CURRENT_DATE
      AND public.team_is_publicly_listed(slots.team_id)
  ) items
  WHERE (p_item_ids IS NULL OR items.item_id = ANY (p_item_ids))
    AND (
      p_before_created_at IS NULL
      OR (items.created_at, items.item_id) < (
        p_before_created_at,
        COALESCE(p_before_id, '00000000-0000-0000-0000-000000000000'::uuid)
      )
    )
    AND (
      p_after_created_at IS NULL
      OR (items.created_at, items.item_id) > (
        p_after_created_at,
        COALESCE(p_after_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
      )
    )
  ORDER BY
    CASE WHEN p_after_created_at IS NOT NULL THEN items.created_at END ASC,
    CASE WHEN p_after_created_at IS NOT NULL THEN items.item_id END ASC,
    CASE WHEN p_after_created_at IS NULL THEN items.created_at END DESC,
    CASE WHEN p_after_created_at IS NULL THEN items.item_id END DESC
  LIMIT CASE
    WHEN p_item_ids IS NOT NULL OR p_limit IS NULL THEN NULL
    ELSE GREATEST(1, LEAST(p_limit, 100))
  END;
END;
$$;

REVOKE ALL ON FUNCTION public.get_for_you_feed(INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_for_you_feed(INTEGER, TIMESTAMPTZ, UUID, TIMESTAMPTZ, UUID, UUID[]) TO authenticated;

-- Unread counts the full Feed, not the newest page. Call the paged function
-- with explicit arguments so a leftover no-arg overload cannot make this ambiguous.
CREATE OR REPLACE FUNCTION public.get_feed_unread_counts()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  for_you INTEGER := 0;
  assignments JSONB := '[]'::jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN jsonb_build_object('for_you', 0, 'assignments', '[]'::jsonb);
  END IF;

  SELECT COUNT(*)::INTEGER INTO for_you
  FROM public.get_for_you_feed(NULL, NULL, NULL, NULL, NULL, NULL) items
  WHERE NOT EXISTS (
    SELECT 1 FROM public.feed_reads reads
    WHERE reads.user_id = auth.uid()
      AND reads.item_kind = CASE WHEN items.item_kind = 'post' THEN 'post' ELSE items.item_kind END
      AND reads.item_id = items.item_id
  )
  AND NOT (
    items.item_kind = 'post'
    AND EXISTS (
      SELECT 1 FROM public.feed_posts post
      WHERE post.id = items.item_id AND post.author_id = auth.uid()
    )
  );

  SELECT COALESCE(jsonb_agg(row_to_json(counts)), '[]'::jsonb) INTO assignments
  FROM (
    SELECT
      roles.assignment_kind,
      roles.assignment_id,
      (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE post.post_kind = 'feed'
          AND post.owner_kind = roles.assignment_kind
          AND post.owner_id = roles.assignment_id
          AND public.can_select_feed_post(post.id)
          AND post.author_id IS DISTINCT FROM auth.uid()
          AND NOT EXISTS (
            SELECT 1 FROM public.feed_reads reads
            WHERE reads.user_id = auth.uid()
              AND reads.item_kind = 'post'
              AND reads.item_id = post.id
          )
      ) + (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE post.post_kind = 'inquiry'
          AND public.can_select_feed_post(post.id)
          AND (
            (post.owner_kind = roles.assignment_kind AND post.owner_id = roles.assignment_id)
            OR (post.from_kind = roles.assignment_kind AND post.from_id = roles.assignment_id)
          )
          AND post.author_id IS DISTINCT FROM auth.uid()
          AND NOT EXISTS (
            SELECT 1 FROM public.feed_reads reads
            WHERE reads.user_id = auth.uid()
              AND reads.item_kind = 'inquiry'
              AND reads.item_id = post.id
          )
          AND (
            roles.assignment_kind <> 'tournament'
            OR public.tournament_home_shows_inquiry(roles.assignment_id, post.id)
          )
      ) + (
        SELECT COUNT(*)::INTEGER
        FROM public.feed_posts post
        WHERE roles.assignment_kind = 'team'
          AND public.team_feed_role(roles.assignment_id, auth.uid()) = 'staff'
          AND post.owner_kind = 'team'
          AND post.owner_id = roles.assignment_id
          AND post.promotion_status = 'pending'
      ) AS unread_count
    FROM public.get_my_assignment_roles() roles
  ) counts;

  RETURN jsonb_build_object('for_you', for_you, 'assignments', assignments);
END;
$$;

UPDATE public.feed_posts post
SET body = public.format_outcome_post_body(post.team_game_id),
    updated_at = NOW()
WHERE post.team_game_id IS NOT NULL
  AND post.parent_id IS NULL
  AND post.is_public = TRUE
  AND public.format_outcome_post_body(post.team_game_id) IS NOT NULL;

CREATE OR REPLACE FUNCTION public.create_feed_reply(p_parent_id UUID, post_body TEXT)
RETURNS public.feed_posts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  parent public.feed_posts%ROWTYPE;
  created public.feed_posts%ROWTYPE;
  cleaned TEXT := btrim(COALESCE(post_body, ''));
  role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to reply.';
  END IF;
  IF cleaned = '' THEN
    RAISE EXCEPTION 'Write a reply first.';
  END IF;
  IF public.feed_body_has_team_tag(cleaned) THEN
    RAISE EXCEPTION 'You cannot tag teams in a post.';
  END IF;
  IF length(cleaned) > 2000 THEN
    RAISE EXCEPTION 'Replies can be up to 2000 characters.';
  END IF;

  SELECT * INTO parent FROM public.feed_posts WHERE id = p_parent_id;
  IF NOT FOUND OR NOT public.can_select_feed_post(parent.id) THEN
    RAISE EXCEPTION 'That post is not available.';
  END IF;
  IF parent.multi_team THEN
    RAISE EXCEPTION 'Posts sent to several teams do not take replies. Start a new private post.';
  END IF;

  IF parent.owner_kind = 'team' THEN
    role := COALESCE(public.team_feed_role(parent.owner_id, auth.uid()), 'viewer');
  ELSIF parent.owner_kind = 'tournament' THEN
    role := COALESCE(public.tournament_feed_role(parent.owner_id, auth.uid()), 'viewer');
  ELSIF parent.owner_kind = 'training' THEN
    role := COALESCE(public.training_feed_role(parent.owner_id, auth.uid()), 'viewer');
  ELSE
    role := 'viewer';
  END IF;

  INSERT INTO public.feed_posts (
    owner_kind, owner_id, author_id, author_role, post_kind, body,
    audience_players, audience_guardians, audience_staff, is_public, promotion_status,
    from_kind, from_id, parent_id, training_player_id
  ) VALUES (
    parent.owner_kind, parent.owner_id, auth.uid(), role, parent.post_kind, cleaned,
    parent.audience_players, parent.audience_guardians, parent.audience_staff, parent.is_public, 'none',
    parent.from_kind, parent.from_id, parent.id, parent.training_player_id
  )
  RETURNING * INTO created;

  PERFORM public.notify_feed_reply(created);
  RETURN created;
END;
$$;

-- Training staff can read rostered players and their linked accounts.
CREATE OR REPLACE FUNCTION public.can_view_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_linked_to_player(player_uuid)
    OR public.manages_player(player_uuid)
    OR EXISTS (
      SELECT 1
      FROM public.team_roster teammate
      JOIN public.team_roster mine ON mine.team_id = teammate.team_id
      JOIN public.player_users pu ON pu.player_id = mine.player_id
      WHERE teammate.player_id = player_uuid
        AND pu.user_id = auth.uid()
    )
    OR EXISTS (
      SELECT 1
      FROM public.training_roster roster
      WHERE roster.player_id = player_uuid
        AND public.is_training_staff(roster.training_id)
    )
    OR EXISTS (
      SELECT 1
      FROM public.training_registrations registration
      WHERE registration.player_id = player_uuid
        AND public.is_training_staff(registration.training_id)
    );
$$;

CREATE OR REPLACE FUNCTION public.training_staff_sees_player(player_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.training_roster roster
    WHERE roster.player_id = player_uuid
      AND public.is_training_staff(roster.training_id)
  ) OR EXISTS (
    SELECT 1
    FROM public.training_registrations registration
    WHERE registration.player_id = player_uuid
      AND public.is_training_staff(registration.training_id)
  );
$$;

REVOKE ALL ON FUNCTION public.training_staff_sees_player(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.training_staff_sees_player(UUID) TO authenticated;

DROP POLICY IF EXISTS "Users can view relevant player links" ON public.player_users;
CREATE POLICY "Users can view relevant player links" ON public.player_users
  FOR SELECT USING (
    user_id = auth.uid()
    OR public.is_linked_to_player(player_id)
    OR public.manages_player(player_id)
    OR public.training_staff_sees_player(player_id)
  );

CREATE OR REPLACE FUNCTION public.get_follower_summary(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  summary JSONB;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION 'Sign in to view this follower.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.notifications
    WHERE user_id = auth.uid()
      AND kind = 'follow'
      AND payload ->> 'follower_id' = p_user_id::text
  ) AND NOT EXISTS (
    SELECT 1
    FROM public.follows f
    WHERE f.user_id = p_user_id
      AND f.target_kind = 'team'
      AND f.is_assignment = FALSE
      AND public.is_team_staff(f.target_id)
  ) AND NOT EXISTS (
    SELECT 1
    FROM public.follows f
    WHERE f.user_id = p_user_id
      AND f.target_kind = 'training'
      AND f.is_assignment = FALSE
      AND public.is_training_staff(f.target_id)
  ) THEN
    RAISE EXCEPTION 'You can only view followers of teams or trainings you staff.';
  END IF;

  SELECT jsonb_build_object(
    'display_name', COALESCE(public.user_display_name(p_user_id), 'TeamTango user'),
    'assignments', COALESCE((
      SELECT jsonb_agg(item ORDER BY item ->> 'name')
      FROM (
        SELECT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', ts.role,
          'season', t.season,
          'season_year', t.season_year
        ) AS item
        FROM public.team_staff ts
        JOIN public.teams t ON t.id = ts.team_id
        WHERE ts.user_id = p_user_id

        UNION ALL

        SELECT jsonb_build_object(
          'kind', 'tournament',
          'name', tn.name,
          'role', tns.role,
          'season', NULL,
          'season_year', NULL
        )
        FROM public.tournament_staff tns
        JOIN public.tournaments tn ON tn.id = tns.tournament_id
        WHERE tns.user_id = p_user_id
          AND public.can_open_tournament(tn.id)

        UNION ALL

        SELECT jsonb_build_object(
          'kind', 'training',
          'name', tr.name,
          'role', trs.role,
          'season', NULL,
          'season_year', NULL
        )
        FROM public.training_staff trs
        JOIN public.trainings tr ON tr.id = trs.training_id
        WHERE trs.user_id = p_user_id

        UNION ALL

        SELECT DISTINCT jsonb_build_object(
          'kind', 'team',
          'name', t.name,
          'role', CASE WHEN pu.relationship = 'player' THEN 'player' ELSE 'guardian' END,
          'season', t.season,
          'season_year', t.season_year
        )
        FROM public.player_users pu
        JOIN public.team_roster tr ON tr.player_id = pu.player_id
        JOIN public.teams t ON t.id = tr.team_id
        WHERE pu.user_id = p_user_id
          AND NOT EXISTS (
            SELECT 1 FROM public.team_staff ts
            WHERE ts.team_id = tr.team_id AND ts.user_id = p_user_id
          )
      ) assignments
    ), '[]'::jsonb)
  )
  INTO summary;

  RETURN summary;
END;
$$;

-- ---------------------------------------------------------------------------
-- Training checkout
-- Direct charges on the head trainer's connected Stripe account.
-- Safe to re-run. Existing signup rows stay unpaid until a card payment lands.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.training_event_needs_payment(p_cost NUMERIC)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT p_cost IS NOT NULL AND p_cost > 0;
$$;

CREATE OR REPLACE FUNCTION public.ensure_training_pay_token(p_registration_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  registration public.training_registrations%ROWTYPE;
  event_row public.training_events%ROWTYPE;
  token TEXT;
BEGIN
  SELECT * INTO registration FROM public.training_registrations WHERE id = p_registration_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Signup not found.';
  END IF;
  IF NOT public.is_training_staff(registration.training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users pu
       WHERE pu.player_id = registration.player_id AND pu.user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;
  SELECT * INTO event_row FROM public.training_events WHERE id = registration.event_id;
  IF registration.status <> 'registered' OR NOT public.training_event_needs_payment(event_row.cost) THEN
    RETURN NULL;
  END IF;
  IF registration.pay_token IS NOT NULL THEN
    RETURN registration.pay_token;
  END IF;
  token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  UPDATE public.training_registrations
  SET pay_token = token,
      updated_at = NOW()
  WHERE id = registration.id
    AND pay_token IS NULL;
  SELECT pay_token INTO token FROM public.training_registrations WHERE id = registration.id;
  RETURN token;
END;
$$;

-- Prefer a training's own connected account so an already-connected training
-- keeps charging that same Stripe account. Otherwise use a head trainer's
-- profile account.
CREATE OR REPLACE FUNCTION public.training_connected_stripe_account(p_training_id UUID)
RETURNS TABLE (
  stripe_account_id TEXT,
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT account.stripe_account_id, account.charges_enabled, account.details_submitted
  FROM public.training_stripe_accounts account
  WHERE account.training_id = p_training_id;

  IF FOUND THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT user_account.stripe_account_id, user_account.charges_enabled, user_account.details_submitted
  FROM public.training_staff staff
  JOIN public.user_stripe_accounts user_account
    ON user_account.user_id = staff.user_id
  WHERE staff.training_id = p_training_id
    AND staff.role = 'head_trainer'
  ORDER BY user_account.charges_enabled DESC, staff.created_at, staff.user_id
  LIMIT 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_training_checkout_status(p_training_id UUID)
RETURNS TABLE (
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN,
  connected BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view checkout.';
  END IF;
  RETURN QUERY
  SELECT
    COALESCE(account.charges_enabled, FALSE),
    COALESCE(account.details_submitted, FALSE),
    account.stripe_account_id IS NOT NULL
  FROM (SELECT 1) requested
  LEFT JOIN LATERAL public.training_connected_stripe_account(p_training_id) account ON TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_training_pay_offer(p_token TEXT)
RETURNS TABLE (
  registration_id UUID,
  training_id UUID,
  event_id UUID,
  player_id UUID,
  training_name TEXT,
  player_name TEXT,
  event_date DATE,
  event_time TIME,
  location TEXT,
  cost NUMERIC,
  amount_cents INTEGER,
  status TEXT,
  payment_status TEXT,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  registration public.training_registrations%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO registration
  FROM public.training_registrations
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.is_training_staff(registration.training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users pu
       WHERE pu.player_id = registration.player_id AND pu.user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    registration.id,
    registration.training_id,
    registration.event_id,
    registration.player_id,
    training.name::TEXT,
    btrim(COALESCE(player.first_name, '') || ' ' || COALESCE(player.last_name, '')),
    event.event_date,
    event.event_time,
    event.location::TEXT,
    event.cost,
    COALESCE(registration.amount_cents, CASE WHEN event.cost IS NOT NULL THEN ROUND(event.cost * 100)::INTEGER ELSE NULL END),
    registration.status::TEXT,
    registration.payment_status,
    COALESCE(account.charges_enabled, FALSE)
  FROM public.trainings training
  JOIN public.training_events event ON event.id = registration.event_id
  JOIN public.players player ON player.id = registration.player_id
  LEFT JOIN LATERAL public.training_connected_stripe_account(registration.training_id) account ON TRUE
  WHERE training.id = registration.training_id;
END;
$$;

ALTER TABLE public.training_stripe_accounts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Training staff can view stripe account status" ON public.training_stripe_accounts;
CREATE POLICY "Training staff can view stripe account status" ON public.training_stripe_accounts
  FOR SELECT TO authenticated USING (public.is_training_staff(training_id));

GRANT SELECT ON public.training_stripe_accounts TO authenticated;

ALTER TABLE public.user_stripe_accounts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own stripe account status" ON public.user_stripe_accounts;
CREATE POLICY "Users can view their own stripe account status" ON public.user_stripe_accounts
  FOR SELECT TO authenticated USING (user_id = auth.uid());

GRANT SELECT ON public.user_stripe_accounts TO authenticated;
REVOKE ALL ON FUNCTION public.training_connected_stripe_account(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_training_pay_token(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_training_checkout_status(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_training_pay_offer(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_training_pay_token(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training_checkout_status(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training_pay_offer(TEXT) TO authenticated;

-- Team director. Same team permissions as a manager. Payment setup stays later.
DO $$
DECLARE
  constraint_name TEXT;
BEGIN
  FOR constraint_name IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'team_staff'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%role%'
  LOOP
    EXECUTE format('ALTER TABLE public.team_staff DROP CONSTRAINT %I', constraint_name);
  END LOOP;
END $$;
ALTER TABLE public.team_staff
  ADD CONSTRAINT team_staff_role_check CHECK (role IN ('director', 'manager', 'coach'));

ALTER TABLE public.staff_invites DROP CONSTRAINT IF EXISTS staff_invite_target;
ALTER TABLE public.staff_invites
  ADD CONSTRAINT staff_invite_target CHECK (
    (team_id IS NOT NULL AND tournament_id IS NULL AND training_id IS NULL AND role IN ('director', 'manager', 'coach'))
    OR (tournament_id IS NOT NULL AND team_id IS NULL AND training_id IS NULL AND role IN ('director', 'staff'))
    OR (training_id IS NOT NULL AND team_id IS NULL AND tournament_id IS NULL AND role IN ('head_trainer', 'trainer'))
  );

-- Existing teams: the current manager becomes director.
-- Prefer the team owner. Leave any other managers as managers.
UPDATE public.team_staff ts
SET role = 'director'
FROM public.teams t
WHERE ts.team_id = t.id
  AND ts.user_id = t.user_id
  AND ts.role = 'manager'
  AND NOT EXISTS (
    SELECT 1 FROM public.team_staff existing
    WHERE existing.team_id = t.id AND existing.role = 'director'
  );

UPDATE public.team_staff ts
SET role = 'director'
WHERE ts.id IN (
  SELECT chosen.id
  FROM (
    SELECT DISTINCT ON (staff.team_id) staff.id
    FROM public.team_staff staff
    WHERE staff.role = 'manager'
      AND NOT EXISTS (
        SELECT 1 FROM public.team_staff existing
        WHERE existing.team_id = staff.team_id AND existing.role = 'director'
      )
    ORDER BY staff.team_id, staff.created_at, staff.id
  ) chosen
);

INSERT INTO public.team_staff (team_id, user_id, role)
SELECT t.id, t.user_id, 'director'
FROM public.teams t
WHERE t.user_id IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.team_staff ts
    WHERE ts.team_id = t.id AND ts.user_id = t.user_id
  )
ON CONFLICT (team_id, user_id) DO NOTHING;

-- Copy each already-connected training account onto its head trainer's profile
-- when that person does not already have a profile account. Leave every
-- training_stripe_accounts row in place so existing charges stay on the same
-- connected account.
INSERT INTO public.user_stripe_accounts (
  user_id, stripe_account_id, charges_enabled, details_submitted, updated_at
)
SELECT chosen.user_id, chosen.stripe_account_id, chosen.charges_enabled, chosen.details_submitted, chosen.updated_at
FROM (
  SELECT DISTINCT ON (staff.user_id)
    staff.user_id,
    account.stripe_account_id,
    account.charges_enabled,
    account.details_submitted,
    account.updated_at
  FROM public.training_stripe_accounts account
  JOIN public.training_staff staff
    ON staff.training_id = account.training_id
   AND staff.role = 'head_trainer'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.user_stripe_accounts existing_user
    WHERE existing_user.user_id = staff.user_id
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.user_stripe_accounts existing_account
      WHERE existing_account.stripe_account_id = account.stripe_account_id
    )
  ORDER BY staff.user_id, account.charges_enabled DESC, account.updated_at DESC, account.training_id
) chosen
ON CONFLICT DO NOTHING;


-- ---------------------------------------------------------------------------
-- Team and tournament payments
-- A team director sets a private dollar amount due per roster player. The
-- amount is not stored on the public team row. Tournaments store a deposit,
-- the full amount, and the date the rest is due. Checkout uses the director's
-- profile Stripe account. Safe to re-run.
-- ---------------------------------------------------------------------------

ALTER TABLE public.tournaments
  ADD COLUMN IF NOT EXISTS deposit_amount NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS full_amount NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS balance_due_date DATE;

CREATE OR REPLACE FUNCTION public.is_team_director(team_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.team_staff
    WHERE team_id = team_uuid
      AND user_id = auth.uid()
      AND role = 'director'
  ) OR EXISTS (
    SELECT 1 FROM public.teams
    WHERE id = team_uuid
      AND user_id = auth.uid()
      AND NOT EXISTS (
        SELECT 1 FROM public.team_staff
        WHERE team_id = team_uuid AND role = 'director'
      )
  );
$$;

CREATE TABLE IF NOT EXISTS public.team_dues (
  team_id UUID PRIMARY KEY REFERENCES public.teams(id) ON DELETE CASCADE,
  amount_due NUMERIC(10, 2),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.team_player_payments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  player_id UUID REFERENCES public.players(id) ON DELETE CASCADE NOT NULL,
  payment_status TEXT NOT NULL DEFAULT 'unpaid' CHECK (payment_status IN ('unpaid', 'paid', 'refunded')),
  amount_cents INTEGER,
  stripe_checkout_session_id TEXT,
  stripe_payment_intent_id TEXT,
  stripe_refund_id TEXT,
  pay_token TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (team_id, player_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_team_player_payments_pay_token
  ON public.team_player_payments (pay_token)
  WHERE pay_token IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_team_player_payments_team
  ON public.team_player_payments (team_id);

CREATE TABLE IF NOT EXISTS public.tournament_payments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  registration_id UUID REFERENCES public.tournament_registrations(id) ON DELETE CASCADE NOT NULL,
  payment_kind VARCHAR(20) NOT NULL CHECK (payment_kind IN ('deposit', 'balance', 'full')),
  amount_cents INTEGER NOT NULL CHECK (amount_cents >= 0),
  payment_status TEXT NOT NULL DEFAULT 'unpaid' CHECK (payment_status IN ('unpaid', 'paid', 'refunded')),
  stripe_checkout_session_id TEXT,
  stripe_payment_intent_id TEXT,
  stripe_refund_id TEXT,
  pay_token TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (registration_id, payment_kind)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_tournament_payments_pay_token
  ON public.tournament_payments (pay_token)
  WHERE pay_token IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_tournament_payments_tournament
  ON public.tournament_payments (tournament_id, team_id);

CREATE OR REPLACE FUNCTION public.payment_amount_cents(p_amount NUMERIC)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_amount IS NULL OR p_amount <= 0 THEN 0
    ELSE ROUND(p_amount * 100)::INTEGER
  END;
$$;

CREATE OR REPLACE FUNCTION public.can_view_team_dues(p_team_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_team_staff(p_team_id) OR EXISTS (
    SELECT 1
    FROM public.team_roster roster
    JOIN public.player_users link ON link.player_id = roster.player_id
    WHERE roster.team_id = p_team_id
      AND link.user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.can_pay_team_player(p_team_id UUID, p_player_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_team_staff(p_team_id) OR EXISTS (
    SELECT 1
    FROM public.team_roster roster
    JOIN public.player_users link ON link.player_id = roster.player_id
    WHERE roster.team_id = p_team_id
      AND roster.player_id = p_player_id
      AND link.user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.sync_team_player_payments(p_team_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  dues public.team_dues%ROWTYPE;
  roster_row public.team_roster%ROWTYPE;
  cents INTEGER;
BEGIN
  SELECT * INTO dues FROM public.team_dues WHERE team_id = p_team_id;
  cents := public.payment_amount_cents(dues.amount_due);
  IF cents <= 0 THEN
    RETURN;
  END IF;

  FOR roster_row IN
    SELECT * FROM public.team_roster WHERE team_id = p_team_id
  LOOP
    INSERT INTO public.team_player_payments (
      team_id, player_id, payment_status, amount_cents, pay_token
    ) VALUES (
      p_team_id,
      roster_row.player_id,
      'unpaid',
      cents,
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
    )
    ON CONFLICT (team_id, player_id) DO UPDATE
      SET amount_cents = CASE
            WHEN public.team_player_payments.payment_status = 'paid' THEN public.team_player_payments.amount_cents
            ELSE EXCLUDED.amount_cents
          END,
          payment_status = CASE
            WHEN public.team_player_payments.payment_status = 'paid' THEN 'paid'
            ELSE 'unpaid'
          END,
          pay_token = COALESCE(public.team_player_payments.pay_token, EXCLUDED.pay_token),
          updated_at = NOW();
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.team_roster_sync_payments()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.sync_team_player_payments(OLD.team_id);
    RETURN OLD;
  END IF;
  PERFORM public.sync_team_player_payments(NEW.team_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS team_roster_sync_payments ON public.team_roster;
CREATE TRIGGER team_roster_sync_payments
AFTER INSERT OR DELETE ON public.team_roster
FOR EACH ROW
EXECUTE FUNCTION public.team_roster_sync_payments();

CREATE OR REPLACE FUNCTION public.save_team_dues(p_team_id UUID, p_amount NUMERIC)
RETURNS public.team_dues
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.team_dues%ROWTYPE;
  next_amount NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team dues.';
  END IF;
  IF NOT public.is_team_director(p_team_id) THEN
    RAISE EXCEPTION 'Only a team director can set the amount due.';
  END IF;
  next_amount := CASE WHEN p_amount IS NULL OR p_amount <= 0 THEN NULL ELSE ROUND(p_amount, 2) END;
  INSERT INTO public.team_dues (team_id, amount_due, updated_at)
  VALUES (p_team_id, next_amount, NOW())
  ON CONFLICT (team_id) DO UPDATE
    SET amount_due = EXCLUDED.amount_due, updated_at = NOW()
  RETURNING * INTO saved;
  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_team_dues(p_team_id UUID)
RETURNS TABLE (team_id UUID, amount_due NUMERIC)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view team dues.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view that team amount.';
  END IF;
  RETURN QUERY
  SELECT p_team_id, dues.amount_due
  FROM (SELECT 1) requested
  LEFT JOIN public.team_dues dues ON dues.team_id = p_team_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.protect_tournament_payment_setup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF (
    NEW.deposit_amount IS DISTINCT FROM OLD.deposit_amount
    OR NEW.full_amount IS DISTINCT FROM OLD.full_amount
    OR NEW.balance_due_date IS DISTINCT FROM OLD.balance_due_date
  ) AND auth.uid() IS NOT NULL AND NOT public.is_tournament_director(NEW.id) THEN
    RAISE EXCEPTION 'Only a tournament director can change payment setup.';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournaments_protect_payment_setup ON public.tournaments;
CREATE TRIGGER tournaments_protect_payment_setup
BEFORE UPDATE ON public.tournaments
FOR EACH ROW
EXECUTE FUNCTION public.protect_tournament_payment_setup();

CREATE OR REPLACE FUNCTION public.protect_tournament_payment_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF (
    NEW.deposit_amount IS NOT NULL
    OR NEW.full_amount IS NOT NULL
    OR NEW.balance_due_date IS NOT NULL
  ) AND auth.uid() IS NOT NULL AND auth.uid() IS DISTINCT FROM NEW.user_id
     AND NOT public.is_tournament_director(NEW.id) THEN
    RAISE EXCEPTION 'Only a tournament director can set payment amounts.';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tournaments_protect_payment_insert ON public.tournaments;
CREATE TRIGGER tournaments_protect_payment_insert
BEFORE INSERT ON public.tournaments
FOR EACH ROW
EXECUTE FUNCTION public.protect_tournament_payment_insert();

CREATE OR REPLACE FUNCTION public.save_tournament_payment_setup(
  p_tournament_id UUID,
  p_deposit_amount NUMERIC,
  p_full_amount NUMERIC,
  p_balance_due_date DATE
)
RETURNS public.tournaments
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournaments%ROWTYPE;
  next_deposit NUMERIC;
  next_full NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set tournament payments.';
  END IF;
  IF NOT public.is_tournament_director(p_tournament_id) THEN
    RAISE EXCEPTION 'Only a tournament director can set payment amounts.';
  END IF;
  SELECT * INTO saved FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND OR saved.event_kind <> 'tournament' THEN
    RAISE EXCEPTION 'Tournament not found.';
  END IF;

  next_deposit := CASE WHEN p_deposit_amount IS NULL OR p_deposit_amount <= 0 THEN NULL ELSE ROUND(p_deposit_amount, 2) END;
  next_full := CASE WHEN p_full_amount IS NULL OR p_full_amount <= 0 THEN NULL ELSE ROUND(p_full_amount, 2) END;

  IF next_deposit IS NOT NULL AND next_full IS NULL THEN
    RAISE EXCEPTION 'Enter the full amount when a deposit is set.';
  END IF;
  IF next_deposit IS NOT NULL AND next_full IS NOT NULL AND next_deposit > next_full THEN
    RAISE EXCEPTION 'The deposit cannot be more than the full amount.';
  END IF;
  IF next_full IS NOT NULL AND (next_deposit IS NULL OR next_deposit < next_full) AND p_balance_due_date IS NULL THEN
    RAISE EXCEPTION 'Enter the date the full amount is due.';
  END IF;

  UPDATE public.tournaments
  SET deposit_amount = next_deposit,
      full_amount = next_full,
      balance_due_date = CASE WHEN next_full IS NULL THEN NULL ELSE p_balance_due_date END,
      updated_at = NOW()
  WHERE id = p_tournament_id
  RETURNING * INTO saved;

  PERFORM public.sync_tournament_payment_rows(p_tournament_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_tournament_payment_rows(p_tournament_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  registration public.tournament_registrations%ROWTYPE;
  deposit_cents INTEGER;
  full_cents INTEGER;
  balance_cents INTEGER;
BEGIN
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  deposit_cents := public.payment_amount_cents(event_row.deposit_amount);
  full_cents := public.payment_amount_cents(event_row.full_amount);
  IF full_cents <= 0 THEN
    RETURN;
  END IF;
  IF deposit_cents > full_cents THEN
    deposit_cents := full_cents;
  END IF;
  balance_cents := full_cents - deposit_cents;

  FOR registration IN
    SELECT * FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND status = 'registered'
  LOOP
    IF deposit_cents > 0 AND balance_cents > 0 THEN
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'deposit', deposit_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        updated_at = NOW();

      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'balance', balance_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        updated_at = NOW();
    ELSIF deposit_cents > 0 THEN
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'deposit', deposit_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        updated_at = NOW();
    ELSE
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'full', full_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        updated_at = NOW();
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_team_player_pay_token(p_payment_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.team_player_payments%ROWTYPE;
  dues public.team_dues%ROWTYPE;
  token TEXT;
BEGIN
  SELECT * INTO payment FROM public.team_player_payments WHERE id = p_payment_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment not found.';
  END IF;
  IF NOT public.can_pay_team_player(payment.team_id, payment.player_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = payment.team_id AND player_id = payment.player_id
  ) THEN
    RETURN NULL;
  END IF;
  SELECT * INTO dues FROM public.team_dues WHERE team_id = payment.team_id;
  IF public.payment_amount_cents(dues.amount_due) <= 0 AND COALESCE(payment.amount_cents, 0) <= 0 THEN
    RETURN NULL;
  END IF;
  IF payment.pay_token IS NOT NULL THEN
    RETURN payment.pay_token;
  END IF;
  token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  UPDATE public.team_player_payments
  SET pay_token = token,
      amount_cents = COALESCE(amount_cents, public.payment_amount_cents(dues.amount_due)),
      updated_at = NOW()
  WHERE id = payment.id AND pay_token IS NULL;
  SELECT pay_token INTO token FROM public.team_player_payments WHERE id = payment.id;
  RETURN token;
END;
$$;

CREATE OR REPLACE FUNCTION public.team_connected_stripe_account(p_team_id UUID)
RETURNS TABLE (
  stripe_account_id TEXT,
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT user_account.stripe_account_id, user_account.charges_enabled, user_account.details_submitted
  FROM public.team_staff staff
  JOIN public.user_stripe_accounts user_account
    ON user_account.user_id = staff.user_id
  WHERE staff.team_id = p_team_id
    AND staff.role = 'director'
  ORDER BY user_account.charges_enabled DESC, staff.created_at, staff.user_id
  LIMIT 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.tournament_connected_stripe_account(p_tournament_id UUID)
RETURNS TABLE (
  stripe_account_id TEXT,
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT user_account.stripe_account_id, user_account.charges_enabled, user_account.details_submitted
  FROM public.tournament_staff staff
  JOIN public.user_stripe_accounts user_account
    ON user_account.user_id = staff.user_id
  WHERE staff.tournament_id = p_tournament_id
    AND staff.role = 'director'
  ORDER BY user_account.charges_enabled DESC, staff.created_at, staff.user_id
  LIMIT 1;

  IF FOUND THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT user_account.stripe_account_id, user_account.charges_enabled, user_account.details_submitted
  FROM public.tournaments tournament
  JOIN public.user_stripe_accounts user_account
    ON user_account.user_id = tournament.user_id
  WHERE tournament.id = p_tournament_id
  LIMIT 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_team_checkout_status(p_team_id UUID)
RETURNS TABLE (
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN,
  connected BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view checkout.';
  END IF;
  RETURN QUERY
  SELECT
    COALESCE(account.charges_enabled, FALSE),
    COALESCE(account.details_submitted, FALSE),
    account.stripe_account_id IS NOT NULL
  FROM (SELECT 1) requested
  LEFT JOIN LATERAL public.team_connected_stripe_account(p_team_id) account ON TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_tournament_checkout_status(p_tournament_id UUID)
RETURNS TABLE (
  charges_enabled BOOLEAN,
  details_submitted BOOLEAN,
  connected BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view checkout.';
  END IF;
  RETURN QUERY
  SELECT
    COALESCE(account.charges_enabled, FALSE),
    COALESCE(account.details_submitted, FALSE),
    account.stripe_account_id IS NOT NULL
  FROM (SELECT 1) requested
  LEFT JOIN LATERAL public.tournament_connected_stripe_account(p_tournament_id) account ON TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.can_view_tournament_team(p_tournament_id UUID, p_team_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_tournament_staff(p_tournament_id)
    OR public.is_team_staff(p_team_id);
$$;

CREATE OR REPLACE FUNCTION public.can_open_tournament_payments(p_tournament_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_tournament_staff(p_tournament_id)
    OR EXISTS (
      SELECT 1
      FROM public.tournament_registrations registration
      WHERE registration.tournament_id = p_tournament_id
        AND registration.status = 'registered'
        AND public.is_team_staff(registration.team_id)
    );
$$;

CREATE OR REPLACE FUNCTION public.can_pay_tournament_team(p_tournament_id UUID, p_team_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p_tournament_id IS NOT NULL
    AND public.is_team_manager(p_team_id);
$$;

DROP FUNCTION IF EXISTS public.get_team_player_pay_offer(TEXT);

CREATE OR REPLACE FUNCTION public.get_team_player_pay_offer(p_token TEXT)
RETURNS TABLE (
  payment_id UUID,
  team_id UUID,
  player_id UUID,
  team_name TEXT,
  player_name TEXT,
  amount_due NUMERIC,
  amount_cents INTEGER,
  payment_status TEXT,
  on_roster BOOLEAN,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.team_player_payments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO payment
  FROM public.team_player_payments
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.can_pay_team_player(payment.team_id, payment.player_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    team.name::TEXT,
    btrim(COALESCE(player.first_name, '') || ' ' || COALESCE(player.last_name, '')),
    dues.amount_due,
    COALESCE(payment.amount_cents, public.payment_amount_cents(dues.amount_due)),
    payment.payment_status,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    COALESCE(account.charges_enabled, FALSE)
  FROM public.teams team
  JOIN public.players player ON player.id = payment.player_id
  LEFT JOIN public.team_dues dues ON dues.team_id = payment.team_id
  LEFT JOIN LATERAL public.team_connected_stripe_account(payment.team_id) account ON TRUE
  WHERE team.id = payment.team_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_tournament_pay_token(p_payment_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.tournament_payments%ROWTYPE;
  registration public.tournament_registrations%ROWTYPE;
  token TEXT;
BEGIN
  SELECT * INTO payment FROM public.tournament_payments WHERE id = p_payment_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment not found.';
  END IF;
  SELECT * INTO registration FROM public.tournament_registrations WHERE id = payment.registration_id;
  IF NOT FOUND OR registration.status <> 'registered' THEN
    RETURN NULL;
  END IF;
  IF NOT public.can_view_tournament_team(payment.tournament_id, payment.team_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;
  IF payment.pay_token IS NOT NULL THEN
    RETURN payment.pay_token;
  END IF;
  token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  UPDATE public.tournament_payments
  SET pay_token = token, updated_at = NOW()
  WHERE id = payment.id AND pay_token IS NULL;
  SELECT pay_token INTO token FROM public.tournament_payments WHERE id = payment.id;
  RETURN token;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_tournament_pay_offer(p_token TEXT)
RETURNS TABLE (
  payment_id UUID,
  registration_id UUID,
  tournament_id UUID,
  team_id UUID,
  tournament_name TEXT,
  team_name TEXT,
  payment_kind TEXT,
  amount_cents INTEGER,
  deposit_amount NUMERIC,
  full_amount NUMERIC,
  balance_due_date DATE,
  registration_status TEXT,
  payment_status TEXT,
  deposit_paid BOOLEAN,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.tournament_payments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO payment
  FROM public.tournament_payments
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.can_view_tournament_team(payment.tournament_id, payment.team_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    payment.id,
    payment.registration_id,
    payment.tournament_id,
    payment.team_id,
    tournament.name::TEXT,
    team.name::TEXT,
    payment.payment_kind::TEXT,
    payment.amount_cents,
    tournament.deposit_amount,
    tournament.full_amount,
    tournament.balance_due_date,
    registration.status::TEXT,
    payment.payment_status,
    EXISTS (
      SELECT 1 FROM public.tournament_payments deposit
      WHERE deposit.registration_id = payment.registration_id
        AND deposit.payment_kind = 'deposit'
        AND deposit.payment_status = 'paid'
    ) OR payment.payment_kind <> 'balance',
    COALESCE(account.charges_enabled, FALSE)
  FROM public.tournaments tournament
  JOIN public.teams team ON team.id = payment.team_id
  JOIN public.tournament_registrations registration ON registration.id = payment.registration_id
  LEFT JOIN LATERAL public.tournament_connected_stripe_account(payment.tournament_id) account ON TRUE
  WHERE tournament.id = payment.tournament_id;
END;
$$;

DROP FUNCTION IF EXISTS public.list_team_player_payments(UUID);

CREATE OR REPLACE FUNCTION public.list_team_player_payments(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  team_id UUID,
  player_id UUID,
  payment_status TEXT,
  amount_cents INTEGER,
  amount_due NUMERIC,
  pay_token TEXT,
  player_first_name TEXT,
  player_last_name TEXT,
  on_roster BOOLEAN,
  updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view those payments.';
  END IF;
  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    payment.payment_status,
    payment.amount_cents,
    dues.amount_due,
    CASE WHEN public.can_pay_team_player(payment.team_id, payment.player_id) THEN payment.pay_token ELSE NULL END,
    player.first_name::TEXT,
    player.last_name::TEXT,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    payment.updated_at
  FROM public.team_player_payments payment
  JOIN public.players player ON player.id = payment.player_id
  LEFT JOIN public.team_dues dues ON dues.team_id = payment.team_id
  WHERE payment.team_id = p_team_id
    AND (
      public.is_team_staff(p_team_id)
      OR public.can_pay_team_player(payment.team_id, payment.player_id)
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_tournament_payments(p_tournament_id UUID, p_team_id UUID DEFAULT NULL)
RETURNS SETOF public.tournament_payments
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  PERFORM public.sync_tournament_payment_rows(p_tournament_id);
  RETURN QUERY
  SELECT payment.*
  FROM public.tournament_payments payment
  WHERE payment.tournament_id = p_tournament_id
    AND (p_team_id IS NULL OR payment.team_id = p_team_id)
    AND (
      public.is_tournament_staff(p_tournament_id)
      OR public.can_view_tournament_team(payment.tournament_id, payment.team_id)
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.register_tournament_team(
  p_tournament_id UUID,
  p_team_id UUID,
  p_age_group TEXT
)
RETURNS public.tournament_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  team_row public.teams%ROWTYPE;
  saved public.tournament_registrations%ROWTYPE;
  age_text TEXT := btrim(COALESCE(p_age_group, ''));
  was_registered BOOLEAN := FALSE;
BEGIN
  IF NOT public.is_tournament_staff(p_tournament_id) THEN
    RAISE EXCEPTION 'Only tournament staff can register a team.';
  END IF;
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND OR event_row.event_kind <> 'tournament' THEN
    RAISE EXCEPTION 'Teams register for a tournament.';
  END IF;
  IF age_text = '' THEN
    RAISE EXCEPTION 'Choose an age group.';
  END IF;
  SELECT * INTO team_row FROM public.teams WHERE id = p_team_id AND active = TRUE AND listing_status = 'official';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Choose an official team.';
  END IF;
  IF event_row.sport_id IS NOT NULL AND team_row.sport_id IS DISTINCT FROM event_row.sport_id THEN
    RAISE EXCEPTION 'That team plays a different sport.';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered'
  ) INTO was_registered;

  INSERT INTO public.tournament_registrations (tournament_id, team_id, age_group, division_id, status, updated_at)
  VALUES (p_tournament_id, p_team_id, age_text, NULL, 'registered', NOW())
  ON CONFLICT (tournament_id, team_id) DO UPDATE
    SET age_group = EXCLUDED.age_group,
        division_id = CASE
          WHEN public.tournament_registrations.status = 'withdrawn' THEN NULL
          ELSE public.tournament_registrations.division_id
        END,
        status = 'registered',
        updated_at = NOW()
  RETURNING * INTO saved;

  PERFORM public.follow_registered_tournament_team(p_tournament_id, p_team_id);
  PERFORM public.sync_tournament_payment_rows(p_tournament_id);

  IF NOT was_registered THEN
    INSERT INTO public.feed_posts (
      owner_kind, owner_id, author_id, author_role, post_kind, body,
      audience_players, audience_guardians, audience_staff, is_public, promotion_status
    ) VALUES (
      'tournament', p_tournament_id, auth.uid(), 'staff', 'feed',
      public.feed_team_tag(team_row.id, team_row.name) || ' is registered for ' || age_text || '.'
        || E'\n[View tournament](/tournaments/' || p_tournament_id::TEXT || ')',
      FALSE, FALSE, TRUE, TRUE, 'approved'
    );
  END IF;

  RETURN saved;
END;
$$;

ALTER TABLE public.team_dues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_player_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_payments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Team dues viewers can see amount" ON public.team_dues;
CREATE POLICY "Team dues viewers can see amount" ON public.team_dues
  FOR SELECT TO authenticated USING (public.can_view_team_dues(team_id));

DROP POLICY IF EXISTS "Team payment viewers can see player payments" ON public.team_player_payments;
CREATE POLICY "Team payment viewers can see player payments" ON public.team_player_payments
  FOR SELECT TO authenticated USING (
    public.is_team_staff(team_id)
    OR public.can_pay_team_player(team_id, player_id)
  );

DROP POLICY IF EXISTS "Tournament payment viewers can see payments" ON public.tournament_payments;
CREATE POLICY "Tournament payment viewers can see payments" ON public.tournament_payments
  FOR SELECT TO authenticated USING (
    public.is_tournament_staff(tournament_id)
    OR public.can_view_tournament_team(tournament_id, team_id)
  );

GRANT SELECT ON public.team_dues TO authenticated;
GRANT SELECT ON public.team_player_payments TO authenticated;
GRANT SELECT ON public.tournament_payments TO authenticated;

REVOKE ALL ON FUNCTION public.is_team_director(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_team_dues(UUID, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_dues(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_team_player_payments(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.save_tournament_payment_setup(UUID, NUMERIC, NUMERIC, DATE) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_tournament_payment_rows(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_team_player_pay_token(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.ensure_tournament_pay_token(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_checkout_status(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_tournament_checkout_status(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_player_pay_offer(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_tournament_pay_offer(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_team_player_payments(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_tournament_payments(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.team_connected_stripe_account(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tournament_connected_stripe_account(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.can_view_team_dues(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_pay_team_player(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_view_tournament_team(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_open_tournament_payments(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_pay_tournament_team(UUID, UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_team_director(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_team_dues(UUID, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_dues(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_tournament_payment_setup(UUID, NUMERIC, NUMERIC, DATE) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_team_player_pay_token(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_tournament_pay_token(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_checkout_status(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_checkout_status(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_player_pay_offer(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_pay_offer(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_team_player_payments(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_tournament_payments(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_team_dues(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_pay_team_player(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_tournament_team(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_open_tournament_payments(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_pay_tournament_team(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_tournament_director(UUID) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- ---------------------------------------------------------------------------
-- Team payment items and per-player amount overrides
-- A director adds named charge items after the team exists. Each roster player
-- owes the item's usual amount unless the director sets a different amount,
-- including zero. Tournament directors and head trainers can override one
-- team or player the same way. A zero amount stays unpaid and is not checked
-- out. Safe to re-run.
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.team_payment_items (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  name TEXT NOT NULL,
  usual_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_team_payment_items_team
  ON public.team_payment_items (team_id);

ALTER TABLE public.team_player_payments
  ADD COLUMN IF NOT EXISTS item_id UUID REFERENCES public.team_payment_items(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS amount_override NUMERIC(10, 2);

INSERT INTO public.team_payment_items (team_id, name, usual_amount)
SELECT dues.team_id, 'Team dues', dues.amount_due
FROM public.team_dues dues
WHERE dues.amount_due IS NOT NULL
  AND dues.amount_due > 0
  AND NOT EXISTS (
    SELECT 1 FROM public.team_payment_items item
    WHERE item.team_id = dues.team_id AND item.name = 'Team dues'
  );

UPDATE public.team_player_payments payment
SET item_id = item.id
FROM public.team_payment_items item
WHERE payment.item_id IS NULL
  AND item.team_id = payment.team_id
  AND item.name = 'Team dues';

DELETE FROM public.team_player_payments WHERE item_id IS NULL;

ALTER TABLE public.team_player_payments
  DROP CONSTRAINT IF EXISTS team_player_payments_team_id_player_id_key;

ALTER TABLE public.team_player_payments
  ALTER COLUMN item_id SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_team_player_payments_item_player
  ON public.team_player_payments (item_id, player_id);

CREATE TABLE IF NOT EXISTS public.tournament_team_amounts (
  tournament_id UUID REFERENCES public.tournaments(id) ON DELETE CASCADE NOT NULL,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  deposit_amount NUMERIC(10, 2),
  full_amount NUMERIC(10, 2),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (tournament_id, team_id)
);

ALTER TABLE public.training_registrations
  ADD COLUMN IF NOT EXISTS amount_override_cents INTEGER;

CREATE OR REPLACE FUNCTION public.sync_team_player_payments(p_team_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  item_row public.team_payment_items%ROWTYPE;
  roster_row public.team_roster%ROWTYPE;
  cents INTEGER;
BEGIN
  FOR item_row IN
    SELECT * FROM public.team_payment_items WHERE team_id = p_team_id
  LOOP
    cents := public.payment_amount_cents(item_row.usual_amount);
    FOR roster_row IN
      SELECT * FROM public.team_roster WHERE team_id = p_team_id
    LOOP
      INSERT INTO public.team_player_payments (
        team_id, player_id, item_id, payment_status, amount_cents, pay_token
      ) VALUES (
        p_team_id,
        roster_row.player_id,
        item_row.id,
        'unpaid',
        cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (item_id, player_id) DO UPDATE
        SET amount_cents = CASE
              WHEN public.team_player_payments.payment_status IN ('paid', 'refunded') THEN public.team_player_payments.amount_cents
              WHEN public.team_player_payments.amount_override IS NOT NULL
                THEN public.payment_amount_cents(public.team_player_payments.amount_override)
              ELSE EXCLUDED.amount_cents
            END,
            payment_status = CASE
              WHEN public.team_player_payments.payment_status IN ('paid', 'refunded') THEN public.team_player_payments.payment_status
              ELSE 'unpaid'
            END,
            pay_token = COALESCE(public.team_player_payments.pay_token, EXCLUDED.pay_token),
            updated_at = NOW();
    END LOOP;
  END LOOP;
END;
$$;

DROP FUNCTION IF EXISTS public.list_team_payment_items(UUID);

CREATE OR REPLACE FUNCTION public.list_team_payment_items(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  team_id UUID,
  name TEXT,
  usual_amount NUMERIC
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view those payments.';
  END IF;
  RETURN QUERY
  SELECT item.id, item.team_id, item.name, item.usual_amount
  FROM public.team_payment_items item
  WHERE item.team_id = p_team_id
  ORDER BY item.created_at, item.name;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_team_payment_item(
  p_team_id UUID,
  p_item_id UUID,
  p_name TEXT,
  p_usual_amount NUMERIC
)
RETURNS public.team_payment_items
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.team_payment_items%ROWTYPE;
  item_name TEXT := btrim(COALESCE(p_name, ''));
  next_amount NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  IF NOT public.is_team_director(p_team_id) THEN
    RAISE EXCEPTION 'Only a team director can change payment items.';
  END IF;
  IF item_name = '' THEN
    RAISE EXCEPTION 'Enter a payment name.';
  END IF;
  next_amount := CASE WHEN p_usual_amount IS NULL OR p_usual_amount < 0 THEN 0 ELSE ROUND(p_usual_amount, 2) END;

  IF p_item_id IS NULL THEN
    INSERT INTO public.team_payment_items (team_id, name, usual_amount)
    VALUES (p_team_id, item_name, next_amount)
    RETURNING * INTO saved;
  ELSE
    UPDATE public.team_payment_items
    SET name = item_name,
        usual_amount = next_amount,
        updated_at = NOW()
    WHERE id = p_item_id AND team_id = p_team_id
    RETURNING * INTO saved;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Payment item not found.';
    END IF;
  END IF;

  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_team_payment_item(p_item_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  item_row public.team_payment_items%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  SELECT * INTO item_row FROM public.team_payment_items WHERE id = p_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment item not found.';
  END IF;
  IF NOT public.is_team_director(item_row.team_id) THEN
    RAISE EXCEPTION 'Only a team director can change payment items.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.team_player_payments
    WHERE item_id = p_item_id AND payment_status = 'paid'
  ) THEN
    RAISE EXCEPTION 'Refund paid amounts before removing this item.';
  END IF;
  DELETE FROM public.team_payment_items WHERE id = p_item_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_team_player_item_amount(
  p_item_id UUID,
  p_player_id UUID,
  p_amount NUMERIC
)
RETURNS public.team_player_payments
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  item_row public.team_payment_items%ROWTYPE;
  saved public.team_player_payments%ROWTYPE;
  next_amount NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  SELECT * INTO item_row FROM public.team_payment_items WHERE id = p_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment item not found.';
  END IF;
  IF NOT public.is_team_director(item_row.team_id) THEN
    RAISE EXCEPTION 'Only a team director can change a player amount.';
  END IF;
  PERFORM public.sync_team_player_payments(item_row.team_id);
  SELECT * INTO saved
  FROM public.team_player_payments
  WHERE item_id = p_item_id AND player_id = p_player_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That player is not on this payment.';
  END IF;
  IF saved.payment_status = 'paid' THEN
    RAISE EXCEPTION 'A paid amount cannot be changed.';
  END IF;
  next_amount := CASE WHEN p_amount IS NULL THEN NULL WHEN p_amount < 0 THEN 0 ELSE ROUND(p_amount, 2) END;
  UPDATE public.team_player_payments
  SET amount_override = next_amount,
      amount_cents = CASE
        WHEN next_amount IS NULL THEN public.payment_amount_cents(item_row.usual_amount)
        ELSE public.payment_amount_cents(next_amount)
      END,
      payment_status = 'unpaid',
      updated_at = NOW()
  WHERE id = saved.id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_team_player_pay_token(p_payment_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.team_player_payments%ROWTYPE;
  token TEXT;
BEGIN
  SELECT * INTO payment FROM public.team_player_payments WHERE id = p_payment_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment not found.';
  END IF;
  IF NOT public.can_pay_team_player(payment.team_id, payment.player_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.team_roster
    WHERE team_id = payment.team_id AND player_id = payment.player_id
  ) THEN
    RETURN NULL;
  END IF;
  IF COALESCE(payment.amount_cents, 0) < 50 THEN
    RETURN NULL;
  END IF;
  IF payment.pay_token IS NOT NULL THEN
    RETURN payment.pay_token;
  END IF;
  token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  UPDATE public.team_player_payments
  SET pay_token = token, updated_at = NOW()
  WHERE id = payment.id AND pay_token IS NULL;
  SELECT pay_token INTO token FROM public.team_player_payments WHERE id = payment.id;
  RETURN token;
END;
$$;

DROP FUNCTION IF EXISTS public.get_team_player_pay_offer(TEXT);

CREATE OR REPLACE FUNCTION public.get_team_player_pay_offer(p_token TEXT)
RETURNS TABLE (
  payment_id UUID,
  team_id UUID,
  player_id UUID,
  team_name TEXT,
  player_name TEXT,
  item_name TEXT,
  amount_due NUMERIC,
  amount_cents INTEGER,
  payment_status TEXT,
  on_roster BOOLEAN,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.team_player_payments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO payment
  FROM public.team_player_payments
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.can_pay_team_player(payment.team_id, payment.player_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    team.name::TEXT,
    btrim(COALESCE(player.first_name, '') || ' ' || COALESCE(player.last_name, '')),
    item.name,
    COALESCE(payment.amount_override, item.usual_amount),
    COALESCE(payment.amount_cents, 0),
    payment.payment_status,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    COALESCE(account.charges_enabled, FALSE)
  FROM public.teams team
  JOIN public.players player ON player.id = payment.player_id
  JOIN public.team_payment_items item ON item.id = payment.item_id
  LEFT JOIN LATERAL public.team_connected_stripe_account(payment.team_id) account ON TRUE
  WHERE team.id = payment.team_id;
END;
$$;

DROP FUNCTION IF EXISTS public.list_team_player_payments(UUID);

CREATE OR REPLACE FUNCTION public.list_team_player_payments(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  team_id UUID,
  player_id UUID,
  item_id UUID,
  item_name TEXT,
  usual_amount NUMERIC,
  amount_override NUMERIC,
  payment_status TEXT,
  amount_cents INTEGER,
  amount_due NUMERIC,
  pay_token TEXT,
  player_first_name TEXT,
  player_last_name TEXT,
  on_roster BOOLEAN,
  updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view those payments.';
  END IF;
  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    payment.item_id,
    item.name,
    item.usual_amount,
    payment.amount_override,
    payment.payment_status,
    payment.amount_cents,
    COALESCE(payment.amount_override, item.usual_amount),
    CASE WHEN public.can_pay_team_player(payment.team_id, payment.player_id) THEN payment.pay_token ELSE NULL END,
    player.first_name::TEXT,
    player.last_name::TEXT,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    payment.updated_at
  FROM public.team_player_payments payment
  JOIN public.team_payment_items item ON item.id = payment.item_id
  JOIN public.players player ON player.id = payment.player_id
  WHERE payment.team_id = p_team_id
    AND (
      public.is_team_staff(p_team_id)
      OR public.can_pay_team_player(payment.team_id, payment.player_id)
    )
  ORDER BY item.created_at, player.last_name, player.first_name;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_tournament_payment_rows(p_tournament_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  event_row public.tournaments%ROWTYPE;
  registration public.tournament_registrations%ROWTYPE;
  override_row public.tournament_team_amounts%ROWTYPE;
  deposit_amount NUMERIC;
  full_amount NUMERIC;
  deposit_cents INTEGER;
  full_cents INTEGER;
  balance_cents INTEGER;
BEGIN
  SELECT * INTO event_row FROM public.tournaments WHERE id = p_tournament_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  FOR registration IN
    SELECT * FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND status = 'registered'
  LOOP
    SELECT * INTO override_row
    FROM public.tournament_team_amounts
    WHERE tournament_id = p_tournament_id AND team_id = registration.team_id;

    deposit_amount := CASE
      WHEN FOUND AND override_row.deposit_amount IS NOT NULL THEN override_row.deposit_amount
      ELSE event_row.deposit_amount
    END;
    full_amount := CASE
      WHEN FOUND AND override_row.full_amount IS NOT NULL THEN override_row.full_amount
      ELSE event_row.full_amount
    END;
    deposit_cents := public.payment_amount_cents(deposit_amount);
    full_cents := public.payment_amount_cents(full_amount);
    IF deposit_cents > full_cents AND full_cents > 0 THEN
      deposit_cents := full_cents;
    END IF;
    balance_cents := GREATEST(full_cents - deposit_cents, 0);

    DELETE FROM public.tournament_payments
    WHERE registration_id = registration.id
      AND payment_status = 'unpaid'
      AND (
        (full_cents < 50 AND payment_kind IN ('deposit', 'balance', 'full'))
        OR (deposit_cents >= 50 AND balance_cents >= 50 AND payment_kind = 'full')
        OR (deposit_cents < 50 AND payment_kind IN ('deposit', 'balance'))
        OR (deposit_cents >= 50 AND balance_cents < 50 AND payment_kind IN ('balance', 'full'))
      );

    IF full_cents < 50 THEN
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'full', 0,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN 0
          ELSE public.tournament_payments.amount_cents
        END,
        pay_token = COALESCE(public.tournament_payments.pay_token, EXCLUDED.pay_token),
        updated_at = NOW();
    ELSIF deposit_cents >= 50 AND balance_cents >= 50 THEN
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'deposit', deposit_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        pay_token = COALESCE(public.tournament_payments.pay_token, EXCLUDED.pay_token),
        updated_at = NOW();

      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'balance', balance_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        pay_token = COALESCE(public.tournament_payments.pay_token, EXCLUDED.pay_token),
        updated_at = NOW();
    ELSIF deposit_cents >= 50 THEN
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'deposit', deposit_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        pay_token = COALESCE(public.tournament_payments.pay_token, EXCLUDED.pay_token),
        updated_at = NOW();
    ELSE
      INSERT INTO public.tournament_payments (
        tournament_id, team_id, registration_id, payment_kind, amount_cents, pay_token
      ) VALUES (
        p_tournament_id, registration.team_id, registration.id, 'full', full_cents,
        replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
      )
      ON CONFLICT (registration_id, payment_kind) DO UPDATE
        SET amount_cents = CASE
          WHEN public.tournament_payments.payment_status = 'unpaid' THEN EXCLUDED.amount_cents
          ELSE public.tournament_payments.amount_cents
        END,
        pay_token = COALESCE(public.tournament_payments.pay_token, EXCLUDED.pay_token),
        updated_at = NOW();
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_tournament_team_amounts(
  p_tournament_id UUID,
  p_team_id UUID,
  p_deposit_amount NUMERIC,
  p_full_amount NUMERIC
)
RETURNS public.tournament_team_amounts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.tournament_team_amounts%ROWTYPE;
  next_deposit NUMERIC;
  next_full NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set tournament payments.';
  END IF;
  IF NOT public.is_tournament_director(p_tournament_id) THEN
    RAISE EXCEPTION 'Only a tournament director can change a team amount.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.tournament_registrations
    WHERE tournament_id = p_tournament_id AND team_id = p_team_id AND status = 'registered'
  ) THEN
    RAISE EXCEPTION 'That team is not registered.';
  END IF;
  next_deposit := CASE WHEN p_deposit_amount IS NULL THEN NULL WHEN p_deposit_amount < 0 THEN 0 ELSE ROUND(p_deposit_amount, 2) END;
  next_full := CASE WHEN p_full_amount IS NULL THEN NULL WHEN p_full_amount < 0 THEN 0 ELSE ROUND(p_full_amount, 2) END;
  IF next_deposit IS NOT NULL AND next_full IS NOT NULL AND next_deposit > next_full THEN
    RAISE EXCEPTION 'The deposit cannot be more than the full amount.';
  END IF;

  INSERT INTO public.tournament_team_amounts (tournament_id, team_id, deposit_amount, full_amount, updated_at)
  VALUES (p_tournament_id, p_team_id, next_deposit, next_full, NOW())
  ON CONFLICT (tournament_id, team_id) DO UPDATE
    SET deposit_amount = EXCLUDED.deposit_amount,
        full_amount = EXCLUDED.full_amount,
        updated_at = NOW()
  RETURNING * INTO saved;

  PERFORM public.sync_tournament_payment_rows(p_tournament_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_tournament_pay_offer(p_token TEXT)
RETURNS TABLE (
  payment_id UUID,
  registration_id UUID,
  tournament_id UUID,
  team_id UUID,
  tournament_name TEXT,
  team_name TEXT,
  payment_kind TEXT,
  amount_cents INTEGER,
  deposit_amount NUMERIC,
  full_amount NUMERIC,
  balance_due_date DATE,
  registration_status TEXT,
  payment_status TEXT,
  deposit_paid BOOLEAN,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.tournament_payments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO payment
  FROM public.tournament_payments
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.can_view_tournament_team(payment.tournament_id, payment.team_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    payment.id,
    payment.registration_id,
    payment.tournament_id,
    payment.team_id,
    tournament.name::TEXT,
    team.name::TEXT,
    payment.payment_kind::TEXT,
    payment.amount_cents,
    tournament.deposit_amount,
    tournament.full_amount,
    tournament.balance_due_date,
    registration.status::TEXT,
    payment.payment_status,
    NOT EXISTS (
      SELECT 1 FROM public.tournament_payments deposit
      WHERE deposit.registration_id = payment.registration_id
        AND deposit.payment_kind = 'deposit'
        AND deposit.amount_cents >= 50
        AND deposit.payment_status <> 'paid'
    ),
    COALESCE(account.charges_enabled, FALSE)
  FROM public.tournaments tournament
  JOIN public.teams team ON team.id = payment.team_id
  JOIN public.tournament_registrations registration ON registration.id = payment.registration_id
  LEFT JOIN LATERAL public.tournament_connected_stripe_account(payment.tournament_id) account ON TRUE
  WHERE tournament.id = payment.tournament_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.training_registration_amount_cents(p_registration public.training_registrations, p_cost NUMERIC)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_registration.amount_override_cents IS NOT NULL THEN GREATEST(p_registration.amount_override_cents, 0)
    WHEN p_registration.amount_cents IS NOT NULL THEN GREATEST(p_registration.amount_cents, 0)
    WHEN p_cost IS NOT NULL AND p_cost > 0 THEN ROUND(p_cost * 100)::INTEGER
    ELSE 0
  END;
$$;

CREATE OR REPLACE FUNCTION public.keep_training_amount_override()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.payment_status = 'unpaid' AND NEW.amount_override_cents IS NOT NULL THEN
    NEW.amount_cents := GREATEST(NEW.amount_override_cents, 0);
    IF NEW.status = 'registered' AND NEW.amount_cents >= 50 AND NEW.pay_token IS NULL THEN
      NEW.pay_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_registrations_keep_amount_override ON public.training_registrations;
CREATE TRIGGER training_registrations_keep_amount_override
BEFORE INSERT OR UPDATE ON public.training_registrations
FOR EACH ROW
EXECUTE FUNCTION public.keep_training_amount_override();

CREATE OR REPLACE FUNCTION public.set_training_registration_amount(
  p_registration_id UUID,
  p_amount NUMERIC
)
RETURNS public.training_registrations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.training_registrations%ROWTYPE;
  next_cents INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set training payments.';
  END IF;
  SELECT * INTO saved FROM public.training_registrations WHERE id = p_registration_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Signup not found.';
  END IF;
  IF NOT public.is_training_head(saved.training_id) THEN
    RAISE EXCEPTION 'Only the head trainer can change a player amount.';
  END IF;
  IF saved.status <> 'registered' THEN
    RAISE EXCEPTION 'A player is charged only after a confirmed spot.';
  END IF;
  IF saved.payment_status = 'paid' THEN
    RAISE EXCEPTION 'A paid amount cannot be changed.';
  END IF;
  next_cents := CASE
    WHEN p_amount IS NULL OR p_amount < 0 THEN 0
    ELSE ROUND(p_amount * 100)::INTEGER
  END;
  UPDATE public.training_registrations
  SET amount_override_cents = next_cents,
      amount_cents = next_cents,
      payment_status = 'unpaid',
      pay_token = CASE
        WHEN next_cents >= 50 THEN COALESCE(pay_token, replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''))
        ELSE pay_token
      END,
      updated_at = NOW()
  WHERE id = p_registration_id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_training_pay_token(p_registration_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  registration public.training_registrations%ROWTYPE;
  event_row public.training_events%ROWTYPE;
  token TEXT;
  cents INTEGER;
BEGIN
  SELECT * INTO registration FROM public.training_registrations WHERE id = p_registration_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Signup not found.';
  END IF;
  IF NOT public.is_training_staff(registration.training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users pu
       WHERE pu.player_id = registration.player_id AND pu.user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;
  SELECT * INTO event_row FROM public.training_events WHERE id = registration.event_id;
  cents := public.training_registration_amount_cents(registration, event_row.cost);
  IF registration.status <> 'registered' OR cents < 50 THEN
    RETURN NULL;
  END IF;
  IF registration.pay_token IS NOT NULL THEN
    RETURN registration.pay_token;
  END IF;
  token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  UPDATE public.training_registrations
  SET pay_token = token,
      updated_at = NOW()
  WHERE id = registration.id
    AND pay_token IS NULL;
  SELECT pay_token INTO token FROM public.training_registrations WHERE id = registration.id;
  RETURN token;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_training_pay_offer(p_token TEXT)
RETURNS TABLE (
  registration_id UUID,
  training_id UUID,
  event_id UUID,
  player_id UUID,
  training_name TEXT,
  player_name TEXT,
  event_date DATE,
  event_time TIME,
  location TEXT,
  cost NUMERIC,
  amount_cents INTEGER,
  status TEXT,
  payment_status TEXT,
  checkout_ready BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  registration public.training_registrations%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO registration
  FROM public.training_registrations
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.is_training_staff(registration.training_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.player_users pu
       WHERE pu.player_id = registration.player_id AND pu.user_id = auth.uid()
     ) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    registration.id,
    registration.training_id,
    registration.event_id,
    registration.player_id,
    training.name::TEXT,
    btrim(COALESCE(player.first_name, '') || ' ' || COALESCE(player.last_name, '')),
    event.event_date,
    event.event_time,
    event.location::TEXT,
    (public.training_registration_amount_cents(registration, event.cost)::NUMERIC / 100),
    public.training_registration_amount_cents(registration, event.cost),
    registration.status::TEXT,
    registration.payment_status,
    COALESCE(account.charges_enabled, FALSE)
  FROM public.trainings training
  JOIN public.training_events event ON event.id = registration.event_id
  JOIN public.players player ON player.id = registration.player_id
  LEFT JOIN LATERAL public.training_connected_stripe_account(registration.training_id) account ON TRUE
  WHERE training.id = registration.training_id;
END;
$$;

ALTER TABLE public.team_payment_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_team_amounts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Team payment viewers can see items" ON public.team_payment_items;
CREATE POLICY "Team payment viewers can see items" ON public.team_payment_items
  FOR SELECT TO authenticated USING (public.can_view_team_dues(team_id));

DROP POLICY IF EXISTS "Tournament payment viewers can see team amounts" ON public.tournament_team_amounts;
CREATE POLICY "Tournament payment viewers can see team amounts" ON public.tournament_team_amounts
  FOR SELECT TO authenticated USING (
    public.is_tournament_staff(tournament_id)
    OR public.can_view_tournament_team(tournament_id, team_id)
  );

GRANT SELECT ON public.team_payment_items TO authenticated;
GRANT SELECT ON public.tournament_team_amounts TO authenticated;

REVOKE ALL ON FUNCTION public.list_team_payment_items(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_team_payment_item(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_team_player_item_amount(UUID, UUID, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_tournament_team_amounts(UUID, UUID, NUMERIC, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_training_registration_amount(UUID, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_player_pay_offer(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_team_player_payments(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.training_registration_amount_cents(public.training_registrations, NUMERIC) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.list_team_payment_items(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_team_payment_item(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_team_player_item_amount(UUID, UUID, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_tournament_team_amounts(UUID, UUID, NUMERIC, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_training_registration_amount(UUID, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_player_pay_offer(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_team_player_payments(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_team_player_pay_token(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_training_pay_token(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_training_pay_offer(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tournament_pay_offer(TEXT) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- ---------------------------------------------------------------------------
-- Team payment item installments
-- A director can offer a named item as a set number of monthly payments.
-- The usual monthly amount is the usual amount divided by that count. A
-- player's monthly amount uses that player's amount due. A free player has
-- nothing to pay and no plan. Safe to re-run.
-- ---------------------------------------------------------------------------

ALTER TABLE public.team_payment_items
  ADD COLUMN IF NOT EXISTS installment_count INTEGER;

ALTER TABLE public.team_payment_items
  DROP CONSTRAINT IF EXISTS team_payment_items_installment_count_check;
ALTER TABLE public.team_payment_items
  ADD CONSTRAINT team_payment_items_installment_count_check
  CHECK (installment_count IS NULL OR (installment_count >= 2 AND installment_count <= 24));

ALTER TABLE public.team_player_payments
  ADD COLUMN IF NOT EXISTS installment_count INTEGER,
  ADD COLUMN IF NOT EXISTS installments_paid INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS installment_amount_cents INTEGER,
  ADD COLUMN IF NOT EXISTS collected_cents INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS plan_status TEXT,
  ADD COLUMN IF NOT EXISTS stripe_subscription_id TEXT,
  ADD COLUMN IF NOT EXISTS stripe_customer_id TEXT;

ALTER TABLE public.team_player_payments
  DROP CONSTRAINT IF EXISTS team_player_payments_plan_status_check;
ALTER TABLE public.team_player_payments
  ADD CONSTRAINT team_player_payments_plan_status_check
  CHECK (plan_status IS NULL OR plan_status IN ('active', 'past_due', 'cancelled', 'complete'));

CREATE TABLE IF NOT EXISTS public.team_player_installment_charges (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  payment_id UUID REFERENCES public.team_player_payments(id) ON DELETE CASCADE NOT NULL,
  stripe_invoice_id TEXT NOT NULL,
  stripe_payment_intent_id TEXT,
  amount_cents INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (stripe_invoice_id)
);

CREATE INDEX IF NOT EXISTS idx_team_player_installment_charges_payment
  ON public.team_player_installment_charges (payment_id);
CREATE INDEX IF NOT EXISTS idx_team_player_payments_subscription
  ON public.team_player_payments (stripe_subscription_id)
  WHERE stripe_subscription_id IS NOT NULL;

ALTER TABLE public.team_player_installment_charges ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Team payment viewers can see installment charges" ON public.team_player_installment_charges;
CREATE POLICY "Team payment viewers can see installment charges" ON public.team_player_installment_charges
  FOR SELECT TO authenticated USING (
    EXISTS (
      SELECT 1 FROM public.team_player_payments payment
      WHERE payment.id = payment_id
        AND (
          public.is_team_staff(payment.team_id)
          OR public.can_pay_team_player(payment.team_id, payment.player_id)
        )
    )
  );
GRANT SELECT ON public.team_player_installment_charges TO authenticated;

DROP FUNCTION IF EXISTS public.list_team_payment_items(UUID);

CREATE OR REPLACE FUNCTION public.list_team_payment_items(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  team_id UUID,
  name TEXT,
  usual_amount NUMERIC,
  installment_count INTEGER
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view those payments.';
  END IF;
  RETURN QUERY
  SELECT item.id, item.team_id, item.name, item.usual_amount, item.installment_count
  FROM public.team_payment_items item
  WHERE item.team_id = p_team_id
  ORDER BY item.created_at, item.name;
END;
$$;

DROP FUNCTION IF EXISTS public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC);
DROP FUNCTION IF EXISTS public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC, INTEGER);

CREATE OR REPLACE FUNCTION public.save_team_payment_item(
  p_team_id UUID,
  p_item_id UUID,
  p_name TEXT,
  p_usual_amount NUMERIC,
  p_installment_count INTEGER DEFAULT NULL
)
RETURNS public.team_payment_items
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  saved public.team_payment_items%ROWTYPE;
  item_name TEXT := btrim(COALESCE(p_name, ''));
  next_amount NUMERIC;
  next_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  IF NOT public.is_team_director(p_team_id) THEN
    RAISE EXCEPTION 'Only a team director can change payment items.';
  END IF;
  IF item_name = '' THEN
    RAISE EXCEPTION 'Enter a payment name.';
  END IF;
  next_amount := CASE WHEN p_usual_amount IS NULL OR p_usual_amount < 0 THEN 0 ELSE ROUND(p_usual_amount, 2) END;
  next_count := CASE
    WHEN p_installment_count IS NULL OR p_installment_count < 2 THEN NULL
    ELSE p_installment_count
  END;
  IF next_count IS NOT NULL AND next_count > 24 THEN
    RAISE EXCEPTION 'Choose 24 monthly payments or fewer.';
  END IF;
  IF next_count IS NOT NULL AND next_amount <= 0 THEN
    next_count := NULL;
  END IF;

  IF p_item_id IS NULL THEN
    INSERT INTO public.team_payment_items (team_id, name, usual_amount, installment_count)
    VALUES (p_team_id, item_name, next_amount, next_count)
    RETURNING * INTO saved;
  ELSE
    UPDATE public.team_payment_items
    SET name = item_name,
        usual_amount = next_amount,
        installment_count = next_count,
        updated_at = NOW()
    WHERE id = p_item_id AND team_id = p_team_id
    RETURNING * INTO saved;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Payment item not found.';
    END IF;
  END IF;

  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN saved;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_team_payment_item(p_item_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  item_row public.team_payment_items%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  SELECT * INTO item_row FROM public.team_payment_items WHERE id = p_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment item not found.';
  END IF;
  IF NOT public.is_team_director(item_row.team_id) THEN
    RAISE EXCEPTION 'Only a team director can change payment items.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.team_player_payments
    WHERE item_id = p_item_id AND payment_status = 'paid'
  ) THEN
    RAISE EXCEPTION 'Refund paid amounts before removing this item.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.team_player_payments
    WHERE item_id = p_item_id
      AND plan_status IN ('active', 'past_due')
  ) THEN
    RAISE EXCEPTION 'Cancel remaining installments before removing this item.';
  END IF;
  DELETE FROM public.team_payment_items WHERE id = p_item_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_team_player_item_amount(
  p_item_id UUID,
  p_player_id UUID,
  p_amount NUMERIC
)
RETURNS public.team_player_payments
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  item_row public.team_payment_items%ROWTYPE;
  saved public.team_player_payments%ROWTYPE;
  next_amount NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to set team payments.';
  END IF;
  SELECT * INTO item_row FROM public.team_payment_items WHERE id = p_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment item not found.';
  END IF;
  IF NOT public.is_team_director(item_row.team_id) THEN
    RAISE EXCEPTION 'Only a team director can change a player amount.';
  END IF;
  PERFORM public.sync_team_player_payments(item_row.team_id);
  SELECT * INTO saved
  FROM public.team_player_payments
  WHERE item_id = p_item_id AND player_id = p_player_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That player is not on this payment.';
  END IF;
  IF saved.payment_status = 'paid' THEN
    RAISE EXCEPTION 'A paid amount cannot be changed.';
  END IF;
  IF saved.plan_status IN ('active', 'past_due') THEN
    RAISE EXCEPTION 'Cancel remaining installments before changing this amount.';
  END IF;
  next_amount := CASE WHEN p_amount IS NULL THEN NULL WHEN p_amount < 0 THEN 0 ELSE ROUND(p_amount, 2) END;
  UPDATE public.team_player_payments
  SET amount_override = next_amount,
      amount_cents = CASE
        WHEN next_amount IS NULL THEN public.payment_amount_cents(item_row.usual_amount)
        ELSE public.payment_amount_cents(next_amount)
      END,
      payment_status = 'unpaid',
      updated_at = NOW()
  WHERE id = saved.id
  RETURNING * INTO saved;
  RETURN saved;
END;
$$;

DROP FUNCTION IF EXISTS public.get_team_player_pay_offer(TEXT);

CREATE OR REPLACE FUNCTION public.get_team_player_pay_offer(p_token TEXT)
RETURNS TABLE (
  payment_id UUID,
  team_id UUID,
  player_id UUID,
  item_id UUID,
  team_name TEXT,
  player_name TEXT,
  item_name TEXT,
  amount_due NUMERIC,
  amount_cents INTEGER,
  payment_status TEXT,
  on_roster BOOLEAN,
  checkout_ready BOOLEAN,
  installment_count INTEGER,
  installments_paid INTEGER,
  installment_amount_cents INTEGER,
  collected_cents INTEGER,
  plan_status TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  payment public.team_player_payments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to pay.';
  END IF;
  SELECT * INTO payment
  FROM public.team_player_payments
  WHERE pay_token = btrim(COALESCE(p_token, ''));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pay link not found.';
  END IF;
  IF NOT public.can_pay_team_player(payment.team_id, payment.player_id) THEN
    RAISE EXCEPTION 'You cannot open that pay link.';
  END IF;

  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    payment.item_id,
    team.name::TEXT,
    btrim(COALESCE(player.first_name, '') || ' ' || COALESCE(player.last_name, '')),
    item.name,
    COALESCE(payment.amount_override, item.usual_amount),
    COALESCE(payment.amount_cents, 0),
    payment.payment_status,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    COALESCE(account.charges_enabled, FALSE),
    COALESCE(payment.installment_count, item.installment_count),
    COALESCE(payment.installments_paid, 0),
    payment.installment_amount_cents,
    COALESCE(payment.collected_cents, 0),
    payment.plan_status
  FROM public.teams team
  JOIN public.players player ON player.id = payment.player_id
  JOIN public.team_payment_items item ON item.id = payment.item_id
  LEFT JOIN LATERAL public.team_connected_stripe_account(payment.team_id) account ON TRUE
  WHERE team.id = payment.team_id;
END;
$$;

DROP FUNCTION IF EXISTS public.list_team_player_payments(UUID);

CREATE OR REPLACE FUNCTION public.list_team_player_payments(p_team_id UUID)
RETURNS TABLE (
  id UUID,
  team_id UUID,
  player_id UUID,
  item_id UUID,
  item_name TEXT,
  usual_amount NUMERIC,
  amount_override NUMERIC,
  payment_status TEXT,
  amount_cents INTEGER,
  amount_due NUMERIC,
  pay_token TEXT,
  player_first_name TEXT,
  player_last_name TEXT,
  on_roster BOOLEAN,
  updated_at TIMESTAMPTZ,
  installment_count INTEGER,
  installments_paid INTEGER,
  installment_amount_cents INTEGER,
  collected_cents INTEGER,
  plan_status TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to view payments.';
  END IF;
  IF NOT public.can_view_team_dues(p_team_id) THEN
    RAISE EXCEPTION 'You cannot view those payments.';
  END IF;
  PERFORM public.sync_team_player_payments(p_team_id);
  RETURN QUERY
  SELECT
    payment.id,
    payment.team_id,
    payment.player_id,
    payment.item_id,
    item.name,
    item.usual_amount,
    payment.amount_override,
    payment.payment_status,
    payment.amount_cents,
    COALESCE(payment.amount_override, item.usual_amount),
    CASE WHEN public.can_pay_team_player(payment.team_id, payment.player_id) THEN payment.pay_token ELSE NULL END,
    player.first_name::TEXT,
    player.last_name::TEXT,
    EXISTS (
      SELECT 1 FROM public.team_roster roster
      WHERE roster.team_id = payment.team_id AND roster.player_id = payment.player_id
    ),
    payment.updated_at,
    COALESCE(payment.installment_count, item.installment_count),
    COALESCE(payment.installments_paid, 0),
    payment.installment_amount_cents,
    COALESCE(payment.collected_cents, 0),
    payment.plan_status
  FROM public.team_player_payments payment
  JOIN public.team_payment_items item ON item.id = payment.item_id
  JOIN public.players player ON player.id = payment.player_id
  WHERE payment.team_id = p_team_id
    AND (
      public.is_team_staff(p_team_id)
      OR public.can_pay_team_player(payment.team_id, payment.player_id)
    )
  ORDER BY item.created_at, player.last_name, player.first_name;
END;
$$;

REVOKE ALL ON FUNCTION public.list_team_payment_items(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_team_payment_item(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_team_player_item_amount(UUID, UUID, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_team_player_pay_offer(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_team_player_payments(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.list_team_payment_items(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_team_payment_item(UUID, UUID, TEXT, NUMERIC, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_team_payment_item(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_team_player_item_amount(UUID, UUID, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_team_player_pay_offer(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_team_player_payments(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.new_pay_token()
RETURNS TEXT
LANGUAGE sql
VOLATILE
AS $$
  SELECT replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
$$;

CREATE OR REPLACE FUNCTION public.assign_training_pay_token_when_due()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  event_cost NUMERIC;
BEGIN
  IF NEW.status = 'registered'
     AND COALESCE(NEW.payment_status, 'unpaid') = 'unpaid'
     AND NEW.pay_token IS NULL THEN
    SELECT cost INTO event_cost
    FROM public.training_events
    WHERE id = NEW.event_id;
    IF public.training_registration_amount_cents(NEW, event_cost) >= 50 THEN
      NEW.pay_token := public.new_pay_token();
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_registrations_assign_pay_token ON public.training_registrations;
CREATE TRIGGER training_registrations_assign_pay_token
BEFORE INSERT OR UPDATE ON public.training_registrations
FOR EACH ROW
EXECUTE FUNCTION public.assign_training_pay_token_when_due();

CREATE OR REPLACE FUNCTION public.assign_training_event_pay_tokens()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  UPDATE public.training_registrations registration
  SET pay_token = public.new_pay_token()
  WHERE registration.event_id = NEW.id
    AND registration.status = 'registered'
    AND registration.payment_status = 'unpaid'
    AND registration.pay_token IS NULL
    AND public.training_registration_amount_cents(registration, NEW.cost) >= 50;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS training_events_assign_pay_tokens ON public.training_events;
CREATE TRIGGER training_events_assign_pay_tokens
AFTER INSERT OR UPDATE OF cost ON public.training_events
FOR EACH ROW
EXECUTE FUNCTION public.assign_training_event_pay_tokens();

UPDATE public.training_registrations registration
SET pay_token = public.new_pay_token()
FROM public.training_events event
WHERE registration.event_id = event.id
  AND registration.status = 'registered'
  AND registration.payment_status = 'unpaid'
  AND registration.pay_token IS NULL
  AND public.training_registration_amount_cents(registration, event.cost) >= 50;

UPDATE public.team_player_payments
SET pay_token = public.new_pay_token()
WHERE payment_status = 'unpaid'
  AND pay_token IS NULL
  AND COALESCE(amount_cents, 0) >= 50;

UPDATE public.tournament_payments
SET pay_token = public.new_pay_token()
WHERE payment_status = 'unpaid'
  AND pay_token IS NULL
  AND COALESCE(amount_cents, 0) >= 50;

-- Training home: follow a head trainer, search trainers by location, and list at most 100.
ALTER TABLE public.follows DROP CONSTRAINT IF EXISTS follows_target_kind_check;
ALTER TABLE public.follows
  ADD CONSTRAINT follows_target_kind_check
  CHECK (target_kind IN ('team', 'tournament', 'training', 'trainer'));

CREATE OR REPLACE FUNCTION public.is_head_trainer(trainer_uuid UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT trainer_uuid IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.training_staff staff
    WHERE staff.user_id = trainer_uuid
      AND staff.role = 'head_trainer'
  );
$$;

CREATE OR REPLACE FUNCTION public.training_event_miles(
  p_lat DECIMAL,
  p_lng DECIMAL,
  event_lat DECIMAL,
  event_lng DECIMAL
)
RETURNS DOUBLE PRECISION
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_lat IS NULL OR p_lng IS NULL OR event_lat IS NULL OR event_lng IS NULL THEN NULL
    ELSE (
      3959 * acos(
        least(1, greatest(-1,
          cos(radians(p_lat)) * cos(radians(event_lat::DOUBLE PRECISION))
          * cos(radians(event_lng::DOUBLE PRECISION) - radians(p_lng))
          + sin(radians(p_lat)) * sin(radians(event_lat::DOUBLE PRECISION))
        ))
      )
    )
  END;
$$;

DROP POLICY IF EXISTS "Users insert own outside follows" ON public.follows;
CREATE POLICY "Users insert own outside follows" ON public.follows
  FOR INSERT WITH CHECK (
    user_id = auth.uid()
    AND is_assignment = FALSE
    AND (
      target_kind <> 'team'
      OR EXISTS (
        SELECT 1 FROM public.teams
        WHERE teams.id = target_id
          AND teams.listing_status = 'official'
          AND teams.active = TRUE
      )
    )
    AND (
      target_kind <> 'tournament'
      OR EXISTS (SELECT 1 FROM public.tournaments WHERE tournaments.id = target_id)
    )
    AND (
      target_kind <> 'trainer'
      OR (
        target_id <> auth.uid()
        AND public.is_head_trainer(target_id)
      )
    )
  );

CREATE OR REPLACE FUNCTION public.reject_follow_of_own_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;
  IF NEW.target_kind = 'team' AND public.user_belongs_to_team(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this team';
  END IF;
  IF NEW.target_kind = 'tournament' AND public.user_belongs_to_tournament(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this tournament';
  END IF;
  IF NEW.target_kind = 'training' AND public.user_belongs_to_training(NEW.user_id, NEW.target_id) THEN
    RAISE EXCEPTION 'You already belong to this training';
  END IF;
  IF NEW.target_kind = 'trainer' AND NEW.target_id = NEW.user_id THEN
    RAISE EXCEPTION 'You cannot follow yourself';
  END IF;
  IF NEW.target_kind = 'trainer' AND NOT public.is_head_trainer(NEW.target_id) THEN
    RAISE EXCEPTION 'That trainer is not available to follow';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_follow_created()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  follower_name TEXT;
  target_name TEXT;
BEGIN
  IF COALESCE(NEW.is_assignment, FALSE) THEN
    RETURN NEW;
  END IF;

  follower_name := COALESCE(public.user_display_name(NEW.user_id), 'TeamTango user');

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'team', 'target_id', NEW.target_id)
    FROM public.team_staff staff
    WHERE staff.team_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSIF NEW.target_kind = 'training' THEN
    SELECT name INTO target_name FROM public.trainings WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, training_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your training'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'training', 'target_id', NEW.target_id)
    FROM public.training_staff staff
    WHERE staff.training_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  ELSIF NEW.target_kind = 'trainer' THEN
    INSERT INTO public.notifications (user_id, kind, title, body, payload)
    SELECT NEW.target_id,
           'follow',
           follower_name || ' followed you',
           'Open Training to see who follows you.',
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'trainer', 'target_id', NEW.target_id)
    WHERE NEW.target_id <> NEW.user_id;
  ELSE
    SELECT name INTO target_name FROM public.tournaments WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, tournament_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your tournament'),
           'Open to see this follower.',
           NEW.target_id,
           jsonb_build_object('follower_id', NEW.user_id, 'target_kind', 'tournament', 'target_id', NEW.target_id)
    FROM public.tournament_staff staff
    WHERE staff.tournament_id = NEW.target_id
      AND staff.user_id <> NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.follow_counts(p_kind TEXT, p_ids UUID[])
RETURNS TABLE(target_id UUID, follower_count BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT ids.id AS target_id,
         CASE
           WHEN p_kind = 'team' THEN COALESCE(teams.follower_count, 0)::BIGINT
           ELSE COUNT(follows.id)
         END AS follower_count
  FROM unnest(COALESCE(p_ids, ARRAY[]::UUID[])) AS ids(id)
  LEFT JOIN public.teams
    ON p_kind = 'team'
   AND teams.id = ids.id
  LEFT JOIN public.follows
    ON p_kind IN ('tournament', 'training', 'trainer')
   AND follows.target_kind = p_kind
   AND follows.target_id = ids.id
   AND follows.is_assignment = FALSE
  WHERE p_kind IN ('team', 'tournament', 'training', 'trainer')
  GROUP BY ids.id, teams.follower_count;
$$;

CREATE OR REPLACE FUNCTION public.search_trainers(
  p_lat DECIMAL DEFAULT NULL,
  p_lng DECIMAL DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_limit INTEGER DEFAULT 100
)
RETURNS TABLE (
  trainer_id UUID,
  display_name TEXT,
  avatar_url TEXT,
  follower_count BIGINT,
  training_count INTEGER,
  upcoming_count INTEGER,
  distance_miles DOUBLE PRECISION,
  closest_location TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH heads AS (
    SELECT DISTINCT staff.user_id AS trainer_id
    FROM public.training_staff staff
    WHERE staff.role = 'head_trainer'
  ),
  trainer_rows AS (
    SELECT
      heads.trainer_id,
      COALESCE(public.user_display_name(heads.trainer_id), 'TeamTango user') AS display_name,
      public.user_avatar_url(heads.trainer_id) AS avatar_url,
      COALESCE((
        SELECT COUNT(*)
        FROM public.follows
        WHERE follows.target_kind = 'trainer'
          AND follows.target_id = heads.trainer_id
          AND follows.is_assignment = FALSE
      ), 0)::BIGINT AS follower_count,
      (
        SELECT COUNT(*)::INTEGER
        FROM public.training_staff staff
        WHERE staff.user_id = heads.trainer_id
          AND staff.role = 'head_trainer'
      ) AS training_count,
      (
        SELECT COUNT(*)::INTEGER
        FROM public.training_staff staff
        JOIN public.training_events event ON event.training_id = staff.training_id
        WHERE staff.user_id = heads.trainer_id
          AND staff.role = 'head_trainer'
          AND event.event_date >= CURRENT_DATE
      ) AS upcoming_count,
      (
        SELECT MIN(public.training_event_miles(p_lat, p_lng, event.latitude, event.longitude))
        FROM public.training_staff staff
        JOIN public.training_events event ON event.training_id = staff.training_id
        WHERE staff.user_id = heads.trainer_id
          AND staff.role = 'head_trainer'
          AND event.event_date >= CURRENT_DATE
      ) AS distance_miles,
      (
        SELECT event.location::TEXT
        FROM public.training_staff staff
        JOIN public.training_events event ON event.training_id = staff.training_id
        WHERE staff.user_id = heads.trainer_id
          AND staff.role = 'head_trainer'
          AND event.event_date >= CURRENT_DATE
        ORDER BY
          public.training_event_miles(p_lat, p_lng, event.latitude, event.longitude) NULLS LAST,
          event.event_date,
          event.event_time
        LIMIT 1
      ) AS closest_location
    FROM heads
  )
  SELECT
    trainer_rows.trainer_id,
    trainer_rows.display_name,
    trainer_rows.avatar_url,
    trainer_rows.follower_count,
    trainer_rows.training_count,
    trainer_rows.upcoming_count,
    trainer_rows.distance_miles,
    trainer_rows.closest_location
  FROM trainer_rows
  WHERE (
    p_name IS NULL OR btrim(p_name) = ''
    OR trainer_rows.display_name ILIKE '%' || btrim(p_name) || '%'
    OR EXISTS (
      SELECT 1
      FROM public.training_staff staff
      JOIN public.trainings training ON training.id = staff.training_id
      WHERE staff.user_id = trainer_rows.trainer_id
        AND staff.role = 'head_trainer'
        AND training.name ILIKE '%' || btrim(p_name) || '%'
    )
  )
  ORDER BY
    CASE WHEN p_lat IS NULL OR p_lng IS NULL THEN 1 ELSE 0 END,
    trainer_rows.distance_miles NULLS LAST,
    trainer_rows.follower_count DESC,
    trainer_rows.display_name
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 100);
$$;

CREATE OR REPLACE FUNCTION public.list_followed_trainers(
  p_lat DECIMAL DEFAULT NULL,
  p_lng DECIMAL DEFAULT NULL
)
RETURNS TABLE (
  trainer_id UUID,
  display_name TEXT,
  avatar_url TEXT,
  follower_count BIGINT,
  training_count INTEGER,
  upcoming_count INTEGER,
  distance_miles DOUBLE PRECISION,
  closest_location TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    follows.target_id,
    COALESCE(public.user_display_name(follows.target_id), 'TeamTango user'),
    public.user_avatar_url(follows.target_id),
    COALESCE((
      SELECT COUNT(*)
      FROM public.follows counted
      WHERE counted.target_kind = 'trainer'
        AND counted.target_id = follows.target_id
        AND counted.is_assignment = FALSE
    ), 0)::BIGINT,
    (
      SELECT COUNT(*)::INTEGER
      FROM public.training_staff staff
      WHERE staff.user_id = follows.target_id
        AND staff.role = 'head_trainer'
    ),
    (
      SELECT COUNT(*)::INTEGER
      FROM public.training_staff staff
      JOIN public.training_events event ON event.training_id = staff.training_id
      WHERE staff.user_id = follows.target_id
        AND staff.role = 'head_trainer'
        AND event.event_date >= CURRENT_DATE
    ),
    (
      SELECT MIN(public.training_event_miles(p_lat, p_lng, event.latitude, event.longitude))
      FROM public.training_staff staff
      JOIN public.training_events event ON event.training_id = staff.training_id
      WHERE staff.user_id = follows.target_id
        AND staff.role = 'head_trainer'
        AND event.event_date >= CURRENT_DATE
    ),
    (
      SELECT event.location::TEXT
      FROM public.training_staff staff
      JOIN public.training_events event ON event.training_id = staff.training_id
      WHERE staff.user_id = follows.target_id
        AND staff.role = 'head_trainer'
        AND event.event_date >= CURRENT_DATE
      ORDER BY
        public.training_event_miles(p_lat, p_lng, event.latitude, event.longitude) NULLS LAST,
        event.event_date,
        event.event_time
      LIMIT 1
    )
  FROM public.follows
  WHERE follows.user_id = auth.uid()
    AND follows.target_kind = 'trainer'
    AND follows.is_assignment = FALSE
    AND public.is_head_trainer(follows.target_id)
  ORDER BY follows.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.list_trainer_trainings(p_trainer_id UUID)
RETURNS TABLE (
  id UUID,
  name TEXT,
  logo_url TEXT,
  sport_name TEXT,
  upcoming_count INTEGER
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    training.id,
    training.name::TEXT,
    training.logo_url,
    sports.name::TEXT,
    COUNT(event.id)::INTEGER
  FROM public.trainings training
  JOIN public.training_staff staff
    ON staff.training_id = training.id
   AND staff.user_id = p_trainer_id
   AND staff.role = 'head_trainer'
  LEFT JOIN public.sports ON sports.id = training.sport_id
  LEFT JOIN public.training_events event
    ON event.training_id = training.id
   AND event.event_date >= CURRENT_DATE
  WHERE public.is_head_trainer(p_trainer_id)
  GROUP BY training.id, training.name, training.logo_url, sports.name
  ORDER BY training.name;
$$;

REVOKE ALL ON FUNCTION public.is_head_trainer(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.training_event_miles(DECIMAL, DECIMAL, DECIMAL, DECIMAL) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.search_trainers(DECIMAL, DECIMAL, TEXT, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_followed_trainers(DECIMAL, DECIMAL) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_trainer_trainings(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_head_trainer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.training_event_miles(DECIMAL, DECIMAL, DECIMAL, DECIMAL) TO authenticated;
GRANT EXECUTE ON FUNCTION public.search_trainers(DECIMAL, DECIMAL, TEXT, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_followed_trainers(DECIMAL, DECIMAL) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_trainer_trainings(UUID) TO authenticated;

NOTIFY pgrst, 'reload schema';
