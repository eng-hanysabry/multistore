import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import argon2 from 'argon2';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import {
  ADMIN_ROUTE_INVENTORY,
  adminRouteKey,
  type AdminRouteSpec,
} from '../../src/modules/admin/domain/admin-route-inventory';
import { configureApp } from '../../src/common/http/configure-app';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * IP-8 admin surface over real HTTP against real PostgreSQL with RLS on (spec 6.6, 19.3-19.5,
 * ADM-01..06). What this proves, and why each part matters:
 *
 * - The guard chain on every /admin/* route: no token is 401, a non-admin token is 403, and a
 *   refused call still writes exactly one REJECTED audit row (ADM-03).
 * - The database re-check on every request: flipping users.is_super_admin off, disabling the
 *   account or revoking the session stops the call inside the access token's lifetime, without
 *   waiting for the token to expire.
 * - D3: S3 and S4 refuse with STEP_UP_REQUIRED until the password is re-entered, and the window
 *   is the caller's own session, not a shared flag.
 * - S1/S2/S4/S5 read and write through the admin credential; S5 never returns the detail column.
 * - S6 answers without calling Gmail.
 *
 * The app runs with ADMIN_DATABASE_URL pointing at the same test database as multistore_admin,
 * which is the local test database the approved plan allows; no production credential is used.
 */

const JWT_SECRET = 'ip8-admin-http-secret-0123456789abcdef';
const ADMIN_PW = 'admin-pw-123456';
const ADMIN_EMAIL = 'super@example.com';
const MERCHANT_EMAIL = 'merchant@example.com';
const ADMIN_ID = seedId(900);
const MERCHANT_ID = seedId(901);
const ROLE_PW = 'rls-harness-test-only';

let app: INestApplication;
let adminHash: string;
let merchantHash: string;

const su = async <T>(fn: (c: ReturnType<typeof superClient>) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const adminDatabaseUrl = (): string => {
  const host = process.env['PGHOST'] ?? '/tmp/pgdata';
  return `postgresql://multistore_admin:${ROLE_PW}@localhost:${process.env['PGPORT'] ?? 5432}/${process.env['PGDATABASE'] ?? 'postgres'}?host=${encodeURIComponent(host)}&connection_limit=2`;
};

const http = () => request(app.getHttpServer() as never);

const seedUsers = async (): Promise<void> => {
  await su(async (c) => {
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [ADMIN_ID, ADMIN_EMAIL, adminHash, 'ACTIVE', true],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [MERCHANT_ID, MERCHANT_EMAIL, merchantHash, 'ACTIVE', false],
    );
  });
};

const login = async (
  email: string,
  password: string,
): Promise<{ token: string; refresh: string }> => {
  const res = await http().post('/auth/login').send({ email, password }).expect(200);
  return { token: res.body.accessToken as string, refresh: res.body.refreshToken as string };
};

const auditRows = async (): Promise<Record<string, unknown>[]> =>
  su(
    async (c) =>
      (
        await c.query(
          'SELECT action, outcome, actor_user_id, tenant_id, request_id, detail FROM audit_log ORDER BY occurred_at ASC',
        )
      ).rows,
  );

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  await applyMigration('20261209170000_ip8_admin_foundation');
  // The production grant set, not the pre-review one: every route below runs with the
  // least-privilege grants the review asked for (review LOW-5).
  await applyMigration('20261209190000_ip8_admin_least_privilege');
  adminHash = await argon2.hash(ADMIN_PW);
  merchantHash = await argon2.hash('merchant-pw-123456');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['ADMIN_DATABASE_URL'] = adminDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'ip8-admin-cron-secret-0123456789abcdef';
  delete process.env['GMAIL_CLIENT_ID'];
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
}, 60_000);

afterAll(async () => {
  await app?.close();
});

beforeEach(async () => {
  await su((c) =>
    c.query(
      'TRUNCATE tenants, users, memberships, auth_codes, sessions, refresh_tokens, audit_log, email_outbox, admin_step_up CASCADE',
    ),
  );
  await seedUsers();
});

