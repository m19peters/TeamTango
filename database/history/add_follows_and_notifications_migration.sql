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
      AND role IN ('manager', 'coach')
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
  SELECT COALESCE(NULLIF(btrim(concat_ws(' ', first_name, last_name)), ''), email, 'Someone')
    INTO follower_name
  FROM public.user_profiles
  WHERE id = NEW.user_id;

  IF NEW.target_kind = 'team' THEN
    SELECT name INTO target_name FROM public.teams WHERE id = NEW.target_id;
    INSERT INTO public.notifications (user_id, kind, title, body, team_id, payload)
    SELECT staff.user_id,
           'follow',
           follower_name || ' followed ' || COALESCE(target_name, 'your team'),
           'Open the team to see who is following.',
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
           'Open the tournament to see who is following.',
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
