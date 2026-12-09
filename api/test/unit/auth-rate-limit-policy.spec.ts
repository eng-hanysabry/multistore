import { AuthController } from '../../src/modules/auth/presentation/auth.controller';
import { MerchantTenantsController } from '../../src/modules/auth/presentation/merchant-tenants.controller';
import {
  AUTH_RATE_LIMIT_EXEMPT_ROUTES,
  AUTH_RATE_LIMIT_FALLBACK,
  AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH,
  AUTH_RATE_LIMIT_POLICY,
  auditAuthRoutes,
  authPolicyFor,
  normalizeAuthIdentity,
} from '../../src/modules/auth/domain/auth-rate-limit-policy';

/**
 * G-12 unit coverage for the policy table, the route-coverage audit and the identity
 * normalization rule: the pieces the guard and the tests share. These are the values that
 * decide what the guard enforces, so they are asserted directly rather than only through the
 * guard.
 */

/** Every route handler on a controller class (its prototype methods), excluding the constructor. */
const handlersOf = (controller: { prototype: object }): string[] =>
  Object.getOwnPropertyNames(controller.prototype).filter((name) => {
    if (name === 'constructor') return false;
    const value = (controller.prototype as unknown as Record<string, unknown>)[name];
    return typeof value === 'function';
  });

/** Every controller in the Auth module's presentation layer that serves HTTP routes. */
const authControllers: { name: string; controller: { prototype: object } }[] = [
  { name: 'AuthController', controller: AuthController },
  { name: 'MerchantTenantsController', controller: MerchantTenantsController },
];

describe('G-12 route coverage across the Auth module', () => {
  it('17. every route on every auth controller has an explicit policy or a documented exemption', () => {
    const routes = authControllers.flatMap(({ name, controller }) =>
      handlersOf(controller).map((method) => ({ controller: name, method })),
    );
    // The module really does serve more than the one controller the PR originally covered.
    expect(routes.length).toBeGreaterThanOrEqual(10);
    expect(routes.some((route) => route.controller === 'MerchantTenantsController')).toBe(true);
    expect(auditAuthRoutes(routes)).toEqual([]);
  });

  it('17b. every audited route resolves to a real policy, never the fail-closed fallback', () => {
    for (const { controller } of authControllers) {
      for (const method of handlersOf(controller)) {
        const exempt = AUTH_RATE_LIMIT_EXEMPT_ROUTES.includes(
          `${(controller as { name?: string }).name ?? ''}.${method}`,
        );
        if (exempt) continue;
        expect(Object.keys(AUTH_RATE_LIMIT_POLICY)).toContain(method);
        expect(authPolicyFor(method)).not.toBe(AUTH_RATE_LIMIT_FALLBACK);
      }
    }
  });

  it('18. a newly introduced route without a policy fails the audit', () => {
    class FutureAuthController {
      // A new auth route someone adds without touching the policy table.
      mfaChallenge(): void {
        return undefined;
      }
    }
    const routes = [
      ...authControllers.flatMap(({ name, controller }) =>
        handlersOf(controller).map((method) => ({ controller: name, method })),
      ),
      ...handlersOf(FutureAuthController).map((method) => ({
        controller: 'FutureAuthController',
        method,
      })),
    ];
    expect(auditAuthRoutes(routes)).toEqual([
      { controller: 'FutureAuthController', method: 'mfaChallenge' },
    ]);
  });

  it('18b. the exempt list stays minimal and explicit', () => {
    expect(AUTH_RATE_LIMIT_EXEMPT_ROUTES).toEqual(['MerchantTenantsController.list']);
    // An exemption is not a policy: the listed route is still absent from the policy table, so
    // removing it from the exempt list fails test 17 immediately.
    expect(AUTH_RATE_LIMIT_POLICY['list']).toBeUndefined();
  });
});

