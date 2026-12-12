-- IP-8 least privilege: narrow the multistore_admin role to what the admin surface uses.
-- Applied by multistore_owner only, never postgres or service_role.
-- LOCAL ONLY: authored for the local/test database; not applied to any real Supabase project.
--
-- Why: the independent security review (docs/ip8/IP8_security_review.md, LOW-3) found grants on
-- the privileged admin role that no IP-8 operation exercises. The admin connection exists to be
-- narrower than the owner role; a grant nothing uses is only blast radius if ADMIN_DATABASE_URL
-- leaks. This migration revokes exactly those grants and nothing else.
--
-- What the admin role keeps, and the operation that needs it (checked against every admin route,
-- S1-S6):
--   tenants        SELECT, INSERT, UPDATE   S1 list/read, S2 create, S3 set status
--   users          SELECT (id, email, status, created_at)   S4 member list, guard identity
--   memberships    SELECT, INSERT, UPDATE   S4 grant (INSERT/UPDATE) and list (SELECT)
--   audit_log      SELECT, INSERT           S5/S6 read, ADM-03 write
--   admin_step_up  SELECT, INSERT           D3 password re-entry window (a step-up row is
--                           inserted once and read until it expires; nothing updates it, and
--                           the grant table has never carried UPDATE on this table)
--
-- What this migration removes:
--   memberships    DELETE   No admin code path deletes a membership. Revoke is UPDATE
--                           memberships SET status = 'REVOKED'; a DELETE would destroy the
--                           audit trail the row exists to keep.
--   categories     SELECT   Granted by IP-5 for a "read-only operational inspection" that was
--   products       SELECT   never built and that no IP-8 route uses. S1-S3 read tenants only;
--   media_assets   SELECT   S4 reads users and memberships; S5/S6 read audit_log and the health
--                           ports. Re-grant per table if a later milestone adds such a screen,
--                           with the operation named in that migration.
--   store_branding SELECT   Same reasoning (IP-6 grant, no admin path reads branding).
--   favorites      SELECT   Same reasoning (IP-6 grant, no admin path reads favorites).
--
-- No RLS policy is dropped: the policies on those tables are written FOR ALL TO multistore_admin,
-- and a policy without the table privilege grants nothing. Behaviour of every route is unchanged;
-- the RLS suites and the admin HTTP suite are the proof.

REVOKE DELETE ON memberships FROM multistore_admin;

-- The five catalog/branding/favorites grants were made by IP-5 and IP-6, so this migration has to
-- be applicable on a database where those tables exist and on one where they do not yet (a suite
-- that applies IP-4 alone, for instance). Guarding on the table's presence keeps it idempotent in
-- shape without weakening it: wherever the table exists, the grant goes.
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['categories', 'products', 'media_assets', 'store_branding', 'favorites']
  LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('REVOKE SELECT ON %I FROM multistore_admin', t);
    END IF;
  END LOOP;
END $$;