describe('IP-8 admin authorization boundary (6.6, 19.4)', () => {
  it('no token is 401 at the global guard, before the admin boundary is reached', async () => {
    const res = await http().get('/admin/tenants').expect(401);
    expect(res.body.code).toBe('UNAUTHENTICATED');
    // Known limitation, recorded rather than papered over: the global JwtAuthGuard refuses an
    // unauthenticated request before any route guard runs, so no admin audit row is written for
    // it. Auditing every anonymous 401 would make audit_log an unauthenticated write target,
    // which is why the throttle guard sits first. Every attributable refusal (below) is audited.
    expect(await auditRows()).toEqual([]);
  }, 20_000);

  it('a verified non-admin token is 403 on every admin route, and each refusal is audited', async () => {
    const { token } = await login(MERCHANT_EMAIL, 'merchant-pw-123456');
    for (const [method, path] of [
      ['get', '/admin/tenants'],
      ['post', '/admin/tenants'],
      ['get', '/admin/audit-log'],
      ['get', '/admin/status'],
      ['post', '/admin/step-up'],
    ] as const) {
      const res = await (
        method === 'get'
          ? http().get(path).set('Authorization', `Bearer ${token}`)
          : http().post(path).set('Authorization', `Bearer ${token}`).send({})
      ).expect(403);
      expect(res.body.code).toBe('FORBIDDEN');
    }
    const rows = await auditRows();
    expect(rows.every((r) => r['outcome'] === 'REJECTED')).toBe(true);
    expect(rows.every((r) => r['actor_user_id'] === MERCHANT_ID)).toBe(true);
    expect(rows.map((r) => r['action'])).toEqual([
      'ADMIN_TENANT_LIST',
      'ADMIN_TENANT_CREATE',
      'ADMIN_AUDIT_READ',
      // S6 is not audited on success (spec 19.3), but a refusal is recorded under its own action
      // name so the S5 filter can select it (19.4 rule 9).
      'ADMIN_STATUS_READ',
      'ADMIN_STEP_UP',
    ]);
    // The request id in the body is the one stored on the row, so a refusal can be traced.
    const last = rows[rows.length - 1];
    expect(last?.['request_id']).toBeTruthy();
  }, 30_000);

  it('a Super Admin reads tenants, creates one, and each allowed call is audited', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const empty = await http()
      .get('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    expect(empty.body).toEqual({ items: [], nextCursor: null });

    const created = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: 'acme-store', name: 'Acme Store' })
      .expect(201);
    expect(created.body.code).toBe('acme-store');
    expect(created.body.status).toBe('ACTIVE');

    const listed = await http()
      .get('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    expect(listed.body.items).toHaveLength(1);
    expect(listed.body.items[0].id).toBe(created.body.id);

    const rows = await auditRows();
    const allowed = rows.filter((r) => r['outcome'] === 'ALLOWED');
    expect(allowed.map((r) => r['action'])).toEqual([
      'ADMIN_TENANT_LIST',
      'ADMIN_TENANT_CREATE',
      'ADMIN_TENANT_LIST',
    ]);
    expect(allowed.every((r) => r['actor_user_id'] === ADMIN_ID)).toBe(true);
    expect(allowed[1]?.['tenant_id']).toBe(created.body.id);
    // The audit detail carries no body, no name and no credential.
    expect(JSON.stringify(rows)).not.toContain(ADMIN_PW);
    expect(JSON.stringify(rows)).not.toContain('Acme Store');
  }, 30_000);

  it('a duplicate code is 409 and the rejected attempt is audited', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const body = { code: 'acme-store', name: 'Acme Store' };
    await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send(body)
      .expect(201);
    const dup = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send(body)
      .expect(409);
    expect(dup.body.code).toBe('CONFLICT');
    const rejected = (await auditRows()).filter((r) => r['outcome'] === 'REJECTED');
    expect(rejected).toHaveLength(1);
    expect(rejected[0]?.['action']).toBe('ADMIN_TENANT_CREATE');
  }, 30_000);

  it('a malformed body is 400 and still audited as REJECTED (ADM-03)', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const res = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: 'acme-store', name: 'Acme', tenantId: seedId(1) })
      .expect(400);
    expect(res.body.code).toBe('VALIDATION');
    const rows = await auditRows();
    expect(rows).toHaveLength(1);
    expect(rows[0]?.['outcome']).toBe('REJECTED');
    expect(JSON.stringify(rows[0])).not.toContain(seedId(1));
  }, 30_000);

  it('revoking the flag, disabling the account or revoking the session stops the next call', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    await http().get('/admin/tenants').set('Authorization', `Bearer ${token}`).expect(200);

    // The trigger forbids the flag change through application roles, which is the point of the
    // trigger. The approved manual step runs outside them, so the test lifts the trigger for the
    // two statements that stand in for that step and puts it straight back.
    const flipFlag = async (value: boolean): Promise<void> =>
      su(async (c) => {
        await c.query('ALTER TABLE users DISABLE TRIGGER users_protect_sensitive_trg');
        try {
          await c.query('UPDATE users SET is_super_admin = $1 WHERE id = $2', [value, ADMIN_ID]);
        } finally {
          await c.query('ALTER TABLE users ENABLE TRIGGER users_protect_sensitive_trg');
        }
      });
    await flipFlag(false);
    await http().get('/admin/tenants').set('Authorization', `Bearer ${token}`).expect(403);
    await flipFlag(true);
    await http().get('/admin/tenants').set('Authorization', `Bearer ${token}`).expect(200);

    const flipStatus = async (value: string): Promise<void> =>
      su(async (c) => {
        await c.query('ALTER TABLE users DISABLE TRIGGER users_protect_sensitive_trg');
        try {
          await c.query('UPDATE users SET status = $1 WHERE id = $2', [value, ADMIN_ID]);
        } finally {
          await c.query('ALTER TABLE users ENABLE TRIGGER users_protect_sensitive_trg');
        }
      });
    await flipStatus('DISABLED');
    await http().get('/admin/tenants').set('Authorization', `Bearer ${token}`).expect(403);
    await flipStatus('ACTIVE');

    // The access token stays a valid JWT, so the global guard still admits it: the admin
    // boundary's own session re-read is what refuses a revoked session, with 403.
    await su((c) =>
      c.query('UPDATE sessions SET revoked_at = now() WHERE user_id = $1', [ADMIN_ID]),
    );
    await http().get('/admin/tenants').set('Authorization', `Bearer ${token}`).expect(403);
  }, 40_000);

  it('refuses a Customer token on the admin routes it is tried against, with one audited refusal per call', async () => {
    const customerId = seedId(980);
    const hash = await argon2.hash('customer-pw-123456');
    await su((c) =>
      c.query(
        'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
        [customerId, 'customer@example.com', hash, 'ACTIVE', false],
      ),
    );
    // No membership row exists, so this sign-in issues a CUSTOMER token (ADM-01, STM-15).
    const customer = await login('customer@example.com', 'customer-pw-123456');

    for (const route of ['/admin/tenants', '/admin/audit-log']) {
      const res = await http().get(route).set('Authorization', `Bearer ${customer.token}`);
      expect(res.status).toBe(403);
      expect(res.body.code).toBe('FORBIDDEN');
    }

    const rows = await auditRows();
    expect(rows).toHaveLength(2);
    for (const row of rows) {
      expect(row['outcome']).toBe('REJECTED');
      expect(row['actor_user_id']).toBe(customerId);
    }
    expect(rows.filter((row) => row['outcome'] === 'ALLOWED')).toHaveLength(0);
  }, 30_000);

  it('refuses a validly signed SUPER_ADMIN claim for a user with no admin grant, at the database re-check', async () => {
    const customerId = seedId(981);
    const sessionId = seedId(982);
    const hash = await argon2.hash('customer-pw-123456');
    await su(async (c) => {
      await c.query(
        'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
        [customerId, 'claimant@example.com', hash, 'ACTIVE', false],
      );
      // A real, live session, so the refusal cannot be the expired-session branch.
      await c.query(
        "INSERT INTO sessions (id, user_id, expires_at, mode) VALUES ($1,$2, now() + interval '1 hour', 'CUSTOMER')",
        [sessionId, customerId],
      );
    });
    // The signature is genuine: this is a token the signer would issue, carrying a role claim the
    // database does not support. Signature verification is not weakened anywhere (STM-17).
    const forgedClaim = await new JwtAccessTokenSigner(JWT_SECRET).sign(
      customerId,
      'SUPER_ADMIN' as never,
      sessionId,
    );

    const res = await http().get('/admin/tenants').set('Authorization', `Bearer ${forgedClaim}`);
    expect(res.status).toBe(403);
    expect(res.body.code).toBe('FORBIDDEN');
    expect(res.body).not.toHaveProperty('items');

    const rows = await auditRows();
    expect(rows).toHaveLength(1);
    expect(rows[0]?.['outcome']).toBe('REJECTED');
    expect(rows[0]?.['actor_user_id']).toBe(customerId);
    expect(rows.filter((row) => row['outcome'] === 'ALLOWED')).toHaveLength(0);
  }, 30_000);

  it('S3 needs step-up: 403 STEP_UP_REQUIRED, then the same call succeeds after the password', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const tenant = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: 'acme-store', name: 'Acme Store' })
      .expect(201);

    const refused = await http()
      .patch(`/admin/tenants/${tenant.body.id}`)
      .set('Authorization', `Bearer ${token}`)
      .send({ status: 'SUSPENDED' })
      .expect(403);
    expect(refused.body.code).toBe('STEP_UP_REQUIRED');

    const wrong = await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${token}`)
      .send({ password: 'not-the-password' })
      .expect(403);
    // A wrong password and a missing step-up are the same status but different safe codes.
    expect(wrong.body.code).toBe('FORBIDDEN');

    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${token}`)
      .send({ password: ADMIN_PW })
      .expect(200);

    const done = await http()
      .patch(`/admin/tenants/${tenant.body.id}`)
      .set('Authorization', `Bearer ${token}`)
      .send({ status: 'SUSPENDED' })
      .expect(200);
    expect(done.body.status).toBe('SUSPENDED');

    const rows = await auditRows();
    const actions = rows.map((r) => `${String(r['action'])}:${String(r['outcome'])}`);
    expect(actions).toEqual(
      expect.arrayContaining([
        'ADMIN_TENANT_STATUS:REJECTED',
        'ADMIN_STEP_UP:REJECTED',
        'ADMIN_STEP_UP:ALLOWED',
        'ADMIN_TENANT_STATUS:ALLOWED',
      ]),
    );
    // The password is never stored, in the audit row or the step-up row.
    expect(JSON.stringify(rows)).not.toContain(ADMIN_PW);
    const stepUps = await su(async (c) => (await c.query('SELECT * FROM admin_step_up')).rows);
    expect(JSON.stringify(stepUps)).not.toContain(ADMIN_PW);
  }, 40_000);

  it('a step-up is bound to the session that earned it, not to the account', async () => {
    const first = await login(ADMIN_EMAIL, ADMIN_PW);
    const second = await login(ADMIN_EMAIL, ADMIN_PW);
    const tenant = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${first.token}`)
      .send({ code: 'acme-store', name: 'Acme Store' })
      .expect(201);
    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${first.token}`)
      .send({ password: ADMIN_PW })
      .expect(200);

    // The first session may now write; the second has not re-entered the password.
    await http()
      .patch(`/admin/tenants/${tenant.body.id}`)
      .set('Authorization', `Bearer ${first.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(200);
    const other = await http()
      .patch(`/admin/tenants/${tenant.body.id}`)
      .set('Authorization', `Bearer ${second.token}`)
      .send({ status: 'ACTIVE' })
      .expect(403);
    expect(other.body.code).toBe('STEP_UP_REQUIRED');
  }, 40_000);

  it('S4 grants and revokes a membership behind step-up, and the tenant comes from the path', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const tenant = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: 'acme-store', name: 'Acme Store' })
      .expect(201);

    const refused = await http()
      .post(`/admin/tenants/${tenant.body.id}/memberships`)
      .set('Authorization', `Bearer ${token}`)
      .send({ userId: MERCHANT_ID })
      .expect(403);
    expect(refused.body.code).toBe('STEP_UP_REQUIRED');

    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${token}`)
      .send({ password: ADMIN_PW })
      .expect(200);

    const granted = await http()
      .post(`/admin/tenants/${tenant.body.id}/memberships`)
      .set('Authorization', `Bearer ${token}`)
      .send({ userId: MERCHANT_ID, role: 'MERCHANT' })
      .expect(201);
    expect(granted.body.tenantId).toBe(tenant.body.id);
    expect(granted.body.userId).toBe(MERCHANT_ID);
    expect(granted.body.status).toBe('ACTIVE');

    // A body that tries to name another tenant is rejected, not silently accepted.
    const smuggled = await http()
      .post(`/admin/tenants/${tenant.body.id}/memberships`)
      .set('Authorization', `Bearer ${token}`)
      .send({ userId: MERCHANT_ID, tenantId: seedId(2) })
      .expect(400);
    expect(smuggled.body.code).toBe('VALIDATION');

    const revoked = await http()
      .delete(`/admin/tenants/${tenant.body.id}/memberships/${MERCHANT_ID}`)
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    expect(revoked.body.status).toBe('REVOKED');
  }, 40_000);

  it('S5 reads the audit log through the admin credential and never returns the detail column', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: 'acme-store', name: 'Acme Store' })
      .expect(201);

    const res = await http()
      .get('/admin/audit-log?limit=10')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    // The read's own audit row is written after the read, so this page holds the create.
    expect(res.body.items.length).toBeGreaterThanOrEqual(1);
    expect(Object.keys(res.body.items[0])).not.toContain('detail');
    expect(res.body.items.some((r: { action: string }) => r.action === 'ADMIN_TENANT_CREATE')).toBe(
      true,
    );

    const filtered = await http()
      .get('/admin/audit-log?action=ADMIN_TENANT_CREATE')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    expect(
      filtered.body.items.every((r: { action: string }) => r.action === 'ADMIN_TENANT_CREATE'),
    ).toBe(true);

    const bad = await http()
      .get('/admin/audit-log?action=nope')
      .set('Authorization', `Bearer ${token}`)
      .expect(400);
    expect(bad.body.code).toBe('VALIDATION');
  }, 30_000);

  it('S6 reports database and mail state without calling Gmail', async () => {
    const { token } = await login(ADMIN_EMAIL, ADMIN_PW);
    const res = await http()
      .get('/admin/status')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
    expect(res.body.database).toBe('up');
    expect(res.body.rlsCanary).toBe('ok');
    expect(res.body).toHaveProperty('mail');
    // S6 is not an audited action (spec 19.3).
    const rows = await auditRows();
    expect(rows.some((r) => String(r['action']).includes('STATUS'))).toBe(false);
  }, 30_000);
});

