-- Season windows and committed games on the existing team calendar.
-- Availability rows stay host, travel, or unavailable.

CREATE TABLE IF NOT EXISTS public.team_seasons (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  name VARCHAR(80) NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT team_seasons_dates CHECK (end_date >= start_date)
);

CREATE TABLE IF NOT EXISTS public.team_games (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  season_id UUID REFERENCES public.team_seasons(id) ON DELETE SET NULL,
  date DATE NOT NULL,
  time TIME,
  opponent_name VARCHAR(100) NOT NULL,
  location VARCHAR(120),
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_team_seasons_team_id ON public.team_seasons(team_id);
CREATE INDEX IF NOT EXISTS idx_team_games_team_id ON public.team_games(team_id);
CREATE INDEX IF NOT EXISTS idx_team_games_date ON public.team_games(date);

DROP TRIGGER IF EXISTS update_team_seasons_updated_at ON public.team_seasons;
CREATE TRIGGER update_team_seasons_updated_at
  BEFORE UPDATE ON public.team_seasons
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS update_team_games_updated_at ON public.team_games;
CREATE TRIGGER update_team_games_updated_at
  BEFORE UPDATE ON public.team_games
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.team_seasons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_games ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view team seasons" ON public.team_seasons;
CREATE POLICY "Anyone can view team seasons" ON public.team_seasons
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Team owners can manage seasons" ON public.team_seasons;
CREATE POLICY "Team owners can manage seasons" ON public.team_seasons
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_seasons.team_id
        AND teams.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.teams
      WHERE teams.id = team_seasons.team_id
        AND teams.user_id = auth.uid()
    )
  );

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

GRANT SELECT ON public.team_seasons TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.team_seasons TO authenticated;
GRANT SELECT ON public.team_games TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.team_games TO authenticated;

NOTIFY pgrst, 'reload schema';
