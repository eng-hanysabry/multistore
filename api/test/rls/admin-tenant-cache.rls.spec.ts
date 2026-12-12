import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import argon2 from 'argon2';
import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * ADM-06 (baseline section 19.5): after a successfully committed tenant suspension, a new
 * tenant-scoped request from a Guest or a Customer must get 404 no later than 60,000 ms after the
 * suspension response completes, whatever the cache state was. The accepted implementation is a
 * 30-second tenant-resolution cache TTL plus post-commit local invalidation, so this file keeps
 * four different facts apart instead of collapsing them into one number:
 *
 * 1. Local invalidation - on the instance that served the suspension the next read is 404 almost
 *    immediately. Measured as "well under the TTL", not as "under 60 s".
 * 2. Cross-instance TTL expiry - an instance that did not serve the suspension keeps serving the
 *    tenant until its own 30-second entry expires. Measured on a second application instance, and
 *    asserted to be slow, because a fast answer there would mean the invalidation had leaked
 *    across instances, which it does not.
 * 3. End-to-end timing - the strict figure: monotonic clock, started when the suspension response
 *    completed, first observed 404, 250 ms polling, 70 s ceiling.
 * 4. Nothing-stale-on-failure - a refused suspension changes nothing, and the resolver never
 *    serves an expired entry as a fallback (covered at the resolver level in
 *    test/unit/tenant-resolver-cache.spec.ts).
 *
 * The two instances are two Nest applications in one Node process: separate resolvers, separate
 * caches, one database. That exercises the multi-instance cache behaviour honestly, but it is not
 * a two-process deployment, and this file never claims otherwise.
 */

const JWT_SECRET = 'ip8-adm06-secret-0123456789abcdef';
const ADMIN_PW = 'admin-pw-123456';
const ADMIN_EMAIL = 'super@example.com';
const ADMIN_ID = seedId(960);
const CUSTOMER_ID = seedId(961);
const CUSTOMER_EMAIL = 'adm06-customer@example.com';
const CUSTOMER_PW = 'adm06-customer-pw-123456';

/** ADM-06 accepted approach: the TTL is 30 s, so 60 s has to hold with room to spare. */
const TTL_MS = 30_000;
/** A local invalidation must land far below the TTL; 5 s is a generous ceiling for that. */
const LOCAL_MS = 5_000;
const POLL_INTERVAL_MS = 250;
const MAX_WAIT_MS = 70_000;

let appA: INestApplication;
let appB: INestApplication;
let customerHash: string;
/** A Super Admin session with a live step-up row, minted per test. */
let adminJwt: string;

