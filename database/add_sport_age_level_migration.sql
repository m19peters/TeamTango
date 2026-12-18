-- Let teams store each sport's own age and level labels.
-- Existing rows keep their current values. The old shared skill check is removed
-- so labels such as AAA, Division I, and High remain valid.

ALTER TABLE public.teams
  ALTER COLUMN age_group TYPE VARCHAR(40);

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

ALTER TABLE public.teams
  ALTER COLUMN skill_level TYPE VARCHAR(40);
