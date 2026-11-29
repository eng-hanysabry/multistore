-- IP-6 Backend Mini-Batch Step 2: store branding (D1) + contact_details (J7).
-- Applied by multistore_owner only, never postgres or service_role.
-- Authorization: Telegram 32168586/32168591/32168596 (28 Nov 2026), approved decisions
-- D1-D8. No database UUID defaults (project policy). No seeds here: test data is loaded
-- by the test harness, never by the migration.
--
-- Rollback: DROP TABLE store_branding (policies and indexes go with it);
-- ALTER TABLE tenants DROP COLUMN contact_details. No existing data is touched, so
-- rollback loses only the new tables/column.

CREATE TABLE store_branding (
  tenant_id uuid PRIMARY KEY REFERENCES tenants(id),
  display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 200),
  primary_color char(7) NOT NULL CHECK (primary_color ~ '^#[0-9A-Fa-f]{6}$'),
  secondary_color char(7) CHECK (secondary_color IS NULL OR secondary_color ~ '^#[0-9A-Fa-f]{6}$'),
  logo_media_id uuid,
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (tenant_id, logo_media_id) REFERENCES media_assets (tenant_id, id) ON DELETE RESTRICT
);

ALTER TABLE tenants ADD COLUMN contact_details jsonb
  CHECK (contact_details IS NULL OR
         (jsonb_typeof(contact_details) = 'object'
          AND contact_details - 'phone' - 'whatsapp' - 'email' = '{}'::jsonb));

ALTER TABLE store_branding ENABLE ROW LEVEL SECURITY;
ALTER TABLE store_branding FORCE ROW LEVEL SECURITY;

REVOKE ALL ON store_branding FROM PUBLIC;

-- Supabase's platform roles exist on the real project but not in a vanilla CI database:
-- revoke per existing role only, so the same migration applies in both.
DO $rev$
DECLARE r text;
BEGIN
  FOR r IN SELECT rolname FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') LOOP
    EXECUTE format('REVOKE ALL ON store_branding FROM %I', r);
  END LOOP;
END $rev$;

GRANT SELECT, INSERT, UPDATE, DELETE ON store_branding TO multistore_app;
GRANT SELECT ON store_branding TO multistore_admin;

-- Public read: GUEST/CUSTOMER, resolved tenant only, and only while the tenant is
-- ACTIVE (draft/suspended stores show nothing, per the G-note draft rule).
CREATE POLICY store_branding_public_read ON store_branding FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) IN ('GUEST','CUSTOMER')
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
  AND EXISTS (SELECT 1 FROM tenants t WHERE t.id = store_branding.tenant_id AND t.status = 'ACTIVE'));
CREATE POLICY store_branding_merchant_select ON store_branding FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) = 'MERCHANT'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid);
CREATE POLICY store_branding_merchant_insert ON store_branding FOR INSERT TO multistore_app WITH CHECK (
  current_setting('app.role', true) = 'MERCHANT'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid);
CREATE POLICY store_branding_merchant_update ON store_branding FOR UPDATE TO multistore_app
  USING (current_setting('app.role', true) = 'MERCHANT'
         AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid)
  WITH CHECK (current_setting('app.role', true) = 'MERCHANT'
              AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid);
CREATE POLICY store_branding_merchant_delete ON store_branding FOR DELETE TO multistore_app USING (
  current_setting('app.role', true) = 'MERCHANT'
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid);
CREATE POLICY store_branding_admin_select ON store_branding FOR SELECT TO multistore_admin USING (true);
CREATE POLICY store_branding_owner_select ON store_branding FOR SELECT TO multistore_owner USING (true);

-- J7/D3: a merchant may update ONLY contact_details (+ its updated_at) on their own
-- ACTIVE tenant, never any other tenant field. Column-level grants own the field
-- boundary (RLS cannot restrict columns); the policy owns the row boundary.
GRANT UPDATE (contact_details, updated_at) ON tenants TO multistore_app;
CREATE POLICY tenants_merchant_contact_update ON tenants FOR UPDATE TO multistore_app
  USING (current_setting('app.role', true) = 'MERCHANT'
         AND id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
         AND status = 'ACTIVE')
  WITH CHECK (current_setting('app.role', true) = 'MERCHANT'
              AND id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
              AND status = 'ACTIVE');

-- D2: public read of ACTIVE STORE_LOGO assets of ACTIVE tenants only (the existing
-- media_public_read policy covers PRODUCT_IMAGE of published products only).
CREATE POLICY media_logo_public_read ON media_assets FOR SELECT TO multistore_app USING (
  current_setting('app.role', true) IN ('GUEST','CUSTOMER')
  AND tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::uuid
  AND kind = 'STORE_LOGO' AND status = 'ACTIVE'
  AND EXISTS (SELECT 1 FROM tenants t WHERE t.id = media_assets.tenant_id AND t.status = 'ACTIVE'));