/**
 * Review MEDIUM-1, part 2 (docs/ip8/IP8_security_review.md): the two guarantees the plan's
 * Batch 1 asked to see tested, over real HTTP against real PostgreSQL.
 *
 * 1. An unexpected failure inside an operation produces a FAILED audit row in its own
 *    transaction, after the rollback removed everything the first transaction wrote.
 * 2. A privileged change cannot commit without its audit row. When the audit insert fails, the
 *    tenant row is not written and the caller gets 503, not a silent success.
 *
 * The audit sink is broken the way a real outage breaks it, by revoking the grant the admin
 * credential needs, and the grant is restored in a finally so a failed assertion cannot leave the
 * database altered for the next test.
 */
describe('IP-8 audit sink failure and rollback (review MEDIUM-1)', () => {
  const grant = (sql: string) => su((c) => c.query(sql));

  /**
   * A real SUPER_ADMIN session, minted directly instead of through /auth/login: the login
   * limiter is deliberately tight and this block must not depend on how many logins the cases
   * above it happened to spend.
   */
  const adminToken = async (): Promise<string> => {
    const sid = seedId(970);
    await su((c) =>
      c.query(
        "INSERT INTO sessions (id, user_id, expires_at, mode) VALUES ($1,$2, now() + interval '1 hour', 'SUPER_ADMIN')",
        [sid, ADMIN_ID],
      ),
    );
    return new JwtAccessTokenSigner(JWT_SECRET).sign(ADMIN_ID, 'SUPER_ADMIN' as never, sid);
  };

  it('a failed operation writes one FAILED audit row and leaves no tenant behind', async () => {
    const token = await adminToken();
    await grant('REVOKE INSERT ON tenants FROM multistore_admin');
    try {
      const res = await http()
        .post('/admin/tenants')
        .set('Authorization', `Bearer ${token}`)
        .send({ code: 'rollback-store', name: 'Rollback Store' })
        .expect(503);
      expect(res.body.code).toBe('UNAVAILABLE');
    } finally {
      await grant('GRANT INSERT ON tenants TO multistore_admin');
    }
    const tenants = await su(async (c) => (await c.query('SELECT code FROM tenants')).rows);
    expect(tenants).toEqual([]);
    const rows = await auditRows();
    expect(rows).toHaveLength(1);
    expect(rows[0]?.['action']).toBe('ADMIN_TENANT_CREATE');
    expect(rows[0]?.['outcome']).toBe('FAILED');
    expect(rows[0]?.['actor_user_id']).toBe(ADMIN_ID);
  }, 30_000);

  it('a failed audit insert stops the privileged change from committing', async () => {
    const token = await adminToken();
    await grant('REVOKE INSERT ON audit_log FROM multistore_admin');
    try {
      const res = await http()
        .post('/admin/tenants')
        .set('Authorization', `Bearer ${token}`)
        .send({ code: 'unaudited-store', name: 'Unaudited Store' })
        .expect(503);
      expect(res.body.code).toBe('UNAVAILABLE');
    } finally {
      await grant('GRANT INSERT ON audit_log TO multistore_admin');
    }
    // The change is rolled back with the audit row: nothing committed, nothing written.
    const tenants = await su(async (c) => (await c.query('SELECT code FROM tenants')).rows);
    expect(tenants).toEqual([]);
    expect(await auditRows()).toEqual([]);
  }, 30_000);
});

