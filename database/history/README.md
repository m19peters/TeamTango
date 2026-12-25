# Historical database scripts

These files are the earlier setup and migration scripts. They are kept so older change notes still have a source.

New projects, and the current shared database, use `database/schema.sql` only. That file is the one idempotent setup script. It creates missing objects, replaces policies, and does not wipe team, tournament, or account data.

Do not apply the files in this folder to bring a database up to date. Running an old migration after `schema.sql` can recreate objects the current schema already owns, or apply an older column shape.

Cleanup and seed live in `scripts/cleanup-test-data.mjs` and `scripts/seed-hockey-data.mjs`. Those scripts change data. They do not replace `schema.sql`.
