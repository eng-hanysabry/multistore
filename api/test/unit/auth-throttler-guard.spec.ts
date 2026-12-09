import { ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { ThrottlerException, ThrottlerStorageService } from '@nestjs/throttler';
import { AppConfig, parseConfig } from '../../src/common/config/app-config';
import { AuthController } from '../../src/modules/auth/presentation/auth.controller';
import {
  AuthRateLimitRequest,
  AuthThrottlerGuard,
  authIdentityOf,
  authIdentityTracker,
  authIpTracker,
  authThrottlerOptions,
} from '../../src/modules/auth/presentation/auth-throttler.guard';

/**
 * G-12 unit coverage for the guard itself: real @nestjs/throttler storage, the production
 * option factory, and a real ExecutionContext shape. Nothing here asserts configuration
 * values in isolation — every case drives canActivate and observes the allow/deny outcome,
 * the counter keys that were created, or the tracker strings.
 */

const env = (over: Record<string, string> = {}): Record<string, string> => ({
  NODE_ENV: 'test',
  DATABASE_URL: 'postgresql://multistore_app@localhost:5432/multistore',
  JWT_SECRET: 'unit-test-jwt-secret-0123456789abcdef',
  ...over,
});

const config = (over: Record<string, string> = {}): AppConfig => parseConfig(env(over));

interface FakeRequest {
  headers: Record<string, string>;
  socket: { remoteAddress: string };
  body?: unknown;
  auth?: { userId: string };
}

const request = (over: Partial<FakeRequest> = {}): FakeRequest => ({
  headers: {},
  socket: { remoteAddress: '198.51.100.10' },
  body: {},
  ...over,
});

/** A handler function whose `.name` is the controller method the guard will resolve. */
const handlerFor = (name: string): (() => void) => {
  const handler = (): void => undefined;
  Object.defineProperty(handler, 'name', { value: name });
  return handler;
};

interface Harness {
  context: ExecutionContext;
  headers: Record<string, unknown>;
}

const contextFor = (handlerName: string, req: FakeRequest): Harness => {
  const res = {
    headers: {} as Record<string, unknown>,
    setHeader(name: string, value: unknown): void {
      res.headers[name] = value;
    },
  };
  const context = {
    getHandler: () => handlerFor(handlerName),
    getClass: () => AuthController,
    switchToHttp: () => ({
      getRequest: () => req,
      getResponse: () => res,
    }),
  } as unknown as ExecutionContext;
  return { context, headers: res.headers };
};

const guardFor = (
  cfg: AppConfig,
): { guard: AuthThrottlerGuard; storage: ThrottlerStorageService } => {
  const storage = new ThrottlerStorageService();
  const guard = new AuthThrottlerGuard(authThrottlerOptions(cfg), storage, new Reflector(), cfg);
  return { guard, storage };
};

const sleep = (ms: number): Promise<void> => new Promise((resolve) => setTimeout(resolve, ms));

const allowed = async (
  guard: AuthThrottlerGuard,
  handlerName: string,
  req: FakeRequest,
): Promise<boolean> => guard.canActivate(contextFor(handlerName, req).context);

/** Runs one request and returns the response headers it set (allow or reject alike). */
const headersOf = async (
  guard: AuthThrottlerGuard,
  handlerName: string,
  req: FakeRequest,
): Promise<Record<string, unknown>> => {
  const { context, headers } = contextFor(handlerName, req);
  await guard.canActivate(context).catch(() => undefined);
  return headers;
};

describe('G-12 auth throttler: allow / reject behaviour (real storage)', () => {
  it('allows every request below the configured limit', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    for (let i = 0; i < 10; i += 1) {
      await expect(
        allowed(guard, 'login', request({ body: { email: 'user@example.com', password: 'x' } })),
      ).resolves.toBe(true);
    }
  });

  it('rejects the first request that exceeds the limit, with a ThrottlerException', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const req = request({ body: { email: 'user@example.com', password: 'x' } });
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', req);
    await expect(allowed(guard, 'login', req)).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('resets after the window expires', async () => {
    const { guard } = guardFor(
      config({ AUTH_RATE_LIMIT_WINDOW_MS: '40', AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS: '40' }),
    );
    await guard.onModuleInit();
    const req = request({ body: { email: 'user@example.com', password: 'x' } });
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', req);
    await expect(allowed(guard, 'login', req)).rejects.toBeInstanceOf(ThrottlerException);
    await sleep(80);
    await expect(allowed(guard, 'login', req)).resolves.toBe(true);
  });

  it('keeps the identity blocked for the configured block duration, past the window', async () => {
    const { guard } = guardFor(
      config({ AUTH_RATE_LIMIT_WINDOW_MS: '20', AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS: '200' }),
    );
    await guard.onModuleInit();
    const req = request({ body: { email: 'user@example.com', password: 'x' } });
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', req);
    await expect(allowed(guard, 'login', req)).rejects.toBeInstanceOf(ThrottlerException);
    // Well past the 20 ms window, still inside the 200 ms block: the limit must still hold.
    await sleep(80);
    await expect(allowed(guard, 'login', req)).rejects.toBeInstanceOf(ThrottlerException);
    await sleep(200);
    await expect(allowed(guard, 'login', req)).resolves.toBe(true);
  });

  it('enforces independent buckets per endpoint', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const login = request({ body: { email: 'user@example.com', password: 'x' } });
    for (let i = 0; i < 11; i += 1) {
      await allowed(guard, 'login', login).catch(() => false);
    }
    // The exhausted login bucket does not touch another auth endpoint.
    await expect(
      allowed(guard, 'resetRequest', request({ body: { email: 'user@example.com' } })),
    ).resolves.toBe(true);
  });
});

