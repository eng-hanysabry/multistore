-- IP-6 Backend Mini-Batch Step 3: customer favorites (J4 / STM-03).
-- Applied by multistore_owner only, never postgres or service_role.
-- Authorization: Telegram 32168586/32168591/32168596 (28 Nov 2026), approved D5:
-- Customer-only access in Phase 1; no Merchant visibility, no aggregate counts,
-- no Guest access. No database UUID defaults (project policy). No seeds here.
--
-- Rollback: DROP TABLE favorites (policies, indexes and constraints go with it).

CREATE TABLE favorites (
  id uuid PRIMARY KEY,
  tenant_id uuid NOT NULL REFERENCES tenants(id),
  user_id uuid NOT NULL REFERENCES users(id),
  product_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (tenant_id, product_id) REFERENCES products (tenant_id, id) ON DELETE RESTRICT
);
-- One favorite per (tenant, customer, product); also the idempotent-add anchor.
CREATE UNIQUE INDEX favorites_tenant_user_product_key ON favorites (tenant_id, user_id, product_id);
CREATE UNIQUE INDEX favorites_tenant_id_id_key ON favorites (tenant_id, id);
CREATE INDEX favorites_user_list_idx ON favorites (tenant_id, user_id, created_at, product_id);

ALTER TABLE favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE favorites FORCE ROW LEVEL SECURITY;

REVOKE ALL ON favorites FROM PUBLIC;

DO $rev$
DECLARE r text;
BEGIN
  FOR r IN SELECT rolname FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') LOOP
    EXECUTE format('REVOKE ALL ON favorites FROM %I', r);
  END LOOP;
END $rev$;

-- Application role: read/add/remove only (no UPDATE; a favorite is never edited).
GRANT SELECT, INSERT, DELETE ON favorites TO multistore_app;
GRANT SELECT ON favorites TO multistore_admin;

-- D5: Customer sees and manages ONLY their own rows in the resolved tenant.
-- No GUEST policy (Guests cannot access favorites), no MERCHANT policy (Phase 1
-- privacy), no cross-customer visibility even inside one tenant.
CREATE POLICY favorites_customer_select ON favorites FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) = 'CUSTOMER'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
  AND user_id = NULLIF(current_setting('app.user_id', true), '')::uuid);
CREATE POLICY favorites_customer_insert ON favorites FOR INSERT TO multistore_app WITH CHECK (
  current_setting('app.role', true) = 'CUSTOMER'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
  AND user_id = NULLIF(current_setting('app.user_id', true), '')::uuid);
CREATE POLICY favorites_customer_delete ON favorites FOR DELETE TO multistore_app USING (
  current_setting('app.role', true) = 'CUSTOMER'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
  AND user_id = NULLIF(current_setting('app.user_id', true), '')::uuid);
CREATE POLICY favorites_admin_select ON favorites FOR SELECT TO multistore_admin USING (true);
CREATE POLICY favorites_owner_select ON favorites FOR SELECT TO multistore_owner USING (true);