const su = async <T>(fn: (c: ReturnType<typeof superClient>) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const on = (app: INestApplication) => request(app.getHttpServer() as never);

const boot = async (): Promise<INestApplication> => {
  const app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
  return app;
};

/**
 * Mints a Super Admin session and its D3 step-up row directly, instead of calling /auth/login and
 * /admin/step-up for every case. Those two endpoints have their own identity limits (5 step-ups a
 * minute per account), and this file would trip them; the sign-in and step-up mechanics are
 * covered in admin-http.rls.spec.ts. The step-up row is the same row the endpoint writes.
 */
const adminSession = async (withStepUp: boolean): Promise<string> => {
  const sessionId = randomUUID();
  await su(async (c) => {
    await c.query(
      "INSERT INTO sessions (id, user_id, expires_at, mode) VALUES ($1,$2, now() + interval '1 hour', 'SUPER_ADMIN')",
      [sessionId, ADMIN_ID],
    );
    if (withStepUp) {
      await c.query(
        "INSERT INTO admin_step_up (id, user_id, session_id, verified_at, expires_at) VALUES ($1,$2,$3, now(), now() + interval '4 minutes')",
        [randomUUID(), ADMIN_ID, sessionId],
      );
    }
  });
  return new JwtAccessTokenSigner(JWT_SECRET).sign(ADMIN_ID, 'SUPER_ADMIN' as never, sessionId);
};

const createTenant = async (code: string): Promise<string> => {
  const res = await on(appA)
    .post('/admin/tenants')
    .set('Authorization', `Bearer ${adminJwt}`)
    .send({ code, name: `ADM-06 ${code}` })
    .expect(201);
  return res.body.id as string;
};

/** Suspends through appA; the returned timestamp is the moment the response completed. */
const suspend = async (tenantId: string): Promise<bigint> => {
  await on(appA)
    .patch(`/admin/tenants/${tenantId}`)
    .set('Authorization', `Bearer ${adminJwt}`)
    .send({ status: 'SUSPENDED' })
    .expect(200);
  return process.hrtime.bigint();
};

const setStatus = async (tenantId: string, status: 'ACTIVE' | 'SUSPENDED'): Promise<bigint> => {
  await on(appA)
    .patch(`/admin/tenants/${tenantId}`)
    .set('Authorization', `Bearer ${adminJwt}`)
    .send({ status })
    .expect(200);
  return process.hrtime.bigint();
};

/** Warms one instance's cache through the real HTTP path; returns the monotonic completion time. */
const warm = async (app: INestApplication, code: string, token?: string): Promise<bigint> => {
  const req = on(app).get(`/t/${code}/products`);
  if (token) req.set('Authorization', `Bearer ${token}`);
  await req.expect(200);
  return process.hrtime.bigint();
};

interface Probe {
  readonly first404Ms: number | null;
  readonly statuses: number[];
}

/**
 * Polls until the first 404. The timer starts at `start` (the completed suspension response), so
 * the result includes the polling interval and the request latency and is an upper bound on the
 * true propagation instant.
 */
const measureFirst404 = async (
  app: INestApplication,
  code: string,
  start: bigint,
  token?: string,
): Promise<Probe> => {
  const deadline = start + BigInt(MAX_WAIT_MS) * 1_000_000n;
  const statuses: number[] = [];
  while (process.hrtime.bigint() < deadline) {
    const req = on(app).get(`/t/${code}/products`);
    if (token) req.set('Authorization', `Bearer ${token}`);
    const res = await req;
    statuses.push(res.status);
    if (res.status === 404) {
      return { first404Ms: Number(process.hrtime.bigint() - start) / 1e6, statuses };
    }
    if (res.status !== 200) {
      throw new Error(`unexpected status ${res.status} while waiting for 404`);
    }
    await new Promise((resolve) => setTimeout(resolve, POLL_INTERVAL_MS));
  }
  return { first404Ms: null, statuses };
};

const readStatus = async (code: string): Promise<number> =>
  (await on(appA).get(`/t/${code}/products`)).status;

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  await applyMigration('20261209170000_ip8_admin_foundation');
  await applyMigration('20261209190000_ip8_admin_least_privilege');
  const hash = await argon2.hash(ADMIN_PW);
  customerHash = await argon2.hash(CUSTOMER_PW);
  await su(async (c) => {
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [ADMIN_ID, ADMIN_EMAIL, hash, 'ACTIVE', true],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [CUSTOMER_ID, CUSTOMER_EMAIL, customerHash, 'ACTIVE', false],
    );
  });
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['ADMIN_DATABASE_URL'] =
    `postgresql://multistore_admin:rls-harness-test-only@localhost:${process.env['PGPORT'] ?? 5432}/${process.env['PGDATABASE'] ?? 'postgres'}?host=${encodeURIComponent(process.env['PGHOST'] ?? '/tmp/pgdata')}&connection_limit=2`;
  process.env['JWT_SECRET'] = JWT_SECRET;
  // The cross-instance probe polls the public read endpoint for up to 30 s, which the production
  // catalog limit (60 per minute) would answer with 429. That limit is not what ADM-06 measures,
  // so this spec raises it for its own run; the guard still runs and still answers 429 above the
  // configured ceiling, and nothing outside this file is affected.
  process.env['PUBLIC_CATALOG_RATE_LIMIT'] = '1000';
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'ip8-adm06-cron-secret-0123456789abcdef';
  delete process.env['GMAIL_CLIENT_ID'];
  appA = await boot();
  appB = await boot();
}, 90_000);

afterAll(async () => {
  await appB?.close();
  await appA?.close();
});

beforeEach(async () => {
  await su((c) =>
    c.query(
      'TRUNCATE tenants, users, memberships, auth_codes, sessions, refresh_tokens, audit_log, email_outbox, admin_step_up CASCADE',
    ),
  );
  const hash = await argon2.hash(ADMIN_PW);
  await su(async (c) => {
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [ADMIN_ID, ADMIN_EMAIL, hash, 'ACTIVE', true],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [CUSTOMER_ID, CUSTOMER_EMAIL, customerHash, 'ACTIVE', false],
    );
  });
  adminJwt = await adminSession(true);
});

