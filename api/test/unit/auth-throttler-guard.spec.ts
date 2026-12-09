import { ExecutionContext, Type } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { ThrottlerException, ThrottlerStorageService } from '@nestjs/throttler';
import { AppConfig, parseConfig } from '../../src/common/config/app-config';
import {
  AUTH_RATE_LIMIT_FALLBACK,
  authPolicyFor,
} from '../../src/modules/auth/domain/auth-rate-limit-policy';
import { AuthController } from '../../src/modules/auth/presentation/auth.controller';
import {
  AuthRateLimitRequest,
  AuthThrottlerGuard,
  authIdentityOf,
  authIdentityTracker,
  authIpTracker,
  authPolicyForContext,
  authThrottlerOptions,
} from '../../src/modules/auth/presentation/auth-throttler.guard';

/**
 * G-12 unit coverage for the guard: real @nestjs/throttler storage, the production option
 * factory and a real ExecutionContext shape. Every case drives canActivate and observes the
 * allow/deny outcome, the response headers or the stored counters, so the tests fail if the
 * behaviour regresses rather than only if a helper changes.
 *
 * Bucket shape under test (policy table): login identity 10 / ip 60; logout and refresh ip 60
 * with no identity bucket; changePassword identity 5 / ip 60.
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

const contextFor = (
  handlerName: string,
  req: FakeRequest,
  controller: Type<unknown> = AuthController,
): Harness => {
  const res = {
    headers: {} as Record<string, unknown>,
    setHeader(name: string, value: unknown): void {
      res.headers[name] = value;
    },
  };
  const context = {
    getHandler: () => handlerFor(handlerName),
    getClass: () => controller,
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
  controller: Type<unknown> = AuthController,
): Promise<boolean> => guard.canActivate(contextFor(handlerName, req, controller).context);

/** Runs one request and returns the response headers it set (allow or reject alike). */
const headersOf = async (
  guard: AuthThrottlerGuard,
  handlerName: string,
  req: FakeRequest,
  controller: Type<unknown> = AuthController,
): Promise<Record<string, unknown>> => {
  const { context, headers } = contextFor(handlerName, req, controller);
  await guard.canActivate(context).catch(() => undefined);
  return headers;
};

interface Counter {
  /** Hits per throttler name ('ip' and 'default'). */
  hits: (name: string) => number;
  isBlocked: boolean;
  blockExpiresAt: number;
}

/** Stored counters as a list, so a test can see how many buckets one request created. */
const records = (storage: ThrottlerStorageService): Counter[] =>
  [...storage.storage.values()].map((record) => ({
    hits: (name: string) => record.totalHits.get(name) ?? 0,
    isBlocked: record.isBlocked,
    blockExpiresAt: record.blockExpiresAt,
  }));