/**
 * ADM-01 (baseline line 1729): every operation S1 to S7 rejects a Guest, Customer and Merchant
 * token and a forged SUPER_ADMIN claim. The Merchant sweep lives in
 * admin-route-protection.rls.spec.ts; these two cases close the other two caller classes across
 * the whole inventory instead of on one representative route.
 *
 * The fixtures are real rows - a tenant that exists, a user that exists, bodies a Super Admin
 * could actually send - so what is refused is authorization, not parsing. The throttle is a
 * separate mechanism: a 429 is not a refusal, so it fails the case instead of counting as one.
 */
const SWEEP_TENANT = seedId(940);
const SWEEP_CUSTOMER = seedId(941);
const SWEEP_CLAIMANT = seedId(942);
const SWEEP_CLAIMANT_SESSION = seedId(943);
const SWEEP_PW = 'sweep-customer-pw-123456';

const sweepSeed = async (): Promise<void> => {
  const hash = await argon2.hash(SWEEP_PW);
  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'sweep-store','Sweep Store','ACTIVE')",
      [SWEEP_TENANT],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [SWEEP_CUSTOMER, 'sweep-customer@example.com', hash, 'ACTIVE', false],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [SWEEP_CLAIMANT, 'sweep-claimant@example.com', hash, 'ACTIVE', false],
    );
    // A live session, so a refusal can never be the expired-session branch.
    await c.query(
      "INSERT INTO sessions (id, user_id, expires_at, mode) VALUES ($1,$2, now() + interval '1 hour', 'CUSTOMER')",
      [SWEEP_CLAIMANT_SESSION, SWEEP_CLAIMANT],
    );
  });
};

