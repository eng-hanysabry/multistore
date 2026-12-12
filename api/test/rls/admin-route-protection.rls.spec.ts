import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { ModulesContainer } from '@nestjs/core';
import argon2 from 'argon2';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import {
  RegisteredRoute,
  auditAdminRouteProtection,
} from '../../src/modules/admin/domain/admin-route-protection-rules';
import {
  ADMIN_ROUTE_INVENTORY,
  adminRouteKey,
} from '../../src/modules/admin/domain/admin-route-inventory';
import {
  ADMIN_ROUTE_GUARDS,
  registeredRoutesOf,
} from '../../src/modules/admin/presentation/admin-route-protection.assertion';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * IP-8 Phase 3 (plan section 7.2-7.6): the admin surface proven protected over real HTTP, against
 * the routes Nest actually registered, not against a list someone typed.
 *
 * The sweep is driven by ADMIN_ROUTE_INVENTORY: for every row it calls the real route and asserts
 * the refusal, so a new row cannot exist without these tests exercising it. The registered-route
 * comparison is repeated here on a live app, which is what catches a route that is registered but
 * missing from the inventory.
 *
 * One test intentionally exhausts a throttle bucket and runs last, because the limiter is in
 * memory for the lifetime of the app instance.
 */

const JWT_SECRET = 'ip8-phase3-secret-0123456789abcdef';
const ADMIN_PW = 'admin-pw-123456';
const ADMIN_EMAIL = 'super@example.com';
const MERCHANT_EMAIL = 'merchant@example.com';
const ADMIN_ID = seedId(910);
const MERCHANT_ID = seedId(911);
const ROLE_PW = 'rls-harness-test-only';
const TENANT_ID = seedId(920);
const UNKNOWN_TENANT = seedId(921);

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

/** A concrete URL for an inventory row, so every row can be called for real. */
const concretePath = (path: string): string =>
  path.replace(':tenantId', TENANT_ID).replace(':userId', MERCHANT_ID);

const login = async (
  email: string,
  password: string,
): Promise<{ token: string; sessionId: string }> => {
  const res = await http().post('/auth/login').send({ email, password }).expect(200);
  const session = await su(
    async (c) =>
      (
        await c.query(
          'SELECT id::text AS id FROM sessions WHERE user_id = $1 ORDER BY created_at DESC LIMIT 1',
          [email === ADMIN_EMAIL ? ADMIN_ID : MERCHANT_ID],
        )
      ).rows[0]?.id as string,
  );
  return { token: res.body.accessToken as string, sessionId: session };
};

type Method = 'get' | 'post' | 'patch' | 'delete' | 'put';
const send = (method: string, path: string): request.Test => {
  const req = http() as unknown as Record<Method, (p: string) => request.Test>;
  const fn = req[method.toLowerCase() as Method];
  if (!fn) throw new Error(`unsupported method ${method}`);
  return fn.call(http(), path) as request.Test;
};

const call = async (
  route: { method: string; path: string },
  token?: string,
): Promise<request.Response> => {
  const builder = send(route.method, concretePath(route.path));
  if (token) builder.set('Authorization', `Bearer ${token}`);
  if (route.method === 'GET' || route.method === 'DELETE') return builder;
  return builder.send({});
};

const auditRows = async (): Promise<Record<string, unknown>[]> =>
  su(
    async (c) =>
      (
        await c.query(
          'SELECT action, outcome, actor_user_id, tenant_id FROM audit_log ORDER BY occurred_at ASC',
        )
      ).rows,
  );

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  await applyMigration('20261209170000_ip8_admin_foundation');
  adminHash = await argon2.hash(ADMIN_PW);
  merchantHash = await argon2.hash('merchant-pw-123456');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['ADMIN_DATABASE_URL'] = adminDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'ip8-phase3-cron-secret-0123456789abcdef';
  delete process.env['GMAIL_CLIENT_ID'];
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  // Boots only if the route protection assertion passes: this is the production gate.
  await app.init();
}, 60_000);

afterAll(async () => {
  await app?.close();
});

