-- C8 (baseline 18.2, 20.1): Customer profile and settings.
--
-- Two fields on the existing users row, both optional on read and constrained on write:
--   display_name  the name the Customer chooses to show; NULL means "not set".
--   locale        the app language the Customer picked; constrained to the two languages
--                 Phase 1 supports (4.5: Arabic RTL and English LTR), defaulting to English.
--
-- No new table and no new policy: the existing user_self SELECT and user_self_update policies
-- already restrict both operations to the caller's own row, keyed on app.user_id, and the
-- UPDATE policy's WITH CHECK forbids touching is_super_admin. Nothing here widens that.
--
-- Rollback:
--   ALTER TABLE users DROP CONSTRAINT users_display_name_length;
--   ALTER TABLE users DROP CONSTRAINT users_locale_check;
--   ALTER TABLE users DROP COLUMN display_name;
--   ALTER TABLE users DROP COLUMN locale;

ALTER TABLE users ADD COLUMN display_name text;
ALTER TABLE users ADD COLUMN locale text NOT NULL DEFAULT 'en';

-- A display name is either absent or a real name: no empty string, no unbounded text.
ALTER TABLE users ADD CONSTRAINT users_display_name_length
  CHECK (display_name IS NULL OR char_length(btrim(display_name)) BETWEEN 1 AND 80);

-- The only two languages Phase 1 ships. A new language is a new migration and a spec change.
ALTER TABLE users ADD CONSTRAINT users_locale_check CHECK (locale IN ('ar', 'en'));

-- The application role may update exactly these columns on its own row: the two profile fields
-- and the timestamp. Column-level grants are the narrowest thing that makes the feature work, and
-- the user_self_update policy still decides which row. Without this the PATCH would fail with a
-- permission error rather than a policy decision, which would hide the real boundary.
GRANT UPDATE (display_name, locale, updated_at) ON users TO multistore_app;
