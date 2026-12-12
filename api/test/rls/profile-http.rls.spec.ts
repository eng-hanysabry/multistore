import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import argon2 from 'argon2';
import { Pool } from 'pg';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import {
  applyMigration,
  appDatabaseUrl,
  poolAs,
  run,
  seedId,
  setupDatabase,
  superClient,
} from './harness';

/**
 * C8 (baseline 18.2 C8, 20.1 "profile, settings"): GET /me and PATCH /me.
 *
 * Two things this file is careful about:
 * 1. Identity comes only from the token. No route accepts a user id, so the only way to test
 *    cross-user isolation meaningfully is at the database layer: the last two cases run the same
 *    statements the store runs, as multistore_app with app.user_id set to one customer, and show
 *    that the other customer's row is invisible and unwritable. A controller-level assertion
 *    would prove nothing, because the controller never passes an id at all.
 * 2. Validation is checked through the real HTTP path for each rule: wrong type, empty, over
 *    length and unsupported language, all of which must be the project's VALIDATION envelope.
 */

const JWT_SECRET = 'c8-profile-secret-0123456789abcdef';
const PW = 'profile-pw-123456';
const A_ID = seedId(800);
const B_ID = seedId(801);
const A_EMAIL = 'profile-a@example.com';
const B_EMAIL = 'profile-b@example.com';

let app: INestApplication;
let pool: Pool;

const su = async <T>(fn: (c: ReturnType<typeof superClient>) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const http = () => request(app.getHttpServer() as never);

const login = async (email: string): Promise<string> => {
  const res = await http().post('/auth/login').send({ email, password: PW }).expect(200);
  return res.body.accessToken as string;
};

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  await applyMigration('20261212120000_c8_profile_settings');
  const hash = await argon2.hash(PW);
  await su(async (c) => {
    for (const [id, email] of [
      [A_ID, A_EMAIL],
      [B_ID, B_EMAIL],
    ] as const) {
      await c.query(
        'INSERT INTO users (id, email, password_hash, status, email_verified_at) VALUES ($1,$2,$3,$4, now())',
        [id, email, hash, 'ACTIVE'],
      );
    }
  });
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'c8-profile-cron-secret-0123456789abcdef';
  delete process.env['GMAIL_CLIENT_ID'];
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
  pool = poolAs('multistore_app');
}, 90_000);

afterAll(async () => {
  await pool?.end();
  await app?.close();
});

beforeEach(async () => {
  await su((c) =>
    c.query("UPDATE users SET display_name = NULL, locale = 'en' WHERE id IN ($1,$2)", [
      A_ID,
      B_ID,
    ]),
  );
});

describe('C8 profile and settings over HTTP', () => {
  it('returns the caller profile with the defaults', async () => {
    const token = await login(A_EMAIL);
    const res = await http().get('/me').set('Authorization', `Bearer ${token}`).expect(200);
    expect(res.body).toEqual({ email: A_EMAIL, displayName: null, locale: 'en' });
  }, 40_000);

  it('updates the display name and the language, and the change persists', async () => {
    const token = await login(A_EMAIL);
    const patched = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: '  Asmaa  ', locale: 'ar' })
      .expect(200);
    // The name is trimmed on the way in.
    expect(patched.body).toEqual({ email: A_EMAIL, displayName: 'Asmaa', locale: 'ar' });

    const reread = await http().get('/me').set('Authorization', `Bearer ${token}`).expect(200);
    expect(reread.body).toEqual({ email: A_EMAIL, displayName: 'Asmaa', locale: 'ar' });

    const rows = await su(
      async (c) =>
        (await c.query('SELECT display_name, locale FROM users WHERE id = $1', [A_ID])).rows,
    );
    expect(rows[0]).toEqual({ display_name: 'Asmaa', locale: 'ar' });
  }, 40_000);

  it('clears the display name when null is sent', async () => {
    const token = await login(A_EMAIL);
    await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: 'Asmaa' })
      .expect(200);
    const cleared = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: null })
      .expect(200);
    expect(cleared.body.displayName).toBeNull();
  }, 40_000);

  it('rejects a display name that is not a string', async () => {
    const token = await login(A_EMAIL);
    const res = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: 12345 });
    expect(res.status).toBe(400);
    expect(res.body.code).toBe('VALIDATION');
  }, 40_000);

  it('rejects an empty or whitespace-only display name instead of clearing it', async () => {
    const token = await login(A_EMAIL);
    for (const displayName of ['', '   ']) {
      const res = await http()
        .patch('/me')
        .set('Authorization', `Bearer ${token}`)
        .send({ displayName });
      expect(res.status).toBe(400);
      expect(res.body.code).toBe('VALIDATION');
    }
    const rows = await su(
      async (c) => (await c.query('SELECT display_name FROM users WHERE id = $1', [A_ID])).rows,
    );
    expect(rows[0]).toEqual({ display_name: null });
  }, 40_000);

  it('rejects a display name over 80 characters', async () => {
    const token = await login(A_EMAIL);
    const res = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: 'x'.repeat(81) });
    expect(res.status).toBe(400);
    expect(res.body.code).toBe('VALIDATION');
  }, 40_000);

  it('rejects an unsupported language', async () => {
    const token = await login(A_EMAIL);
    const res = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ locale: 'fr' });
    expect(res.status).toBe(400);
    expect(res.body.code).toBe('VALIDATION');
  }, 40_000);

  it('rejects an unknown field rather than ignoring it', async () => {
    const token = await login(A_EMAIL);
    const res = await http()
      .patch('/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ isSuperAdmin: true });
    expect(res.status).toBe(400);
  }, 40_000);

  it('answers 401 without a token', async () => {
    const read = await http().get('/me');
    expect(read.status).toBe(401);
    expect(read.body.code).toBe('UNAUTHENTICATED');
    const write = await http().patch('/me').send({ locale: 'ar' });
    expect(write.status).toBe(401);
  }, 40_000);
});

describe('C8 ownership is enforced by RLS, not by the controller', () => {
  it('shows one customer only their own row', async () => {
    const visible = await run(pool, { role: 'CUSTOMER', user: A_ID }, async (q) => {
      const res = await q('SELECT id::text AS id FROM users ORDER BY id');
      return res.rows.map((r) => r['id']);
    });
    expect(visible).toEqual([A_ID]);
  }, 40_000);

  it("cannot update another customer's row", async () => {
    const affected = await run(pool, { role: 'CUSTOMER', user: A_ID }, async (q) => {
      const res = await q("UPDATE users SET display_name = 'hijacked' WHERE id = $1::uuid", [B_ID]);
      return res.rowCount;
    });
    expect(affected).toBe(0);
    const rows = await su(
      async (c) => (await c.query('SELECT display_name FROM users WHERE id = $1', [B_ID])).rows,
    );
    expect(rows[0]).toEqual({ display_name: null });
  }, 40_000);

  it('cannot escalate itself to super admin through the profile update path', async () => {
    // Two independent barriers: the application role has no column privilege on is_super_admin,
    // so the statement is refused outright, and the policy's WITH CHECK would refuse it anyway.
    // The database refusing the statement is the stronger result, so that is what is asserted.
    await expect(
      run(pool, { role: 'CUSTOMER', user: A_ID }, async (q) =>
        q('UPDATE users SET is_super_admin = true WHERE id = $1::uuid', [A_ID]),
      ),
    ).rejects.toThrow(/permission denied/i);
    const rows = await su(
      async (c) => (await c.query('SELECT is_super_admin FROM users WHERE id = $1', [A_ID])).rows,
    );
    expect(rows[0]).toEqual({ is_super_admin: false });
  }, 40_000);
});