const sweepPath = (path: string): string =>
  path.replace(':tenantId', SWEEP_TENANT).replace(':userId', MERCHANT_ID);

/** A body that would be valid for a Super Admin, so a 400 can only come from something else. */
const sweepBody = (route: AdminRouteSpec): Record<string, unknown> => {
  switch (adminRouteKey(route)) {
    case 'POST /admin/tenants':
      return { code: 'sweep-created-store', name: 'Sweep Created Store' };
    case 'PATCH /admin/tenants/:tenantId':
      return { status: 'SUSPENDED' };
    case 'POST /admin/tenants/:tenantId/memberships':
      return { userId: MERCHANT_ID, role: 'MERCHANT' };
    case 'POST /admin/step-up':
      return { password: 'not-the-admin-password' };
    default:
      return {};
  }
};

const sweepCall = (route: AdminRouteSpec, token: string): request.Test => {
  const path = sweepPath(route.path);
  switch (route.method) {
    case 'GET':
      return http().get(path).set('Authorization', `Bearer ${token}`);
    case 'POST':
      return http().post(path).set('Authorization', `Bearer ${token}`).send(sweepBody(route));
    case 'PATCH':
      return http().patch(path).set('Authorization', `Bearer ${token}`).send(sweepBody(route));
    case 'DELETE':
      return http().delete(path).set('Authorization', `Bearer ${token}`);
    default:
      throw new Error(`unsupported method ${String(route.method)}`);
  }
};

