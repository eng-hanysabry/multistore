import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { Argon2SecretHasher } from '../../src/modules/auth/infrastructure/argon2-secret-hasher';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * G-12: rate limiting on the auth endpoints over real HTTP against the real Nest application,
 * the real AuthThrottlerGuard and real PostgreSQL with RLS on — not configuration unit tests.
 * The limits themselves are the production policy table (login 5/20 per minute, and so on);
 * only the window and block durations are shortened through AUTH_RATE_LIMIT_* so no test
 * waits on the production TTL. Each boot gets a fresh in-memory throttler storage.
 */

const JWT_SECRET = 'auth-rate-limit-spec-secret-0123456789ab';

const USER_ID = seedId(8100);
const EXISTING_EMAIL = 'rl-existing@example.com';
const PASSWORD = 'correct-horse-battery-staple';

let app: INestApplication;
let passwordHash: string;

const http = () => request(app.getHttpServer() as never);

interface BootOptions {
  trustedProxy?: 'none' | 'vercel';
  windowMs?: number;
  identityBlockMs?: number;
  ipBlockMs?: number;
}

const boot = async (options: BootOptions = {}): Promise<void> => {
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'auth-rate-limit-spec-cron-secret-0123456789';
  process.env['AUTH_RATE_LIMIT_WINDOW_MS'] = String(options.windowMs ?? 5000);
  process.env['AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS'] = String(options.identityBlockMs ?? 4000);
  process.env['AUTH_RATE_LIMIT_IP_BLOCK_MS'] = String(options.ipBlockMs ?? 5000);
  process.env['AUTH_RATE_LIMIT_TRUSTED_PROXY'] = options.trustedProxy ?? 'none';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
};

const login = (email: string, password = 'wrong-password') =>
  http().post('/auth/login').send({ email, password });

const expect429 = (res: request.Response): void => {
  expect(res.status).toBe(429);
  const retryAfter = Number(res.headers['retry-after']);
  expect(Number.isInteger(retryAfter)).toBe(true);
  expect(retryAfter).toBeGreaterThan(0);
  // The same safe error envelope as every other API error (5.4, 6.8); no limiter internals.
  expect(res.body).toMatchObject({ code: 'RATE_LIMITED' });
  expect(typeof res.body.message).toBe('string');
  expect(typeof res.body.requestId).toBe('string');
  const text = JSON.stringify(res.body).toLowerCase();
  for (const forbidden of ['"limit', '"ttl', '"key', 'tracker', 'throttler', 'stack', 'identity']) {
    expect(text).not.toContain(forbidden);
  }
};

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  passwordHash = await new Argon2SecretHasher().hash(PASSWORD);
}, 60_000);

beforeEach(async () => {
  const c = superClient();
  await c.connect();
  try {
    await c.query(
      'TRUNCATE tenants, users, memberships, auth_codes, sessions, refresh_tokens, audit_log, email_outbox CASCADE',
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,$2,$3,'ACTIVE')",
      [USER_ID, EXISTING_EMAIL, passwordHash],
    );
  } finally {
    await c.end();
  }
});

afterEach(async () => {
  await app?.close();
});

