-- IP-7 Backend Prerequisites (B1 + B2): session mode and the narrow merchant reads.
-- LOCAL ONLY: authored for the local/test database; NOT applied to any real Supabase
-- project. Applied by multistore_owner only, never postgres or service_role.
-- Authorization: Telegram 35292007 series (29 Nov 2026), decisions D1/D2 (explicit
-- Customer/Merchant mode, persisted per session) and D4 (GET /me/merchant/tenants).
-- No seeds here. No historical migration is modified.
--
-- Rollback: DROP POLICY tenants_merchant_member_read ON tenants;
-- DROP POLICY membership_guest_mode_check ON memberships;
-- ALTER TABLE sessions DROP COLUMN mode. Existing sessions are untouched except for
-- losing the mode column (every session then behaves as CUSTOMER again).

-- 1. Session mode (B1). Existing (IP-6) sessions default to CUSTOMER, so they keep
--    refreshing as CUSTOMER. The CHECK allows exactly the two approved modes, never
--    SUPER_ADMIN or any other role. The app role has no UPDATE grant on this column
--    (UPDATE is limited to revoked_at and revoked_reason), so a session's mode is fixed
--    at creation.
ALTER TABLE sessions ADD COLUMN mode text NOT NULL DEFAULT 'CUSTOMER'
  CHECK (mode IN ('CUSTOMER','MERCHANT'));

-- 2. Merchant-mode check at login and refresh (B1). The login/refresh transaction runs
--    as GUEST with app.user_id set only after the credentials or the refresh token were
--    verified. This policy lets that context see ONLY the authenticated user's own
--    ACTIVE MERCHANT membership rows, nothing else.
CREATE POLICY membership_guest_mode_check ON memberships FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) = 'GUEST'
  AND user_id = NULLIF(current_setting('app.user_id', true), '')::uuid
  AND role = 'MERCHANT' AND status = 'ACTIVE');

-- 3. Narrow tenant read for the merchant's own stores (B1 mode check and B2 listing).
--    Only ACTIVE tenants, only where the current user holds an ACTIVE MERCHANT
--    membership. It does not use app.tenant_id, so it works without a tenant context,
--    and it never exposes a tenant the user has no active membership in. The EXISTS
--    reads memberships under its own RLS (membership_self for MERCHANT,
--    membership_guest_mode_check for GUEST), which are both limited to the same user.
CREATE POLICY tenants_merchant_member_read ON tenants FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) IN ('GUEST','MERCHANT')
  AND status = 'ACTIVE'
  AND EXISTS (SELECT 1 FROM memberships m
              WHERE m.tenant_id = tenants.id
                AND m.user_id = NULLIF(current_setting('app.user_id', true), '')::uuid
                AND m.role = 'MERCHANT' AND m.status = 'ACTIVE'));