beforeEach(async () => {
  await su(async (c) => {
    await c.query(
      'TRUNCATE tenants, users, memberships, auth_codes, sessions, refresh_tokens, audit_log, email_outbox, admin_step_up CASCADE',
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [ADMIN_ID, ADMIN_EMAIL, adminHash, 'ACTIVE', true],
    );
    await c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [MERCHANT_ID, MERCHANT_EMAIL, merchantHash, 'ACTIVE', false],
    );
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'acme-store','Acme Store','ACTIVE')",
      [TENANT_ID],
    );
  });
});

describe('IP-8 Phase 3: the registered admin surface matches the inventory', () => {
  it('every /admin route Nest registered is inventoried and guarded, and the check would catch one that is not', () => {
    const registered: RegisteredRoute[] = registeredRoutesOf(
      app.get(ModulesContainer, { strict: false }) as ModulesContainer,
    );
    const adminRoutes = registered.filter((r) => r.path.startsWith('/admin'));
    expect(adminRoutes.map((r) => adminRouteKey(r)).sort()).toEqual(
      ADMIN_ROUTE_INVENTORY.map((r) => adminRouteKey(r)).sort(),
    );
    expect(auditAdminRouteProtection(registered, { guards: ADMIN_ROUTE_GUARDS })).toEqual([]);
    // The negative half: the same routes with the guards stripped are reported, so the check is
    // not passing because it looks at nothing.
    const stripped = adminRoutes.map((r) => ({ ...r, guards: [] }));
    expect(auditAdminRouteProtection(stripped, { guards: ADMIN_ROUTE_GUARDS })).not.toEqual([]);
  }, 30_000);
});

