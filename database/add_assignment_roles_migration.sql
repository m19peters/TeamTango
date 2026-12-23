-- Assignment roles, staff, join codes, guardian flag, and personal hide.
-- Safe to re-run.

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS join_code VARCHAR(12),
  ADD COLUMN IF NOT EXISTS requires_guardian BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS requires_guardian_confirmed BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.tournaments
  ADD COLUMN IF NOT EXISTS join_code VARCHAR(12);

CREATE TABLE IF NOT EXISTS public.team_staff (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  role VARCHAR(20) NOT NULL CHECK (role IN ('manager', 'coach')),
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
    (team_id IS NOT NULL AND tournament_id IS NULL AND role IN ('manager', 'coach'))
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
  INSERT INTO public.team_staff (team_id, user_id, role)
  VALUES (NEW.id, NEW.user_id, 'manager')
  ON CONFLICT (team_id, user_id) DO NOTHING;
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
      AND role = 'manager'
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
     AND NOT public.is_team_manager(NEW.id) THEN
    RAISE EXCEPTION 'Only a team manager can deactivate or reactivate this team';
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
  IF OLD.role = 'manager' AND NOT public.is_team_manager(OLD.team_id) THEN
    RAISE EXCEPTION 'Only a team manager can remove another manager';
  END IF;
  IF OLD.role = 'manager' AND (
    SELECT count(*) FROM public.team_staff
    WHERE team_id = OLD.team_id AND role = 'manager'
  ) <= 1 THEN
    RAISE EXCEPTION 'A team needs at least one manager';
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
    AND t.active = TRUE;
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
    AND active = TRUE;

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
