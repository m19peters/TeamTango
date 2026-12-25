-- Coaches and managers can mark a team inactive or reactivate it.
-- Safe to re-run.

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