describe('IP-8 Phase 3: negative coverage for every inventoried route', () => {
  it('refuses every route without a token, with a token that is not a Super Admin, and admits a Super Admin', async () => {
    const merchant = await login(MERCHANT_EMAIL, 'merchant-pw-123456');
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);

    for (const route of ADMIN_ROUTE_INVENTORY) {
      const anonymous = await call(route);
      expect([401, 403]).toContain(anonymous.status);
      if (anonymous.status === 401) expect(anonymous.body.code).toBe('UNAUTHENTICATED');

      const ordinary = await call(route, merchant.token);
      // A Merchant token reaches the admin boundary and is refused there, with the audit row.
      expect(ordinary.status).toBe(403);
      expect(ordinary.body.code).toBe('FORBIDDEN');

      const superAdmin = await call(route, admin.token);
      if (route.stepUp) {
        // Step-up sits in front of the handler, so a Super Admin without a fresh password gets
        // exactly this refusal and nothing else. The route is not open: it is gated twice.
        expect(superAdmin.status).toBe(403);
        expect(superAdmin.body.code).toBe('STEP_UP_REQUIRED');
      } else {
        // Otherwise the answer is a domain outcome (200/201/400/404), never a refusal.
        expect([401, 403]).not.toContain(superAdmin.status);
      }
    }
  }, 60_000);

  it('rejects route variants and methods that do not exist under /admin', async () => {
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);
    const variants = [
      ['delete', '/admin/tenants'],
      ['put', '/admin/status'],
      ['post', '/admin/audit-log'],
      ['patch', '/admin/step-up'],
      ['get', '/admin/tenants/' + TENANT_ID + '/memberships'],
    ] as const;
    for (const [method, path] of variants) {
      const res = await send(method, path).set('Authorization', `Bearer ${admin.token}`).send({});
      expect(res.status).toBe(404);
    }
  }, 40_000);

  it('refuses an unknown tenant id with 404 and audits the refusal, rather than leaking another tenant', async () => {
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);
    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ password: ADMIN_PW })
      .expect(200);

    const res = await http()
      .patch(`/admin/tenants/${UNKNOWN_TENANT}`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(404);
    expect(res.body.code).toBe('NOT_FOUND');

    const rows = (await auditRows()).filter((r) => r['action'] === 'ADMIN_TENANT_STATUS');
    expect(rows.map((r) => r['outcome'])).toEqual(['REJECTED']);
    expect(rows[0]?.['tenant_id']).toBe(UNKNOWN_TENANT);
  }, 40_000);

  it('refuses a malformed tenant id as a validation error, not a 500, once step-up is satisfied', async () => {
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);
    // Step-up runs before parsing on purpose: a caller without a fresh password learns nothing
    // about the resource it named, not even that its id is malformed.
    const gated = await http()
      .patch('/admin/tenants/not-a-uuid')
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(403);
    expect(gated.body.code).toBe('STEP_UP_REQUIRED');

    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ password: ADMIN_PW })
      .expect(200);
    const res = await http()
      .patch('/admin/tenants/not-a-uuid')
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' });
    expect(res.status).toBe(400);
    expect(res.body.code).toBe('VALIDATION');
  }, 40_000);

  it('refuses a missing step-up and an expired step-up on the routes that require one', async () => {
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);

    const missing = await http()
      .patch(`/admin/tenants/${TENANT_ID}`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(403);
    expect(missing.body.code).toBe('STEP_UP_REQUIRED');

    // An expired row: verified ten minutes ago, so the five-minute window has closed. The table
    // CHECK allows it, which is what makes this a real expiry test rather than a fake row.
    await su((c) =>
      c.query(
        "INSERT INTO admin_step_up (id, user_id, session_id, verified_at, expires_at) VALUES ($1,$2,$3, now() - interval '10 minutes', now() - interval '5 minutes')",
        [seedId(930), ADMIN_ID, admin.sessionId],
      ),
    );
    const expired = await http()
      .patch(`/admin/tenants/${TENANT_ID}`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(403);
    expect(expired.body.code).toBe('STEP_UP_REQUIRED');

    // The same call succeeds once the password is re-entered, which proves the refusals were the
    // step-up gate and not something else.
    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ password: ADMIN_PW })
      .expect(200);
    await http()
      .patch(`/admin/tenants/${TENANT_ID}`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'SUSPENDED' })
      .expect(200);
  }, 60_000);

  it('audits every refusal it made, and never writes an ALLOWED row for one', async () => {
    const merchant = await login(MERCHANT_EMAIL, 'merchant-pw-123456');
    for (const route of ADMIN_ROUTE_INVENTORY.slice(0, 4)) await call(route, merchant.token);
    const rows = await auditRows();
    expect(rows).toHaveLength(4);
    expect(rows.every((r) => r['outcome'] === 'REJECTED')).toBe(true);
    expect(rows.every((r) => r['actor_user_id'] === MERCHANT_ID)).toBe(true);
  }, 40_000);

  it('keeps existing non-admin endpoints unchanged (regression)', async () => {
    await http().get('/health/live').expect(200);
    // The auth surface keeps its own behaviour and its own error shape.
    const bad = await http()
      .post('/auth/login')
      .send({ email: MERCHANT_EMAIL, password: 'wrong-password' })
      .expect(401);
    expect(bad.body.code).toBe('INVALID_CREDENTIALS');
    // A Merchant token still works on a non-admin route, so the admin boundary did not narrow it.
    const merchant = await login(MERCHANT_EMAIL, 'merchant-pw-123456');
    const me = await http().get('/auth/session').set('Authorization', `Bearer ${merchant.token}`);
    expect([200, 404]).toContain(me.status);
  }, 40_000);
});

describe('IP-8 Phase 3: STM-24 rate limiting on the admin surface', () => {
  it('answers 429 with Retry-After once an origin exceeds the admin read limit, without locking the account out', async () => {
    const admin = await login(ADMIN_EMAIL, ADMIN_PW);
    let limited: request.Response | null = null;
    for (let i = 0; i < 70 && limited === null; i += 1) {
      const res = await http().get('/admin/tenants').set('Authorization', `Bearer ${admin.token}`);
      if (res.status === 429) limited = res;
      else expect(res.status).toBe(200);
    }
    expect(limited).not.toBeNull();
    expect(limited?.headers['retry-after']).toBeTruthy();
    // The block is a per-origin bucket on one route, not a lockout of the Super Admin: a different
    // admin route still answers, and the block clears when the window closes (in-memory timer).
    const other = await http().get('/admin/status').set('Authorization', `Bearer ${admin.token}`);
    expect(other.status).toBe(200);
  }, 60_000);
});
