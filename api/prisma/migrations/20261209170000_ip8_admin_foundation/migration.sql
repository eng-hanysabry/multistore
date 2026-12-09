-- IP-8 Super Admin backend foundation (spec v4.9 sections 6.6, 6.7, 19.1-19.5, 21.2 IP-8).
-- Applied by multistore_owner only, never postgres or service_role.
-- LOCAL ONLY: authored for the local/test database; not applied to any real Supabase project.
--
-- Authorization: the execution plan's Phase 2 batches 1-3 (Admin foundation, S1-S4, D3 step-up)
-- as approved by the user's "نفذ". No historical migration is modified.
--
-- What this migration adds, and why each part is needed:
--
-- 1. sessions.mode may now be SUPER_ADMIN. Spec 6.6 point 2 requires a SuperAdminGuard that
--    checks the role in the verified token, and 6.6 point 3 says such a token "can only be
--    issued by the login flow to a user whose database flag is set". A session therefore has
--    to be able to carry that role; IP-7's CHECK allowed only CUSTOMER and MERCHANT. The mode
--    is still never client-selectable: the login DTO accepts only CUSTOMER and MERCHANT and
--    the server assigns SUPER_ADMIN from users.is_super_admin (auth-service).
--
-- 2. Two self-read policies for multistore_app so the Super Admin guard and the D3 step-up
--    endpoint can read the caller's OWN row under a SUPER_ADMIN context. Without them the
--    existing self-read policies (user_self, session_self) match no row for that role and the
--    guard would fail closed for a legitimate Super Admin. Both are scoped to
--    id/user_id = app.user_id, exactly like the CUSTOMER/MERCHANT self-reads they mirror; no
--    other row and no other user is reachable.
--
--    The guard reads through the ordinary runtime connection on purpose: an authorization
--    check must not depend on the privileged admin connection, so an unauthenticated or
--    invalid request can be refused without touching the admin database at all (6.4 "no
--    ordinary API request can reach the Super Admin database connection").
--
-- 3. admin_step_up holds the D3 step-up state (password re-entry, five-minute window). It is
--    server-side state, not a cookie or a claim, so the window is enforced by trusted code and
--    cannot be replayed by another account: a row is keyed by (user_id, session_id) and the
--    CHECK forbids any window longer than five minutes. Only multistore_admin can read or
--    write it; multistore_app has no grant, and the password verification that precedes the
--    write happens on the ordinary connection because ADM-05 forbids the admin role any grant
--    on password hashes.
--
-- 4. audit_log.outcome gains FAILED, so an admin operation that was authorized but failed
--    (a database error, an unexpected state) is distinguishable from a DENIED call. The plan's
--    batch 2 requires the audit record to distinguish successful, denied and failed operations.
--
-- Rollback:
--   ALTER TABLE audit_log DROP CONSTRAINT audit_log_outcome_check;
--   ALTER TABLE audit_log ADD CONSTRAINT audit_log_outcome_check CHECK (outcome IN ('ALLOWED','REJECTED'));
--   DROP TABLE admin_step_up;
--   DROP POLICY session_super_admin_self ON sessions;
--   DROP POLICY user_super_admin_self ON users;
--   ALTER TABLE sessions DROP CONSTRAINT sessions_mode_check;
--   ALTER TABLE sessions ADD CONSTRAINT sessions_mode_check CHECK (mode IN ('CUSTOMER','MERCHANT'));

-- 1. Session mode: SUPER_ADMIN is now a storable role, never a requestable one.
ALTER TABLE sessions DROP CONSTRAINT sessions_mode_check;
ALTER TABLE sessions ADD CONSTRAINT sessions_mode_check
  CHECK (mode IN ('CUSTOMER','MERCHANT','SUPER_ADMIN'));

-- 2. Own-row reads for a SUPER_ADMIN context (mirror of user_self / session_self).
CREATE POLICY user_super_admin_self ON users FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) = 'SUPER_ADMIN'
  AND id = NULLIF(current_setting('app.user_id', true), '')::uuid);
CREATE POLICY session_super_admin_self ON sessions FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) = 'SUPER_ADMIN'
  AND user_id = NULLIF(current_setting('app.user_id', true), '')::uuid);

-- 3. D3 step-up state. Five minutes is the approved window (D3); the CHECK makes a longer
--    window impossible even for a buggy or malicious writer.
CREATE TABLE admin_step_up (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id),
  session_id uuid NOT NULL REFERENCES sessions(id),
  verified_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  CHECK (expires_at > verified_at),
  CHECK (expires_at <= verified_at + interval '5 minutes')
);
CREATE INDEX admin_step_up_lookup_idx ON admin_step_up (user_id, session_id, expires_at DESC);

ALTER TABLE admin_step_up ENABLE ROW LEVEL SECURITY;
ALTER TABLE admin_step_up FORCE ROW LEVEL SECURITY;
REVOKE ALL ON admin_step_up FROM PUBLIC;

-- Only the admin role may read or write step-up state; the app role has no grant at all.
GRANT SELECT, INSERT ON admin_step_up TO multistore_admin;

CREATE POLICY step_up_admin_all ON admin_step_up FOR ALL TO multistore_admin
  USING (true) WITH CHECK (true);

-- FORCE RLS binds the owner too: the reviewed owner-only prune of expired rows needs both
-- policies. Rows are kept for a day after expiry so a review can see recent step-ups.
CREATE POLICY step_up_owner_select ON admin_step_up FOR SELECT TO multistore_owner USING (true);
CREATE POLICY step_up_owner_prune ON admin_step_up FOR DELETE TO multistore_owner
  USING (expires_at < now() - interval '1 day');

-- 4. Audit outcome vocabulary: successful, denied and failed are distinct.
ALTER TABLE audit_log DROP CONSTRAINT audit_log_outcome_check;
ALTER TABLE audit_log ADD CONSTRAINT audit_log_outcome_check
  CHECK (outcome IN ('ALLOWED','REJECTED','FAILED'));