describe('ADM-06 tenant suspension propagation', () => {
  it('serves a Guest 404 immediately after the suspension on the instance that served it', async () => {
    const code = 'adm06-guest-local';
    const tenantId = await createTenant(code);
    const warmAt = await warm(appA, code);
    const suspendedAt = await suspend(tenantId);
    const warmToSuspendMs = Number(suspendedAt - warmAt) / 1e6;

    const probe = await measureFirst404(appA, code, suspendedAt);
    console.log(
      `[ADM-06] guest/local warm_to_suspend_ms=${warmToSuspendMs.toFixed(1)} ` +
        `post_suspend_to_first_404_ms=${probe.first404Ms?.toFixed(1)} polls=${probe.statuses.length}`,
    );
    expect(probe.first404Ms).not.toBeNull();
    // Local invalidation, not TTL expiry: the first read after the suspension already 404s.
    expect(probe.first404Ms as number).toBeLessThan(LOCAL_MS);
    expect(probe.statuses[0]).toBe(404);
  }, 90_000);

  it('serves a Customer 404 immediately after the suspension on the instance that served it', async () => {
    const code = 'adm06-customer-local';
    const tenantId = await createTenant(code);
    const login = await on(appA)
      .post('/auth/login')
      .send({ email: CUSTOMER_EMAIL, password: CUSTOMER_PW })
      .expect(200);
    const token = login.body.accessToken as string;

    const warmAt = await warm(appA, code, token);
    const suspendedAt = await suspend(tenantId);
    const warmToSuspendMs = Number(suspendedAt - warmAt) / 1e6;

    const probe = await measureFirst404(appA, code, suspendedAt, token);
    console.log(
      `[ADM-06] customer/local warm_to_suspend_ms=${warmToSuspendMs.toFixed(1)} ` +
        `post_suspend_to_first_404_ms=${probe.first404Ms?.toFixed(1)} polls=${probe.statuses.length}`,
    );
    expect(probe.first404Ms).not.toBeNull();
    expect(probe.first404Ms as number).toBeLessThan(LOCAL_MS);
    expect(probe.statuses[0]).toBe(404);
  }, 90_000);

  it('bounds a second instance by the 30 s TTL, not by the local invalidation', async () => {
    const code = 'adm06-second-instance';
    const tenantId = await createTenant(code);
    await warm(appA, code);
    const warmAtB = await warm(appB, code);
    const suspendedAt = await suspend(tenantId);
    const warmToSuspendMs = Number(suspendedAt - warmAtB) / 1e6;

    const probe = await measureFirst404(appB, code, suspendedAt);
    console.log(
      `[ADM-06] second-instance warm_to_suspend_ms=${warmToSuspendMs.toFixed(1)} ` +
        `post_suspend_to_first_404_ms=${probe.first404Ms?.toFixed(1)} polls=${probe.statuses.length}`,
    );
    expect(probe.first404Ms).not.toBeNull();
    // The strict requirement, on an instance that never handled the suspension.
    expect(probe.first404Ms as number).toBeLessThanOrEqual(60_000);
    // And it really is TTL expiry there: the first reads still served the tenant.
    expect(probe.statuses[0]).toBe(200);
    expect(probe.first404Ms as number).toBeGreaterThan(TTL_MS - 8_000);
  }, 90_000);

  it('changes nothing when the suspension is refused', async () => {
    const code = 'adm06-refused';
    const tenantId = await createTenant(code);
    await warm(appA, code);

    // A Super Admin session with no step-up row: the suspension must be refused and change nothing.
    const noStepUp = await adminSession(false);
    const refused = await on(appA)
      .patch(`/admin/tenants/${tenantId}`)
      .set('Authorization', `Bearer ${noStepUp}`)
      .send({ status: 'SUSPENDED' });
    expect(refused.status).toBe(403);
    expect(refused.body.code).toBe('STEP_UP_REQUIRED');

    expect(await readStatus(code)).toBe(200);
    const rows = await su(
      async (c) => (await c.query('SELECT status FROM tenants WHERE id = $1', [tenantId])).rows,
    );
    expect(rows[0]?.['status']).toBe('ACTIVE');
  }, 60_000);

  it('settles at 404 with no failed request when reads race the suspension', async () => {
    const code = 'adm06-race';
    const tenantId = await createTenant(code);
    await warm(appA, code);

    const racing: Promise<number>[] = [];
    const suspension = suspend(tenantId);
    for (let i = 0; i < 20; i += 1) {
      racing.push(readStatus(code));
      await new Promise((resolve) => setTimeout(resolve, 5));
    }
    const suspendedAt = await suspension;
    const statuses = await Promise.all(racing);
    // A race may serve either side of the commit, but it must never fail.
    expect(statuses.every((s) => s === 200 || s === 404)).toBe(true);

    const probe = await measureFirst404(appA, code, suspendedAt);
    expect(probe.first404Ms).not.toBeNull();
    expect(probe.first404Ms as number).toBeLessThan(LOCAL_MS);
  }, 90_000);

  it('shows a reactivated tenant immediately on the instance that served the change', async () => {
    const code = 'adm06-reactivate';
    const tenantId = await createTenant(code);
    await warm(appA, code);
    await suspend(tenantId);
    expect(await readStatus(code)).toBe(404);

    await setStatus(tenantId, 'ACTIVE');
    // A reactivation is proven by the read itself: it must be 200 straight away, not after the TTL,
    // because the same post-commit invalidation runs for both directions of the status change.
    expect(await readStatus(code)).toBe(200);
    expect(await readStatus(code)).toBe(200);
  }, 90_000);

  it('does not let a cached negative entry outlive reactivation', async () => {
    const code = 'adm06-negative-cache';
    const tenantId = await createTenant(code);
    await warm(appA, code);
    await suspend(tenantId);
    // This caches the null resolution for the suspended code.
    expect(await readStatus(code)).toBe(404);
    await setStatus(tenantId, 'ACTIVE');
    expect(await readStatus(code)).toBe(200);
  }, 90_000);
});