describe('G-12 identity and ip buckets are independent', () => {
  it('1. keeps one identity budget across different client IPs', async () => {
    const { guard } = guardFor(config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'vercel' }));
    await guard.onModuleInit();
    const body = { email: 'victim@example.com', password: 'x' };
    // Ten attempts from ten different origins exhaust the identity budget (10/min).
    for (let i = 0; i < 10; i += 1) {
      await expect(
        allowed(
          guard,
          'login',
          request({ body, headers: { 'x-vercel-forwarded-for': `203.0.113.${i}` } }),
        ),
      ).resolves.toBe(true);
    }
    // An eleventh attempt from a brand-new origin is still rejected: the identity bucket has
    // no IP dimension, so rotating origins does not buy a fresh budget.
    await expect(
      allowed(
        guard,
        'login',
        request({ body, headers: { 'x-vercel-forwarded-for': '203.0.113.200' } }),
      ),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('2. keeps one ip budget across different identities', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    // login ip limit is 60: 60 distinct identities from one origin pass, the 61st does not,
    // even though every identity is below its own 10/min budget.
    for (let i = 0; i < 60; i += 1) {
      await expect(
        allowed(guard, 'login', request({ body: { email: `victim${i}@example.com` } })),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(guard, 'login', request({ body: { email: 'victim60@example.com' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('3. counts both buckets for the same identity and ip, without collapsing them', async () => {
    const { guard, storage } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com', password: 'x' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    await expect(allowed(guard, 'login', request({ body }))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    const counters = records(storage);
    // Two independent counters exist for this request: the blocked identity bucket and the
    // ip bucket, which has counted the same 11 requests and is far from its own limit.
    expect(counters).toHaveLength(2);
    const blocked = counters.filter((c) => c.isBlocked);
    expect(blocked).toHaveLength(1);
    // The blocked one is the identity bucket; the ip bucket has counted the same 11 requests
    // and is far from its own 60.
    expect(blocked[0]?.hits('default')).toBe(11);
    const ipBucket = counters.find((c) => !c.isBlocked);
    expect(ipBucket?.hits('ip')).toBe(11);
  });

  it('4. produces HTTP 429 from either bucket alone', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    // Identity bucket alone: same identity, same origin.
    await expect(allowed(guard, 'login', request({ body }))).rejects.toMatchObject({ status: 429 });

    const { guard: ipGuard } = guardFor(config());
    await ipGuard.onModuleInit();
    for (let i = 0; i < 60; i += 1) {
      await allowed(ipGuard, 'login', request({ body: { email: `v${i}@example.com` } }));
    }
    // Ip bucket alone: every identity fresh, one origin.
    await expect(
      allowed(ipGuard, 'login', request({ body: { email: 'v60@example.com' } })),
    ).rejects.toMatchObject({ status: 429 });
    expect(new ThrottlerException().getStatus()).toBe(429);
  });
});

describe('G-12 identity block lifecycle', () => {
  it('5. holds the identity block for the configured duration, past the window', async () => {
    const { guard } = guardFor(
      config({ AUTH_RATE_LIMIT_WINDOW_MS: '20', AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS: '200' }),
    );
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    await expect(allowed(guard, 'login', request({ body }))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    // Well past the 20 ms window, still inside the 200 ms block.
    await sleep(80);
    await expect(allowed(guard, 'login', request({ body }))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    await sleep(200);
    await expect(allowed(guard, 'login', request({ body }))).resolves.toBe(true);
  });

  it('5b. the default identity block is the configured 60-second policy', () => {
    const cfg = config();
    expect(cfg.authRateLimit.identityBlockMs).toBe(60_000);
    const options = authThrottlerOptions(cfg) as {
      throttlers: { name?: string; blockDuration?: number }[];
    };
    const throttlers = options.throttlers;
    const identity = throttlers.find((t) => t.name === undefined);
    expect(identity?.blockDuration).toBe(60_000);
  });

  it('6. repeated requests cannot extend the block', async () => {
    const { guard } = guardFor(
      config({ AUTH_RATE_LIMIT_WINDOW_MS: '20', AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS: '200' }),
    );
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    // Hammer the blocked bucket: every one of these is rejected, none may push the end of the
    // block further out.
    for (let i = 0; i < 20; i += 1) {
      await expect(allowed(guard, 'login', request({ body }))).rejects.toBeInstanceOf(
        ThrottlerException,
      );
      await sleep(5);
    }
    await sleep(220);
    await expect(allowed(guard, 'login', request({ body }))).resolves.toBe(true);
  });
});

describe('G-12 authenticated identity resolution', () => {
  it('7. keys password/change on req.auth.userId no matter what body.email says', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const userId = '11111111-1111-4111-8111-111111111111';
    // Five different body emails, one verified user: one bucket, exhausted at 5.
    for (let i = 0; i < 5; i += 1) {
      await expect(
        allowed(
          guard,
          'changePassword',
          request({
            body: {
              email: `attacker${i}@example.com`,
              currentPassword: 'a',
              newPassword: 'bbbbbbbb',
            },
            auth: { userId },
          }),
        ),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(
        guard,
        'changePassword',
        request({
          body: { email: 'yet-another@example.com', currentPassword: 'a', newPassword: 'bbbbbbbb' },
          auth: { userId },
        }),
      ),
    ).rejects.toBeInstanceOf(ThrottlerException);
    // The body email was never the identity.
    expect(
      authIdentityOf(
        request({
          body: { email: 'attacker0@example.com' },
          auth: { userId },
        }) as unknown as AuthRateLimitRequest,
        authPolicyFor({ controller: 'AuthController', method: 'changePassword' }),
      ),
    ).toBe(`user:${userId}`);
    // A different verified user is unaffected.
    await expect(
      allowed(
        guard,
        'changePassword',
        request({
          body: { currentPassword: 'a', newPassword: 'bbbbbbbb' },
          auth: { userId: '22222222-2222-4222-8222-222222222222' },
        }),
      ),
    ).resolves.toBe(true);
  });

  it('8. resolves an unauthenticated request from the body email, and skips identity without one', async () => {
    const { guard, storage } = guardFor(config());
    await guard.onModuleInit();
    // No token, no email: only the ip bucket exists for this request.
    await allowed(guard, 'login', request({ body: { password: 'x' } }));
    expect(records(storage)).toHaveLength(1);
    // No token, email present: the identity bucket appears beside the existing ip bucket.
    await allowed(guard, 'login', request({ body: { email: 'user@example.com' } }));
    expect(records(storage)).toHaveLength(2);
    // Casing and whitespace variants are the same identity.
    for (let i = 0; i < 9; i += 1) {
      const variant = ['user@example.com', 'User@Example.com', ' USER@EXAMPLE.COM '][
        i % 3
      ] as string;
      await allowed(guard, 'login', request({ body: { email: variant } }));
    }
    await expect(
      allowed(guard, 'login', request({ body: { email: 'uSeR@exAmple.com' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });
});

describe('G-12 refresh and logout are ip-only', () => {
  const token = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

  it.each(['refresh', 'logout'])('9/10. %s is limited by the ip bucket alone', async (handler) => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    for (let i = 0; i < 60; i += 1) {
      await expect(
        allowed(guard, handler, request({ body: { refreshToken: token } })),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(guard, handler, request({ body: { refreshToken: token } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it.each(['refresh', 'logout'])(
    '11. %s never creates an identity bucket from an email in the body',
    async (handler) => {
      const { guard, storage } = guardFor(config());
      await guard.onModuleInit();
      // One request that also carries an email: exactly one counter, the ip bucket.
      await allowed(
        guard,
        handler,
        request({ body: { refreshToken: token, email: 'a@example.com' } }),
      );
      expect(records(storage)).toHaveLength(1);
      // A flood of distinct emails from one origin is still bounded only by the ip limit.
      for (let i = 1; i < 60; i += 1) {
        await expect(
          allowed(
            guard,
            handler,
            request({ body: { refreshToken: token, email: `a${i}@example.com` } }),
          ),
        ).resolves.toBe(true);
      }
      expect(records(storage)).toHaveLength(1);
      await expect(
        allowed(
          guard,
          handler,
          request({ body: { refreshToken: token, email: 'last@example.com' } }),
        ),
      ).rejects.toBeInstanceOf(ThrottlerException);
    },
  );
});

describe('G-12 429 response headers describe the limiting bucket', () => {
  it('12/13/14. sets Retry-After, X-RateLimit-Limit and X-RateLimit-Remaining for each bucket', async () => {
    // Distinct block durations make it unambiguous which bucket answered.
    const cfg = config({
      AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS: '120000',
      AUTH_RATE_LIMIT_IP_BLOCK_MS: '30000',
    });
    const { guard } = guardFor(cfg);
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    const identityHeaders = await headersOf(guard, 'login', request({ body }));
    expect(Number(identityHeaders['Retry-After'])).toBeGreaterThan(60);
    expect(Number(identityHeaders['Retry-After'])).toBeLessThanOrEqual(120);
    expect(String(identityHeaders['X-RateLimit-Limit'])).toBe('10');
    expect(String(identityHeaders['X-RateLimit-Remaining'])).toBe('0');

    const { guard: ipGuard } = guardFor(cfg);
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
    expect(Number(ipHeaders['Retry-After'])).toBeLessThanOrEqual(30);
    expect(String(ipHeaders['X-RateLimit-Limit'])).toBe('60');
    expect(String(ipHeaders['X-RateLimit-Remaining'])).toBe('0');
    // The suffixed name the library would use never reaches a client.
    expect(ipHeaders['Retry-After-ip']).toBeUndefined();
  });

  it('14b. a successful request reports the remaining budget of the bucket it was counted in', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const headers = await headersOf(
      guard,
      'login',
      request({ body: { email: 'user@example.com' } }),
    );
    // The identity bucket is the tighter one for login (10 of 60), so it is the one reported.
    expect(String(headers['X-RateLimit-Limit'])).toBe('10');
    expect(String(headers['X-RateLimit-Remaining'])).toBe('9');
  });

  it('15. keeps throwing the framework ThrottlerException so the RATE_LIMITED envelope is unchanged', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'user@example.com' };
    for (let i = 0; i < 10; i += 1) await allowed(guard, 'login', request({ body }));
    await expect(allowed(guard, 'login', request({ body }))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    await expect(allowed(guard, 'login', request({ body }))).rejects.toMatchObject({
      message: 'ThrottlerException: Too Many Requests',
    });
  });
});

describe('G-12 client IP resolution under each trusted-proxy mode', () => {
  it('19. ignores spoofed forwarded headers in none mode', async () => {
    const { guard } = guardFor(config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'none' }));
    await guard.onModuleInit();
    // 60 requests from one socket, each with a different forged x-forwarded-for and a fresh
    // identity: only the socket IP is counted, so the 61st is rejected.
    for (let i = 0; i < 60; i += 1) {
      await expect(
        allowed(
          guard,
          'login',
          request({
            body: { email: `v${i}@example.com` },
            headers: {
              'x-forwarded-for': `203.0.113.${i}`,
              'x-vercel-forwarded-for': `198.18.${i}.1`,
            },
          }),
        ),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(
        guard,
        'login',
        request({
          body: { email: 'v60@example.com' },
          headers: { 'x-forwarded-for': '203.0.113.200', 'x-vercel-forwarded-for': '198.18.200.1' },
        }),
      ),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('20. trusts only the leftmost x-vercel-forwarded-for in vercel mode, and falls back on garbage', async () => {
    const { guard } = guardFor(config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'vercel' }));
    await guard.onModuleInit();
    const at = (header: string, email: string): FakeRequest =>
      request({ body: { email }, headers: { 'x-vercel-forwarded-for': header } });
    for (let i = 0; i < 60; i += 1) {
      await allowed(guard, 'login', at('203.0.113.10, 10.0.0.1', `v${i}@example.com`));
    }
    // Same edge-reported client, different proxy hop appended: same ip bucket.
    await expect(
      allowed(guard, 'login', at('203.0.113.10, 10.0.0.2', 'v60@example.com')),
    ).rejects.toBeInstanceOf(ThrottlerException);
    // A different edge-reported client is a different ip bucket.
    await expect(allowed(guard, 'login', at('203.0.113.11', 'v61@example.com'))).resolves.toBe(
      true,
    );
    // A malformed header falls back to the socket IP, so it shares the socket bucket instead
    // of minting a fresh one.
    const { guard: garbageGuard } = guardFor(config({ AUTH_RATE_LIMIT_TRUSTED_PROXY: 'vercel' }));
    await garbageGuard.onModuleInit();
    for (let i = 0; i < 60; i += 1) {
      await allowed(garbageGuard, 'login', at('not-an-ip', `g${i}@example.com`));
    }
    await expect(
      allowed(garbageGuard, 'login', at('also-not-an-ip', 'g60@example.com')),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });
});

describe('G-12 trackers never carry a secret or an unhashed identity', () => {
  it('hashes the identity alone, with no IP in it, and hashes the ip bucket separately', async () => {
    const cfg = config();
    const { guard, storage } = guardFor(cfg);
    await guard.onModuleInit();
    const secret = 'sup3r-secret-password';
    const email = 'user@example.com';
    await allowed(guard, 'login', request({ body: { email, password: secret } }));

    const identityTracker = authIdentityTracker(
      request({ body: { email, password: secret } }) as unknown as AuthRateLimitRequest,
      authPolicyFor({ controller: 'AuthController', method: 'login' }),
    );
    expect(identityTracker).toMatch(/^[a-f0-9]{64}$/);
    expect(identityTracker).not.toContain(email);
    expect(identityTracker).not.toContain(secret);
    expect(identityTracker).not.toContain('198.51.100.10');
    // Same identity from another origin: identical identity tracker (independent of IP).
    expect(
      authIdentityTracker(
        request({
          body: { email },
          socket: { remoteAddress: '198.51.100.99' },
        }) as unknown as AuthRateLimitRequest,
        authPolicyFor({ controller: 'AuthController', method: 'login' }),
      ),
    ).toBe(identityTracker);
    // The ip tracker is the other half, and does not contain the identity.
    const ipTracker = authIpTracker(request() as unknown as AuthRateLimitRequest, cfg);
    expect(ipTracker).toBe('198.51.100.10');
    // A refresh token is a secret: it never becomes an identity.
    expect(
      authIdentityTracker(
        request({
          body: { refreshToken: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' },
        }) as unknown as AuthRateLimitRequest,
        authPolicyFor({ controller: 'AuthController', method: 'refresh' }),
      ),
    ).toBeUndefined();

    for (const key of storage.storage.keys()) {
      expect(key).toMatch(/^[a-f0-9]{64}$/);
      expect(key).not.toContain(email);
      expect(key).not.toContain(secret);
    }
  });
});

describe('G-12 auth rate limit configuration', () => {
  it('defaults the window, the 60-second identity block and inherits the catalog proxy mode', () => {
    const cfg = config({ PUBLIC_CATALOG_TRUSTED_PROXY: 'vercel' });
    expect(cfg.authRateLimit).toEqual({
      windowMs: 60_000,
      identityBlockMs: 60_000,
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

  it('refuses to start in production without an explicit trusted-proxy answer', () => {
    const production = {
      NODE_ENV: 'production',
      DATABASE_URL: 'postgresql://multistore_app@localhost:5432/multistore',
      JWT_SECRET: 'production-test-jwt-secret-0123456789ab',
    };
    expect(() => parseConfig(production)).toThrow(/must be set explicitly in production/);
    expect(
      parseConfig({ ...production, AUTH_RATE_LIMIT_TRUSTED_PROXY: 'none' }).authRateLimit
        .trustedProxy,
    ).toBe('none');
    expect(
      parseConfig({ ...production, PUBLIC_CATALOG_TRUSTED_PROXY: 'vercel' }).authRateLimit
        .trustedProxy,
    ).toBe('vercel');
  });
});

describe('G-12 identity source is a per-route policy, never inferred from a token', () => {
  const attacker = { userId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' };

  it('21. a valid token cannot move a login attempt off the body email', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com', password: 'x' };
    // Ten attempts on the victim's address, each carrying the attacker's verified token. If the
    // token won the identity, they would be charged to the attacker's user id and the victim's
    // bucket would still be empty.
    for (let i = 0; i < 10; i += 1) {
      await expect(allowed(guard, 'login', request({ body, auth: attacker }))).resolves.toBe(true);
    }
    await expect(allowed(guard, 'login', request({ body, auth: attacker }))).rejects.toBeInstanceOf(
      ThrottlerException,
    );
    // The bucket is the address, and it is the same bucket the request would use with no token.
    const withToken = authIdentityTracker(
      request({ body, auth: attacker }) as unknown as AuthRateLimitRequest,
      authPolicyFor({ controller: 'AuthController', method: 'login' }),
    );
    const withoutToken = authIdentityTracker(
      request({ body }) as unknown as AuthRateLimitRequest,
      authPolicyFor({ controller: 'AuthController', method: 'login' }),
    );
    expect(withToken).toBe(withoutToken);
    expect(
      authIdentityOf(
        request({ body, auth: attacker }) as unknown as AuthRateLimitRequest,
        authPolicyFor({ controller: 'AuthController', method: 'login' }),
      ),
    ).toBe('victim@example.com');
  });

  it('22. rotating valid tokens does not give the target address a fresh budget', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    for (let i = 0; i < 10; i += 1) {
      await expect(
        allowed(guard, 'login', request({ body, auth: { userId: `rotating-token-${i}` } })),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(guard, 'login', request({ body, auth: { userId: 'rotating-token-fresh' } })),
    ).rejects.toBeInstanceOf(ThrottlerException);
  });

  it('23. a public credential route creates no bucket keyed on the caller token', async () => {
    const { guard, storage } = guardFor(config());
    await guard.onModuleInit();
    await allowed(
      guard,
      'login',
      request({ body: { email: 'victim@example.com' }, auth: attacker }),
    );
    // Exactly two counters: the address's identity bucket and the ip bucket. Nothing keyed on
    // the attacker's user id exists, so holding a token buys no extra budget on this route.
    expect(records(storage)).toHaveLength(2);
  });

  it.each(['register', 'verifyEmail', 'resendVerification', 'resetRequest', 'resetConfirm'])(
    '24. %s is charged to the body email even when a valid token is attached',
    async (handler) => {
      const { guard } = guardFor(config());
      await guard.onModuleInit();
      const body = { email: 'victim@example.com', password: 'x', code: '000000' };
      const limit = authPolicyFor({ controller: 'AuthController', method: handler })
        .identity as number;
      for (let i = 0; i < limit; i += 1) {
        await expect(allowed(guard, handler, request({ body, auth: attacker }))).resolves.toBe(
          true,
        );
      }
      await expect(
        allowed(guard, handler, request({ body, auth: attacker })),
      ).rejects.toBeInstanceOf(ThrottlerException);
    },
  );

  it('25. the authenticated route never falls back to a body email', () => {
    const noToken = request({
      body: { email: 'someone@example.com' },
    }) as unknown as AuthRateLimitRequest;
    // changePassword declares the token source: without a token there is no identity at all,
    // rather than the attacker-chosen body email.
    expect(
      authIdentityOf(
        noToken,
        authPolicyFor({ controller: 'AuthController', method: 'changePassword' }),
      ),
    ).toBeUndefined();
    // refresh and logout declare no identity dimension.
    expect(
      authIdentityOf(noToken, authPolicyFor({ controller: 'AuthController', method: 'refresh' })),
    ).toBeUndefined();
    expect(
      authIdentityOf(noToken, authPolicyFor({ controller: 'AuthController', method: 'logout' })),
    ).toBeUndefined();
    // The same body on a public credential route is the identity.
    expect(
      authIdentityOf(noToken, authPolicyFor({ controller: 'AuthController', method: 'login' })),
    ).toBe('someone@example.com');
    // And with a token present the authenticated route still uses the token, not the body.
    expect(
      authIdentityOf(
        request({
          body: { email: 'someone@example.com' },
          auth: attacker,
        }) as unknown as AuthRateLimitRequest,
        authPolicyFor({ controller: 'AuthController', method: 'changePassword' }),
      ),
    ).toBe(`user:${attacker.userId}`);
  });
});

describe('G-12 the policy is resolved per controller, not by the bare handler name', () => {
  /**
   * A second controller that reuses an existing handler name: the MINOR-1 collision. It has no
   * entry in the policy table, so its `changePassword` must get the fail-closed fallback and
   * never AuthController's authenticated entry.
   */
  class AuthRecoveryController {
    changePassword(): void {
      return undefined;
    }
  }

  const recoveryRoute = { controller: 'AuthRecoveryController', method: 'changePassword' };
  const shippedRoute = { controller: 'AuthController', method: 'changePassword' };

  it('26. two controllers with the same handler name get different limits and sources', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };

    expect(authPolicyFor(shippedRoute)).toEqual({ identity: 5, identityFrom: 'token', ip: 60 });
    expect(authPolicyFor(recoveryRoute)).toBe(AUTH_RATE_LIMIT_FALLBACK);

    // The colliding route reports its own policy in the headers, not the inherited one.
    const headers = await headersOf(
      guard,
      'changePassword',
      request({ body }),
      AuthRecoveryController,
    );
    expect(headers['X-RateLimit-Limit']).toBe(3);
    expect(headers['X-RateLimit-Limit-ip']).toBe(10);
  });

  it('27. the colliding route is charged to the body email and gets an identity bucket at all', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const attacker = { userId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' };
    const body = { email: 'victim@example.com' };

    // The fallback identity limit is 3: three attempts on one address, then a 429. Under a
    // handler-name-only lookup this route took 'token', found no verified user on a public
    // request, skipped the identity bucket, and would have allowed every one of them.
    for (let i = 0; i < 3; i += 1) {
      await expect(
        allowed(guard, 'changePassword', request({ body }), AuthRecoveryController),
      ).resolves.toBe(true);
    }
    await expect(
      allowed(guard, 'changePassword', request({ body }), AuthRecoveryController),
    ).rejects.toBeInstanceOf(ThrottlerException);

    // A token the caller attaches does not move the attempt onto the caller's account.
    const withToken = authIdentityTracker(
      request({ body, auth: attacker }) as unknown as AuthRateLimitRequest,
      authPolicyFor(recoveryRoute),
    );
    const withoutToken = authIdentityTracker(
      request({ body }) as unknown as AuthRateLimitRequest,
      authPolicyFor(recoveryRoute),
    );
    expect(withToken).toBe(withoutToken);
  });

  it('28. every resolution path reads the controller-aware key', () => {
    const { context: shippedContext } = contextFor('changePassword', request({}), AuthController);
    const { context: recoveryContext } = contextFor(
      'changePassword',
      request({}),
      AuthRecoveryController,
    );
    expect(authPolicyForContext(shippedContext)).toBe(authPolicyFor(shippedRoute));
    expect(authPolicyForContext(recoveryContext)).toBe(AUTH_RATE_LIMIT_FALLBACK);

    // The limit functions the production options hand the library are the route's own.
    const options = authThrottlerOptions(config()) as {
      throttlers: { name?: string; limit: (context: ExecutionContext) => number }[];
    };
    const ipLimit = options.throttlers.find((t) => t.name === 'ip')?.limit as (
      context: ExecutionContext,
    ) => number;
    const identityLimit = options.throttlers.find((t) => t.name === undefined)?.limit as (
      context: ExecutionContext,
    ) => number;
    expect(ipLimit(shippedContext)).toBe(60);
    expect(ipLimit(recoveryContext)).toBe(10);
    expect(identityLimit(shippedContext)).toBe(5);
    expect(identityLimit(recoveryContext)).toBe(3);
  });

  it('29. two controllers sharing a handler name never share a counter', async () => {
    const { guard, storage } = guardFor(config());
    await guard.onModuleInit();
    const body = { email: 'victim@example.com' };
    const auth = { userId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' };
    await allowed(guard, 'changePassword', request({ body, auth }), AuthController);
    await allowed(guard, 'changePassword', request({ body, auth }), AuthRecoveryController);
    // Two requests on two routes: four counters, one identity and one ip per route, none merged.
    const counters = records(storage);
    expect(counters).toHaveLength(4);
    expect(counters.filter((c) => c.hits('default') === 1)).toHaveLength(2);
    expect(counters.filter((c) => c.hits('ip') === 1)).toHaveLength(2);
  });

  it('30. the shipped authenticated route keeps its own limits in the same harness', async () => {
    const { guard } = guardFor(config());
    await guard.onModuleInit();
    const headers = await headersOf(
      guard,
      'changePassword',
      request({
        body: { email: 'attacker@example.com' },
        auth: { userId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' },
      }),
    );
    expect(headers['X-RateLimit-Limit']).toBe(5);
    expect(headers['X-RateLimit-Limit-ip']).toBe(60);
  });
});
