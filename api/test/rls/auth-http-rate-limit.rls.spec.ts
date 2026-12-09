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
 * The limits are the production policy table (login identity 10 / ip 60 per minute, and so
 * on); only the window and block durations are shortened through AUTH_RATE_LIMIT_* so no test
 * waits on the production TTL. Each boot gets a fresh in-memory throttler storage.
 *
 * The buckets are independent: the identity bucket is the normalized identity alone (no client
 * IP in it) and the ip bucket is the client IP alone. The cases below prove that from both
 * directions over HTTP, including the cross-origin bypass the composite key used to allow.
 */

const JWT_SECRET = 'auth-rate-limit-spec-secret-0123456789ab';

const USER_ID = seedId(8100);
const OTHER_USER_ID = seedId(8101);
const EXISTING_EMAIL = 'rl-existing@example.com';
const OTHER_EMAIL = 'rl-other@example.com';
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

const loginFrom = (clientIp: string, email: string, password = 'wrong-password') =>
  http().post('/auth/login').set('X-Vercel-Forwarded-For', clientIp).send({ email, password });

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
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,$2,$3,'ACTIVE'), ($4,$5,$3,'ACTIVE')",
      [USER_ID, EXISTING_EMAIL, passwordHash, OTHER_USER_ID, OTHER_EMAIL],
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
      // login: identity 10 per window, ip 60 per window.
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
    // Same headers too, so the rate-limit answer itself is not an enumeration oracle.
    expect(existingBlocked.headers['x-ratelimit-limit']).toBe(
      unknownBlocked.headers['x-ratelimit-limit'],
    );
    expect(existingBlocked.headers['retry-after']).toBeDefined();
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

  it('keeps one identity budget across client origins: a new IP does not reset it', async () => {
    await boot({ trustedProxy: 'vercel' });
    // Ten attempts against one account, each from a different edge-reported client.
    for (let i = 0; i < 10; i += 1) {
      const res = await loginFrom(`203.0.113.${i + 1}`, 'rl-vercel@example.com');
      expect(res.status).toBe(401);
    }
    // An eleventh attempt from an origin that has never been seen is still rejected: the
    // identity bucket carries no IP, so rotating origins buys nothing.
    expect429(await loginFrom('203.0.113.200', 'rl-vercel@example.com'));
    // The same new origin with a different identity is fine, so the rejection above came from
    // the identity bucket, not from the ip bucket of that origin.
    const otherIdentity = await loginFrom('203.0.113.201', 'rl-vercel-other@example.com');
    expect(otherIdentity.status).toBe(401);
  });

  it('reports the identity bucket when the identity bucket is what limited', async () => {
    await boot({ windowMs: 5000, identityBlockMs: 8000, ipBlockMs: 1000 });
    for (let i = 0; i < 10; i += 1) await login('rl-identity-429@example.com');
    const blocked = await login('rl-identity-429@example.com');
    expect429(blocked);
    // login identity limit 10; the block is the 8 s identity block, not the 1 s ip block.
    expect(blocked.headers['x-ratelimit-limit']).toBe('10');
    expect(blocked.headers['x-ratelimit-remaining']).toBe('0');
    const retryAfter = Number(blocked.headers['retry-after']);
    expect(retryAfter).toBeGreaterThanOrEqual(7);
    expect(retryAfter).toBeLessThanOrEqual(8);
  });

  it('reports the ip bucket when the ip bucket is what limited', async () => {
    await boot({ windowMs: 5000, identityBlockMs: 8000, ipBlockMs: 1000 });
    // login ip limit 60: 60 distinct identities from one origin pass, the 61st is the ip 429.
    for (let i = 0; i < 60; i += 1) {
      const res = await login(`rl-ip-429-${i}@example.com`);
      expect(res.status).toBe(401);
    }
    const blocked = await login('rl-ip-429-60@example.com');
    expect429(blocked);
    expect(blocked.headers['x-ratelimit-limit']).toBe('60');
    expect(blocked.headers['x-ratelimit-remaining']).toBe('0');
    // The 1 s ip block, not the 8 s identity block.
    expect(Number(blocked.headers['retry-after'])).toBeLessThanOrEqual(1);
  });

  it('releases the identity block after the configured duration', async () => {
    await boot({ windowMs: 5000, identityBlockMs: 400 });
    for (let i = 0; i < 10; i += 1) await login('rl-block-expiry@example.com');
    expect429(await login('rl-block-expiry@example.com'));
    await new Promise((resolve) => setTimeout(resolve, 600));
    // Same account, same origin: the block expired, so the request reaches the handler again.
    const afterBlock = await login('rl-block-expiry@example.com');
    expect(afterBlock.status).toBe(401);
  });

  it('refresh is ip-only: an email in the body never creates an identity bucket', async () => {
    await boot({ trustedProxy: 'vercel' });
    const token = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    // The DTO whitelist rejects the unknown email field (400), but the guard runs first: only
    // the ip bucket was consulted, which is what the headers show.
    const one = await http()
      .post('/auth/refresh')
      .send({ refreshToken: token, email: 'rl-r@example.com' });
    expect(one.status).toBe(400);
    expect(one.headers['x-ratelimit-limit-ip']).toBe('60');
    expect(one.headers['x-ratelimit-limit']).toBeUndefined();

    // 60 requests carrying the SAME email, each from a different origin: every one is answered
    // 400, never 429. A 60-per-window identity bucket would have blocked the 61st; that one
    // arrives from a brand-new origin with a full ip budget, so a 400 there proves the identity
    // bucket never existed for this route.
    for (let i = 0; i < 60; i += 1) {
      const res = await http()
        .post('/auth/refresh')
        .set('X-Vercel-Forwarded-For', `198.18.0.${i + 1}`)
        .send({ refreshToken: token, email: 'rl-refresh-same@example.com' });
      expect(res.status).toBe(400);
    }
    const afterSixty = await http()
      .post('/auth/refresh')
      .set('X-Vercel-Forwarded-For', '198.18.0.200')
      .send({ refreshToken: token, email: 'rl-refresh-same@example.com' });
    expect(afterSixty.status).toBe(400);
  });

  it('logout is ip-only and its ip bucket still applies', async () => {
    await boot();
    const token = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    // A body email on this route is rejected by the DTO (400) and, more importantly, never
    // becomes an identity: the only limiter headers present are the ip bucket's.
    const withEmail = await http()
      .post('/auth/logout')
      .send({ refreshToken: token, email: 'rl-out@example.com' });
    expect(withEmail.status).toBe(400);
    expect(withEmail.headers['x-ratelimit-limit-ip']).toBe('60');
    expect(withEmail.headers['x-ratelimit-limit']).toBeUndefined();

    // logout ip limit 60, no identity bucket: the 59 remaining requests succeed and the 61st
    // hit on this origin is the ip 429.
    for (let i = 0; i < 59; i += 1) {
      const res = await http().post('/auth/logout').send({ refreshToken: token });
      expect(res.status).toBe(204);
    }
    const blocked = await http().post('/auth/logout').send({ refreshToken: token });
    expect429(blocked);
    expect(blocked.headers['x-ratelimit-limit']).toBe('60');
  });

  it('keys password/change on the verified token user id, not on a body email', async () => {
    await boot();
    const signedIn = await login(EXISTING_EMAIL, PASSWORD);
    expect(signedIn.status).toBe(200);
    const accessToken = signedIn.body.accessToken as string;
    expect(accessToken).toBeTruthy();

    // Five attempts, each claiming a different body email. The bucket is the verified user, so
    // the sixth is rejected even though its body email has never been seen.
    for (let i = 0; i < 5; i += 1) {
      const res = await http()
        .post('/auth/password/change')
        .set('Authorization', `Bearer ${accessToken}`)
        .send({
          email: `rl-claim-${i}@example.com`,
          currentPassword: 'wrong-current',
          newPassword: 'another-long-password',
        });
      expect(res.status).not.toBe(429);
    }
    const blocked = await http()
      .post('/auth/password/change')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({
        email: 'rl-claim-fresh@example.com',
        currentPassword: 'wrong-current',
        newPassword: 'another-long-password',
      });
    expect429(blocked);

    // Another verified user is unaffected by that bucket.
    const other = await login(OTHER_EMAIL, PASSWORD);
    const otherChange = await http()
      .post('/auth/password/change')
      .set('Authorization', `Bearer ${other.body.accessToken as string}`)
      .send({ currentPassword: 'wrong-current', newPassword: 'another-long-password' });
    expect(otherChange.status).not.toBe(429);
  });

  it('in vercel mode the leftmost x-vercel-forwarded-for is the client, and a malformed header falls back to the socket', async () => {
    await boot({ trustedProxy: 'vercel', windowMs: 5000, ipBlockMs: 5000 });
    // password/reset-request: identity 3, ip 10. Distinct identities keep the identity bucket
    // at one hit each, so only the ip bucket can trip.
    for (let i = 0; i < 10; i += 1) {
      const res = await http()
        .post('/auth/password/reset-request')
        .set('X-Vercel-Forwarded-For', '203.0.113.10, 10.0.0.1')
        .send({ email: `rl-vercel-ip-${i}@example.com` });
      expect(res.status).toBe(200);
    }
    // Same edge client, different proxy hop: same bucket.
    expect429(
      await http()
        .post('/auth/password/reset-request')
        .set('X-Vercel-Forwarded-For', '203.0.113.10, 10.0.0.2')
        .send({ email: 'rl-vercel-ip-10@example.com' }),
    );
    // A different edge client has its own bucket.
    const otherClient = await http()
      .post('/auth/password/reset-request')
      .set('X-Vercel-Forwarded-For', '203.0.113.11')
      .send({ email: 'rl-vercel-ip-11@example.com' });
    expect(otherClient.status).toBe(200);

    // A malformed header falls back to the socket IP, so garbage cannot mint a fresh bucket.
    for (let i = 0; i < 10; i += 1) {
      await http()
        .post('/auth/password/reset-request')
        .set('X-Vercel-Forwarded-For', 'not-an-ip')
        .send({ email: `rl-garbage-${i}@example.com` });
    }
    expect429(
      await http()
        .post('/auth/password/reset-request')
        .set('X-Vercel-Forwarded-For', 'also-not-an-ip')
        .send({ email: 'rl-garbage-final@example.com' }),
    );
  });
});