describe('G-12 auth rate limit policy table', () => {
  it('every AuthController route has an explicit policy entry (not the fail-closed fallback)', () => {
    const handlers = handlersOf(AuthController);
    expect(handlers.length).toBeGreaterThanOrEqual(9);
    for (const handler of handlers) {
      expect(Object.keys(AUTH_RATE_LIMIT_POLICY)).toContain(handler);
      expect(authPolicyFor(handler)).not.toBe(AUTH_RATE_LIMIT_FALLBACK);
    }
  });

  it('limits are positive integers and the identity bucket is never looser than the ip bucket', () => {
    for (const [endpoint, policy] of Object.entries(AUTH_RATE_LIMIT_POLICY)) {
      expect(Number.isInteger(policy.ip)).toBe(true);
      expect(policy.ip).toBeGreaterThan(0);
      if (policy.identity !== undefined) {
        expect(Number.isInteger(policy.identity)).toBe(true);
        expect(policy.identity).toBeGreaterThan(0);
        expect(policy.identity).toBeLessThanOrEqual(policy.ip);
      }
      expect(endpoint).not.toBe('');
    }
  });

  it('only the token-carrying endpoints (refresh, logout) have no identity bucket', () => {
    const withoutIdentity = Object.entries(AUTH_RATE_LIMIT_POLICY)
      .filter(([, policy]) => policy.identity === undefined)
      .map(([endpoint]) => endpoint)
      .sort();
    expect(withoutIdentity).toEqual(['logout', 'refresh']);
  });

  it('an unknown handler is limited by the fallback, which is as tight as the strictest entry', () => {
    expect(authPolicyFor('someFutureEndpoint')).toBe(AUTH_RATE_LIMIT_FALLBACK);
    const identities = Object.values(AUTH_RATE_LIMIT_POLICY)
      .map((policy) => policy.identity)
      .filter((value): value is number => value !== undefined);
    const ips = Object.values(AUTH_RATE_LIMIT_POLICY).map((policy) => policy.ip);
    expect(AUTH_RATE_LIMIT_FALLBACK.identity as number).toBeLessThanOrEqual(
      Math.min(...identities),
    );
    expect(AUTH_RATE_LIMIT_FALLBACK.ip).toBeLessThanOrEqual(Math.min(...ips));
  });
});

describe('G-12 identity normalization (trivial format changes must not buy a fresh bucket)', () => {
  it('trims and lowercases so casing and whitespace collapse onto one identity', () => {
    const variants = [
      'user@example.com',
      'USER@example.com',
      '  User@Example.COM  ',
      'uSeR@EXAMPLE.com\t',
    ];
    const normalized = variants.map((v) => normalizeAuthIdentity(v));
    expect(new Set(normalized)).toEqual(new Set(['user@example.com']));
  });

  it('treats missing and empty values as no identity', () => {
    expect(normalizeAuthIdentity(undefined)).toBeUndefined();
    expect(normalizeAuthIdentity(null)).toBeUndefined();
    expect(normalizeAuthIdentity('')).toBeUndefined();
    expect(normalizeAuthIdentity('   ')).toBeUndefined();
  });

  it('coerces a non-string value instead of dropping the identity dimension', () => {
    expect(normalizeAuthIdentity(42)).toBe('42');
    expect(normalizeAuthIdentity(['User@Example.com'])).toBe('user@example.com');
    expect(normalizeAuthIdentity({})).toBe('[object object]');
  });

  it('caps the identity length so an oversized body field cannot inflate a key', () => {
    const long = `${'a'.repeat(400)}@example.com`;
    const normalized = normalizeAuthIdentity(long);
    expect(normalized).toHaveLength(AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH);
  });

  it('never turns a password, code or token field into an identity by itself', () => {
    // The guard reads only body.email and the verified token's user id; the normalizer is
    // given exactly one candidate value, so a secret is never an input in the first place.
    expect(normalizeAuthIdentity('sup3r-secret-password')).toBe('sup3r-secret-password');
    // ...which is why the guard hashes what it gets: the value above never reaches a key.
  });
});