/**
 * One refusal per inventoried route for one identity: the refusal the guard contract specifies,
 * exactly one REJECTED row attributed to that attempt, and no ALLOWED row for that caller.
 */
const expectRefusedEverywhere = async (token: string, actorId: string): Promise<void> => {
  for (const route of ADMIN_ROUTE_INVENTORY) {
    const key = adminRouteKey(route);
    const res = await sweepCall(route, token);
    // A 429 would mean the throttle answered, not the guard, and would prove nothing.
    expect({ route: key, status: res.status }).toEqual({ route: key, status: 403 });
    expect({ route: key, code: res.body.code }).toEqual({ route: key, code: 'FORBIDDEN' });

    const rows = await auditRows();
    const attempt = rows.filter((row) => row['request_id'] === res.body.requestId);
    expect({ route: key, rows: attempt.length }).toEqual({ route: key, rows: 1 });
    expect({ route: key, outcome: attempt[0]?.['outcome'] }).toEqual({
      route: key,
      outcome: 'REJECTED',
    });
    expect({ route: key, actor: attempt[0]?.['actor_user_id'] }).toEqual({
      route: key,
      actor: actorId,
    });
    expect({ route: key, action: attempt[0]?.['action'] }).toEqual({
      route: key,
      action: route.auditAction ?? 'ADMIN_UNRECOGNIZED_ROUTE',
    });
  }

  const allowed = (await auditRows()).filter(
    (row) => row['actor_user_id'] === actorId && row['outcome'] === 'ALLOWED',
  );
  expect(allowed).toHaveLength(0);
};