describe('G-12: auth endpoints are rate limited over HTTP', () => {
  it('allows requests below the limit, then answers 429 with Retry-After and the safe envelope', async () => {
    await boot();
    for (let i = 0; i < 10; i += 1) {
      const res = await login('rl-unknown@example.com');
      // Below the limit the request reaches the handler: a wrong password is the normal 401.
      expect(res.status).toBe(401);
      expect(res.body).toMatchObject({ code: 'INVALID_CREDENTIALS' });
      expect(res.headers['x-ratelimit-limit']).toBe('10');
      expect(res.headers['x-ratelimit-limit-ip']).toBe('60');
    }
    const blocked = await login('rl-unknown@example.com');
    expect429(blocked);
    // The bucket stays closed for the next request instead of resetting on the 429.
    expect429(await login('rl-unknown@example.com'));
  });

  it('does not reveal whether an account exists: the 429 is identical for a real and an unknown address', async () => {
    await boot();
    const existing: request.Response[] = [];
    for (let i = 0; i < 10; i += 1) existing.push(await login(EXISTING_EMAIL));
    const existingBlocked = await login(EXISTING_EMAIL);
    const unknown: request.Response[] = [];
    for (let i = 0; i < 10; i += 1) unknown.push(await login('rl-nobody@example.com'));
    const unknownBlocked = await login('rl-nobody@example.com');

    expect(existing.every((res) => res.status === 401)).toBe(true);
    expect(unknown.every((res) => res.status === 401)).toBe(true);
    expect(existing[0]?.body.message).toBe(unknown[0]?.body.message);
    expect429(existingBlocked);
    expect429(unknownBlocked);
    expect(existingBlocked.body.code).toBe(unknownBlocked.body.code);
    expect(existingBlocked.body.message).toBe(unknownBlocked.body.message);
  });

  it('identity normalization blocks casing and whitespace variants of the same address', async () => {
    await boot();
    const variants = ['rl-mixed@example.com', 'RL-Mixed@Example.com', 'rl-MIXED@example.com'];
    for (let i = 0; i < 10; i += 1) {
      const res = await login(variants[i % variants.length] as string);
      expect(res.status).toBe(401);
    }
    expect429(await login('Rl-Mixed@ExAmPlE.CoM'));
  });

  it('keeps independent buckets per endpoint and leaves unrelated routes untouched', async () => {
    await boot();
    for (let i = 0; i < 11; i += 1) await login('rl-independent@example.com');
    // A different auth endpoint has its own bucket.
    const reset = await http()
      .post('/auth/password/reset-request')
      .send({ email: 'rl-independent@example.com' });
    expect(reset.status).toBe(200);
    // Health is not throttled and carries no limiter headers.
    const health = await http().get('/health/live');
    expect(health.status).toBe(200);
    expect(health.headers['x-ratelimit-limit']).toBeUndefined();
    expect(health.headers['retry-after']).toBeUndefined();
  });

  it('ignores spoofed forwarded headers in none mode', async () => {
    await boot({ trustedProxy: 'none' });
    for (let i = 0; i < 10; i += 1) {
      const res = await login('rl-spoof@example.com');
      expect(res.status).toBe(401);
    }
    const spoofed = await http()
      .post('/auth/login')
      .set('X-Forwarded-For', '203.0.113.99')
      .set('X-Vercel-Forwarded-For', '203.0.113.100')
      .send({ email: 'rl-spoof@example.com', password: 'wrong-password' });
    expect429(spoofed);
  });

  it('counts requests that carry a tenant value or fail validation, so they cannot mint a fresh bucket', async () => {
    await boot();
    // Tenant values are rejected by the DTO whitelist (400), but the guard runs first and the
    // attempt still consumes the identity bucket: an invalid body is never a bypass.
    for (let i = 0; i < 10; i += 1) {
      const res = await http()
        .post('/auth/login')
        .send({ email: 'rl-tenant@example.com', password: 'wrong-password', tenantCode: 'alpha' });
      expect(res.status).toBe(400);
    }
    expect429(await login('rl-tenant@example.com'));
  });

  it('limits one origin across many identities (ip bucket) and releases it after the block', async () => {
    await boot({ windowMs: 5000, ipBlockMs: 400 });
    // password/reset-request: identity 3, ip 10. Distinct addresses keep the identity bucket
    // at one hit each, so only the ip bucket can trip.
    for (let i = 0; i < 10; i += 1) {
      const res = await http()
        .post('/auth/password/reset-request')
        .send({ email: `rl-origin-${i}@example.com` });
      expect(res.status).toBe(200);
    }
    expect429(
      await http().post('/auth/password/reset-request').send({ email: 'rl-origin-10@example.com' }),
    );
    await new Promise((resolve) => setTimeout(resolve, 600));
    const afterBlock = await http()
      .post('/auth/password/reset-request')
      .send({ email: 'rl-origin-11@example.com' });
    expect(afterBlock.status).toBe(200);
  });

  it('in vercel mode the leftmost x-vercel-forwarded-for is the client, and each client has its own bucket', async () => {
    await boot({ trustedProxy: 'vercel' });
    for (let i = 0; i < 10; i += 1) {
      const res = await http()
        .post('/auth/login')
        .set('X-Vercel-Forwarded-For', '203.0.113.10, 10.0.0.1')
        .send({ email: 'rl-vercel@example.com', password: 'wrong-password' });
      expect(res.status).toBe(401);
    }
    expect429(
      await http()
        .post('/auth/login')
        .set('X-Vercel-Forwarded-For', '203.0.113.10, 10.0.0.2')
        .send({ email: 'rl-vercel@example.com', password: 'wrong-password' }),
    );
    const otherClient = await http()
      .post('/auth/login')
      .set('X-Vercel-Forwarded-For', '203.0.113.11')
      .send({ email: 'rl-vercel@example.com', password: 'wrong-password' });
    expect(otherClient.status).toBe(401);
  });
});
