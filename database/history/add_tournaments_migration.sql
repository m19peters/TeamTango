-- Tournament posts owned by a signed-in account.
-- One account can own many teams, seasons, and tournaments.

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
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT tournaments_dates CHECK (end_date >= start_date)
);

CREATE INDEX IF NOT EXISTS idx_tournaments_user_id ON public.tournaments(user_id);
CREATE INDEX IF NOT EXISTS idx_tournaments_dates ON public.tournaments(start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_tournaments_sport_id ON public.tournaments(sport_id);

DROP TRIGGER IF EXISTS update_tournaments_updated_at ON public.tournaments;
CREATE TRIGGER update_tournaments_updated_at
  BEFORE UPDATE ON public.tournaments
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.tournaments ENABLE ROW LEVEL SECURITY;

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

GRANT SELECT ON public.tournaments TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tournaments TO authenticated;

NOTIFY pgrst, 'reload schema';