/**
 * S6 audit behaviour (baseline 19.3 and 19.4 rule 9). Successful S6 reads are not audited; a
 * refused S6 call is recorded as REJECTED under ADMIN_STATUS_READ, so it is a named action the S5
 * filter can select instead of a generic marker. Rows written before this change carry
 * ADMIN_UNRECOGNIZED_ROUTE and are legacy: they are neither rewritten nor backfilled.
 */
describe('IP-8 S6: refusals are audited under their own action, successes are not audited', () => {
  /**
   * A real SUPER_ADMIN session minted directly, not through /auth/login: the login limiter is
   * deliberately tight and this block must not depend on how many logins the cases above spent.
   */
  const mintedAdmin = async (): Promise<string> => {
    const sid = seedId(974);
    await su((c) =>
      c.query(
        "INSERT INTO sessions (id, user_id, expires_at, mode) VALUES ($1,$2, now() + interval '1 hour', 'SUPER_ADMIN')",
        [sid, ADMIN_ID],
      ),
    );
    return new JwtAccessTokenSigner(JWT_SECRET).sign(ADMIN_ID, 'SUPER_ADMIN' as never, sid);
  };

  it('persists one ADMIN_STATUS_READ rejection and writes nothing for a successful read', async () => {
    const customerId = seedId(976);
    const hash = await argon2.hash('s6-customer-pw-123456');
    await su((c) =>
      c.query(
        'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
        [customerId, 's6-customer@example.com', hash, 'ACTIVE', false],
      ),
    );
    const customer = await login('s6-customer@example.com', 's6-customer-pw-123456');

    const refused = await http()
      .get('/admin/status')
      .set('Authorization', `Bearer ${customer.token}`);
    expect(refused.status).toBe(403);
    expect(refused.body.code).toBe('FORBIDDEN');

    const afterRefusal = await auditRows();
    expect(afterRefusal).toHaveLength(1);
    expect(afterRefusal[0]?.['action']).toBe('ADMIN_STATUS_READ');
    expect(afterRefusal[0]?.['outcome']).toBe('REJECTED');
    expect(afterRefusal[0]?.['actor_user_id']).toBe(customerId);
    expect(afterRefusal[0]?.['request_id']).toBe(refused.body.requestId);

    // A successful S6 read is not audited at all (19.3), so the table does not grow.
    const adminToken = await mintedAdmin();
    const allowed = await http().get('/admin/status').set('Authorization', `Bearer ${adminToken}`);
    expect(allowed.status).toBe(200);
    expect(await auditRows()).toHaveLength(1);
  }, 40_000);

  it('lets S5 filter on ADMIN_STATUS_READ', async () => {
    const customerId = seedId(977);
    const hash = await argon2.hash('s6-filter-pw-123456');
    await su((c) =>
      c.query(
        'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
        [customerId, 's6-filter@example.com', hash, 'ACTIVE', false],
      ),
    );
    const customer = await login('s6-filter@example.com', 's6-filter-pw-123456');
    await http().get('/admin/status').set('Authorization', `Bearer ${customer.token}`).expect(403);

    const adminToken = await mintedAdmin();
    const filtered = await http()
      .get('/admin/audit-log?action=ADMIN_STATUS_READ')
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
    expect(filtered.body.items).toHaveLength(1);
    expect(filtered.body.items[0].action).toBe('ADMIN_STATUS_READ');
    expect(filtered.body.items[0].actorUserId).toBe(customerId);
  }, 40_000);
});

describe('IP-8 ADM-01: every inventoried route refuses a Customer and a forged claim', () => {
  it('refuses a real Customer with no admin grant on every inventoried route, one REJECTED row each', async () => {
    await sweepSeed();
    const customer = await login('sweep-customer@example.com', SWEEP_PW);
    await expectRefusedEverywhere(customer.token, SWEEP_CUSTOMER);
  }, 60_000);

  it('refuses a validly signed SUPER_ADMIN claim for a non-admin user on every inventoried route', async () => {
    await sweepSeed();
    // The real signer with the configured test secret: the claim is the only thing wrong.
    const forged = await new JwtAccessTokenSigner(JWT_SECRET).sign(
      SWEEP_CLAIMANT,
      'SUPER_ADMIN' as never,
      SWEEP_CLAIMANT_SESSION,
    );
    await expectRefusedEverywhere(forged, SWEEP_CLAIMANT);
  }, 60_000);
});