describe('G-12 auth throttler: tracking keys and identity normalization', () => {
  it('collapses casing and whitespace variants onto one bucket (no trivial bypass)', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const variants = ['user@example.com', 'User@Example.com', ' USER@EXAMPLE.COM '];
    for (let i = 0; i < 10; i += 1) {
      await allowed(guard, 'login', request({ body: { email: variants[i % variants.length] } }));
    }
    await expect(
      allowed(guard, 'login', request({ body: { email: 'uSeR@exAmple.com' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('gives each client IP its own bucket and ignores spoofed forwarded headers in none mode', async () => {
    const cfg = config({ PUBLIC_CATALOG_TRUSTED_PROXY: 'none' });
    const { guard } = guardFor(cfg);
    await guard.onModuleInit();
    const body = { email: 'user@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    // A spoofed X-Forwarded-For must not mint a fresh identity for the same socket IP.
    await expect(
      allowed(guard, 'login', request({ body, headers: { 'x-forwarded-for': '203.0.113.99' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
    // A genuinely different socket IP is a different client.
    await expect(
      allowed(guard, 'login', request({ body, socket: { remoteAddress: '198.51.100.11' } })),
    ).resolves.toBe(true);
  });

  it('trusts the leftmost x-vercel-forwarded-for only in vercel mode', async () => {
    const cfg = config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'vercel' });
    const { guard } = guardFor(cfg);
    await guard.onModuleInit();
    const body = { email: 'user@example.com' };
    const at = (header: string) => request({ body, headers: { 'x-vercel-forwarded-for': header } });
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', at('203.0.113.10, 10.0.0.1'));
    await expect(allowed(guard, 'login', at('203.0.113.10, 10.0.0.2'))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    await expect(allowed(guard, 'login', at('203.0.113.11'))).resolves.toBe(true);
  });

  it('never puts an email address, password or refresh token in a tracker or a counter key', async () => {
    const cfg = config();
    const { guard, storage } = guardFor(cfg);
    await guard.onModuleInit();
    const secret = 'sup3r-secret-password';
    const email = 'user@example.com';
    await allowed(guard, 'login', request({ body: { email, password: secret } }));

    const identityTracker = authIdentityTracker(
      request({ body: { email, password: secret } }) as unknown as AuthRateLimitRequest,
      cfg,
    );
    expect(identityTracker).toMatch(/^198\.51\.100\.10\|[a-f0-9]{64}$/);
    expect(identityTracker).not.toContain(email);
    expect(identityTracker).not.toContain(secret);

    // The refresh token is a secret and must never become an identity: ip only.
    const refreshTracker = authIdentityTracker(
      request({
        body: { refreshToken: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' },
      }) as unknown as AuthRateLimitRequest,
      cfg,
    );
    expect(refreshTracker).toBe(authIpTracker(request() as unknown as AuthRateLimitRequest, cfg));
    expect(refreshTracker).not.toContain('aaaaaaaa-bbbb');

    for (const key of storage.storage.keys()) {
      expect(key).toMatch(/^[a-f0-9]{64}$/);
      expect(key).not.toContain(email);
      expect(key).not.toContain(secret);
    }
  });

  it('uses the verified user id (not the token) for the authenticated route', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const authed = request({
      body: { currentPassword: 'a', newPassword: 'bbbbbbbb' },
      auth: { userId: '11111111-1111-4111-8111-111111111111' },
    });
    expect(authIdentityOf(authed as unknown as AuthRateLimitRequest)).toBe(
      'user:11111111-1111-4111-8111-111111111111',
    );
    for (let i = 0; i < 5; i += 1) await allowed(guard, 'changePassword', authed);
    await expect(allowed(guard, 'changePassword', authed)).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    // Another user is unaffected by that bucket.
    const other = request({
      body: { currentPassword: 'a', newPassword: 'bbbbbbbb' },
      auth: { userId: '22222222-2222-4222-8222-222222222222' },
    });
    await expect(allowed(guard, 'changePassword', other)).resolves.toBe(true);
  });

  it('limits one origin across many identities (credential stuffing) with the ip bucket', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    // login ip limit is 60: 61 distinct identities from one IP must not all get through.
    for (let i = 0; i < 60; i += 1) {
      await expect(
        allowed(guard, 'login', request({ body: { email: `victim${i}@example.com` } })),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(guard, 'login', request({ body: { email: 'victim60@example.com' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('applies the ip-only bucket to refresh, where the identity bucket is skipped', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const req = request({ body: { refreshToken: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } });
    for (let i = 0; i < 60; i += 1) {
      await expect(allowed(guard, 'refresh', req)).resolves.toBe(true);
    }
    await expect(allowed(guard, 'refresh', req)).rejects.toBeInstanceOf(ThrottlerException);
  });
});

describe('G-12 auth throttler: 429 response headers', () => {
  it('sets the standard Retry-After header whichever bucket was exceeded', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    // Identity bucket 429 (default throttler, suffix-free by construction).
    const identity = request({ body: { email: 'user@example.com' } });
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', identity);
    const identityHeaders = await headersOf(guard, 'login', identity);
    expect(Number(identityHeaders['Retry-After'])).toBeGreaterThan(0);

    // Ip bucket 429: the library would name it 'Retry-After-ip'; the guard keeps the
    // standard name so the documented 429 shape does not depend on which bucket tripped.
    const { guard: ipGuard } = guardFor(config());
    await ipGuard.onModuleInit();
    for (let i = 0; i < 60; i += 1) {
      await allowed(ipGuard, 'login', request({ body: { email: `v${i}@example.com` } }));
    }
    const ipHeaders = await headersOf(
      ipGuard,
      'login',
      request({ body: { email: 'v60@example.com' } }),
    );
    expect(Number(ipHeaders['Retry-After'])).toBeGreaterThan(0);
    expect(ipHeaders['Retry-After-ip']).toBeUndefined();
  });
});

describe('G-12 auth rate limit configuration', () => {
  it('defaults the window and block durations and inherits the catalog trusted-proxy mode', () => {
    const cfg = config({ PUBLIC_CATALOG_TRUSTED_PROXY: 'vercel' });
    expect(cfg.authRateLimit).toEqual({
      windowMs: 60_000,
      identityBlockMs: 300_000,
      ipBlockMs: 60_000,
      trustedProxy: 'vercel',
    });
  });

  it('accepts explicit auth values and rejects non-integers', () => {
    const cfg = config({
      AUTH_RATE_LIMIT_WINDOW_MS: '1000',
      AUTH_RATE_LIMIT_TRUSTED_PROXY: 'none',
    });
    expect(cfg.authRateLimit.windowMs).toBe(1000);
    expect(() => config({ AUTH_RATE_LIMIT_WINDOW_MS: '0' })).toThrow(/AUTH_RATE_LIMIT_WINDOW_MS/);
    expect(() => config({ AUTH_RATE_LIMIT_IP_BLOCK_MS: 'abc' })).toThrow(
      /AUTH_RATE_LIMIT_IP_BLOCK_MS/,
    );
    expect(() => config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'yes' })).toThrow(
      /AUTH_RATE_LIMIT_TRUSTED_PROXY/,
    );
  });
});
