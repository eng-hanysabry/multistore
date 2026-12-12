import { Client } from 'pg';
import { applyMigration, poolAs, seedId, setupDatabase, superClient } from './harness';

/**
 * IP-8 admin role least privilege (independent review LOW-3, docs/ip8/IP8_security_review.md).
 *
 * The multistore_admin credential exists to be narrower than the owner role, so the grants it
 * holds are part of the security boundary. This suite applies every migration that grants to
 * that role, in order, ending with the least-privilege migration, then asserts:
 *
 * 1. The exact table-level grant set is what S1-S6 need and nothing more. A new GRANT to
 *    multistore_admin in any future migration fails this test until it is added here on purpose.
 * 2. users stays column-restricted: the admin surface reads id/email/status/created_at and must
 *    never be able to read password_hash.
 * 3. The revoke that matters most is real at the database, not only in the grant table: the
 *    admin credential cannot DELETE a membership, and the path the route actually uses
 *    (UPDATE memberships SET status) still works.
 * 4. The admin credential cannot read products, media_assets, categories, store_branding or
 *    favorites, and still can read and write the four tables its routes use.
 */

const ROLE = 'multistore_admin';

const MIGRATIONS = [
  '20261125000001_ip3_mail_and_health',
  '20261126160002_ip4_identity_tenancy',
  '20261127221500_ip5_catalog_and_media',
  '20261128120000_ip6_branding_and_contact',
  '20261128120001_ip6_favorites',
  '20261129150000_ip7_merchant_session_mode',
  '20261209170000_ip8_admin_foundation',
  '20261209190000_ip8_admin_least_privilege',
];

/** What S1-S6 need, and the route that needs it. Nothing else may appear. */
const EXPECTED_TABLE_GRANTS = [
  'admin_step_up:INSERT', // D3 step-up window
  'admin_step_up:SELECT', // D3 step-up window
  'audit_log:INSERT', // ADM-03 audit write
  'audit_log:SELECT', // S5, S6
  'memberships:INSERT', // S4 grant
  'memberships:SELECT', // S4 list
  'memberships:UPDATE', // S4 grant (upsert) and revoke (status -> REVOKED)
  'tenants:INSERT', // S2 create
  'tenants:SELECT', // S1 list/read, S3 target
  'tenants:UPDATE', // S3 set status
];

const TENANT = seedId(950);
const USER = seedId(951);
const MEMBERSHIP = seedId(952);

const asSuper = async <T>(fn: (c: Client) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const asAdmin = async <T>(fn: (c: Client) => Promise<T>): Promise<T> => {
  const pool = poolAs('multistore_admin');
  const c = await pool.connect();
  try {
    return await fn(c);
  } finally {
    c.release();
    await pool.end();
  }
};

const errorCode = async (fn: () => Promise<unknown>): Promise<string> => {
  try {
    await fn();
    return 'NO ERROR';
  } catch (e) {
    return (e as { code?: string }).code ?? String(e);
  }
};

describe('multistore_admin least privilege (review LOW-3)', () => {
  beforeAll(async () => {
    await setupDatabase();
    for (const dir of MIGRATIONS) await applyMigration(dir);
    await asSuper(async (c) => {
      await c.query(
        "INSERT INTO tenants (id, code, name, status) VALUES ($1, 'grant-tenant', 'Grant Tenant', 'ACTIVE')",
        [TENANT],
      );
      await c.query(
        "INSERT INTO users (id, email, password_hash, status, email_verified_at) VALUES ($1, 'grant@example.com', 'x', 'ACTIVE', now())",
        [USER],
      );
      await c.query(
        "INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES ($1,$2,$3,'MERCHANT','ACTIVE')",
        [MEMBERSHIP, TENANT, USER],
      );
    });
  }, 180_000);

  it('holds exactly the table privileges S1-S6 need, and no other', async () => {
    const rows = await asSuper(async (c) => {
      const r = await c.query<{ table_name: string; privilege_type: string }>(
        `SELECT table_name, privilege_type FROM information_schema.role_table_grants
         WHERE grantee = $1 AND table_schema = 'public'
         ORDER BY table_name, privilege_type`,
        [ROLE],
      );
      return r.rows;
    });
    const actual = rows.map((r) => `${r.table_name}:${r.privilege_type}`);
    expect(actual).toEqual(EXPECTED_TABLE_GRANTS);
    // Named explicitly so a regression reads as the finding it is.
    expect(actual.filter((g) => g.startsWith('memberships:DELETE'))).toEqual([]);
    for (const t of ['products', 'media_assets', 'categories', 'store_branding', 'favorites']) {
      expect(actual.filter((g) => g.startsWith(`${t}:`))).toEqual([]);
    }
  });

  it('keeps users column-restricted to the four columns the admin surface reads', async () => {
    const cols = await asSuper(async (c) => {
      const r = await c.query<{ column_name: string }>(
        `SELECT column_name FROM information_schema.column_privileges
         WHERE grantee = $1 AND table_name = 'users' AND privilege_type = 'SELECT'
         ORDER BY column_name`,
        [ROLE],
      );
      return r.rows.map((x) => x.column_name);
    });
    expect(cols).toEqual(['created_at', 'email', 'id', 'status']);
    // The table-level SELECT is absent, so an unlisted column is a privilege error, not a NULL.
    const denied = await asAdmin((c) =>
      errorCode(() => c.query('SELECT password_hash FROM users')),
    );
    expect(denied).toBe('42501');
  });

  it('cannot delete a membership, and the UPDATE the revoke route uses still works', async () => {
    const del = await asAdmin((c) =>
      errorCode(() => c.query('DELETE FROM memberships WHERE id = $1', [MEMBERSHIP])),
    );
    expect(del).toBe('42501');
    const still = await asSuper((c) =>
      c.query('SELECT status FROM memberships WHERE id = $1', [MEMBERSHIP]),
    );
    expect(still.rows[0]?.status).toBe('ACTIVE');

    const upd = await asAdmin((c) =>
      c.query("UPDATE memberships SET status = 'REVOKED' WHERE id = $1", [MEMBERSHIP]),
    );
    expect(upd.rowCount).toBe(1);
    const after = await asSuper((c) =>
      c.query('SELECT status FROM memberships WHERE id = $1', [MEMBERSHIP]),
    );
    expect(after.rows[0]?.status).toBe('REVOKED');
  });

  it('cannot read catalog, media, branding or favorites', async () => {
    for (const table of ['products', 'media_assets', 'categories', 'store_branding', 'favorites']) {
      const code = await asAdmin((c) => errorCode(() => c.query(`SELECT 1 FROM ${table} LIMIT 1`)));
      expect({ table, code }).toEqual({ table, code: '42501' });
    }
  });

  it('can still read tenants and write an audit row', async () => {
    const t = await asAdmin((c) =>
      c.query('SELECT id, status FROM tenants WHERE id = $1', [TENANT]),
    );
    expect(t.rowCount).toBe(1);
    const a = await asAdmin((c) =>
      c.query(
        "INSERT INTO audit_log (id, action, outcome) VALUES (gen_random_uuid(), 'admin.grants.probe', 'ALLOWED')",
      ),
    );
    expect(a.rowCount).toBe(1);
  });
});
