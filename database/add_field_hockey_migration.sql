-- Add Field Hockey to an existing sports table that already has the original eight sports.
-- Safe to re-run: the unique name constraint skips a duplicate row.

INSERT INTO public.sports (name)
VALUES ('Field Hockey')
ON CONFLICT (name) DO NOTHING;