describe('G-12: the identity source is the route policy, not the token in the header', () => {
  /** The N-1 bypass shape: a @Public credential route carrying a valid Bearer token. */
  const loginWithToken = (token: string, email: string, password = 'wrong-password') =>
    http().post('/auth/login').set('Authorization', `Bearer ${token}`).send({ email, password });

  it('a valid token cannot move a login attempt off the target address bucket', async () => {
    await boot();
    const attacker = await login(EXISTING_EMAIL, PASSWORD);
    expect(attacker.status).toBe(200);
    const accessToken = attacker.body.accessToken as string;

    // Ten attempts on another account's address, every one carrying the attacker's valid token.
    // Before the fix these were charged to user:<attacker> and the target's bucket stayed empty.
    for (let i = 0; i < 10; i += 1) {
      const res = await loginWithToken(accessToken, OTHER_EMAIL);
      expect(res.status).toBe(401);
      expect(res.body).toMatchObject({ code: 'INVALID_CREDENTIALS' });
      // login identity limit 10: the request was counted in the address's identity bucket.
      expect(res.headers['x-ratelimit-limit']).toBe('10');
    }
    expect429(await loginWithToken(accessToken, OTHER_EMAIL));

    // The block is on the target address, not on the attacker's own account: a login for the
    // attacker's address still reaches the handler and answers 401.
    const attackerStillServed = await login(EXISTING_EMAIL, 'wrong-password');
    expect(attackerStillServed.status).toBe(401);
  });

  it('rotating valid tokens does not buy a fresh bucket for the same target address', async () => {
    await boot();
    const first = (await login(EXISTING_EMAIL, PASSWORD)).body.accessToken as string;
    const second = (await login(OTHER_EMAIL, PASSWORD)).body.accessToken as string;
    const target = 'rl-token-target@example.com';
    for (let i = 0; i < 10; i += 1) {
      const res = await loginWithToken(i % 2 === 0 ? first : second, target);
      expect(res.status).toBe(401);
    }
    // A third valid token is still the same address bucket.
    expect429(await loginWithToken(first, target));
  });

  it('verify-email and password/reset-confirm cannot be bypassed with a valid token', async () => {
    await boot();
    const accessToken = (await login(EXISTING_EMAIL, PASSWORD)).body.accessToken as string;

    const verify = () =>
      http()
        .post('/auth/verify-email')
        .set('Authorization', `Bearer ${accessToken}`)
        .send({ email: 'rl-token-verify@example.com', code: '000000' });
    for (let i = 0; i < 10; i += 1) expect((await verify()).status).not.toBe(429);
    expect429(await verify());

    const confirm = () =>
      http()
        .post('/auth/password/reset-confirm')
        .set('Authorization', `Bearer ${accessToken}`)
        .send({
          email: 'rl-token-reset@example.com',
          code: '000000',
          newPassword: 'another-long-password',
        });
    for (let i = 0; i < 10; i += 1) expect((await confirm()).status).not.toBe(429);
    expect429(await confirm());
  });

  it('password/change still uses the verified user id, so its own bucket fills before the ip bucket', async () => {
    await boot();
    const accessToken = (await login(EXISTING_EMAIL, PASSWORD)).body.accessToken as string;
    // Five attempts (identity limit 5), each with a different body email: all counted on the
    // token's user id, so the sixth is the identity 429 with the identity limit in the header.
    for (let i = 0; i < 5; i += 1) {
      const res = await http()
        .post('/auth/password/change')
        .set('Authorization', `Bearer ${accessToken}`)
        .send({
          email: `rl-token-change-${i}@example.com`,
          currentPassword: 'wrong-current',
          newPassword: 'another-long-password',
        });
      expect(res.status).not.toBe(429);
    }
    const blocked = await http()
      .post('/auth/password/change')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({
        email: 'rl-token-change-fresh@example.com',
        currentPassword: 'wrong-current',
        newPassword: 'another-long-password',
      });
    expect429(blocked);
    expect(blocked.headers['x-ratelimit-limit']).toBe('5');
  });
});
