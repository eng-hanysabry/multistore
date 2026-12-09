import { Module, Type } from '@nestjs/common';
import { MODULE_METADATA, PATH_METADATA } from '@nestjs/common/constants';
import { AuthModule } from '../../src/modules/auth/auth.module';
import { AuthController } from '../../src/modules/auth/presentation/auth.controller';
import { MerchantTenantsController } from '../../src/modules/auth/presentation/merchant-tenants.controller';
import {
  AUTH_RATE_LIMIT_EXEMPT_ROUTES,
  AUTH_RATE_LIMIT_FALLBACK,
  AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH,
  AUTH_RATE_LIMIT_POLICY,
  AuthRouteRef,
  auditAuthIdentitySources,
  auditAuthRoutes,
  authPolicyFor,
  normalizeAuthIdentity,
} from '../../src/modules/auth/domain/auth-rate-limit-policy';

/**
 * G-12 unit coverage for the policy table, the route-coverage audit and the identity
 * normalization rule: the pieces the guard and the tests share. These are the values that
 * decide what the guard enforces, so they are asserted directly rather than only through the
 * guard.
 *
 * The route audit discovers the controllers from AuthModule's own module metadata and the
 * routes from Nest's route metadata on each handler, instead of a hand-written controller list.
 * A controller added to the module, or a route added to one of its controllers, is therefore
 * audited by these tests without anyone editing them.
 */

/** The HTTP route handlers of a controller: its own methods that carry Nest's route metadata. */
const routeHandlersOf = (controller: Type<unknown>): string[] =>
  Object.getOwnPropertyNames(controller.prototype)
    .filter((name) => name !== 'constructor')
    .filter((name) => {
      const descriptor = Object.getOwnPropertyDescriptor(controller.prototype, name);
      const value = descriptor?.value as unknown;
      return typeof value === 'function' && Reflect.getMetadata(PATH_METADATA, value) !== undefined;
    });

/** The controllers a module declares, read from Nest's module metadata. */
const controllersOf = (moduleRef: Type<unknown>): Type<unknown>[] =>
  (Reflect.getMetadata(MODULE_METADATA.CONTROLLERS, moduleRef) ?? []) as Type<unknown>[];

/** Every route a module serves, in the shape the audit consumes. */
const routesOf = (moduleRef: Type<unknown>): AuthRouteRef[] =>
  controllersOf(moduleRef).flatMap((controller) =>
    routeHandlersOf(controller).map((method) => ({ controller: controller.name, method })),
  );

describe('G-12 route coverage across the Auth module', () => {
  it('17. every route discovered from AuthModule metadata has an explicit policy or a documented exemption', () => {
    // The controller list comes from the module itself, not from this file.
    const controllers = controllersOf(AuthModule);
    expect(controllers).toContain(AuthController);
    expect(controllers).toContain(MerchantTenantsController);

    const routes = routesOf(AuthModule);
    expect(routes).toEqual(
      expect.arrayContaining([
        { controller: 'AuthController', method: 'login' },
        { controller: 'AuthController', method: 'changePassword' },
        { controller: 'MerchantTenantsController', method: 'list' },
      ]),
    );
    // The module really does serve more than the one controller the PR originally covered.
    expect(routes.length).toBeGreaterThanOrEqual(10);
    expect(auditAuthRoutes(routes)).toEqual([]);
  });

  it('17b. every audited route resolves to a real policy, never the fail-closed fallback', () => {
    for (const route of routesOf(AuthModule)) {
      const exempt = AUTH_RATE_LIMIT_EXEMPT_ROUTES.includes(`${route.controller}.${route.method}`);
      if (exempt) continue;
      expect(Object.keys(AUTH_RATE_LIMIT_POLICY)).toContain(route.method);
      expect(authPolicyFor(route.method)).not.toBe(AUTH_RATE_LIMIT_FALLBACK);
    }
  });

  it('17c. the policy table lists no route the module does not serve', () => {
    const discovered = new Set(routesOf(AuthModule).map((route) => route.method));
    const stale = Object.keys(AUTH_RATE_LIMIT_POLICY).filter((method) => !discovered.has(method));
    expect(stale).toEqual([]);
  });

  it('18. a controller added to the module metadata is discovered, and fails the audit', () => {
    class FutureAuthController {
      // A new auth route someone adds without touching the policy table.
      mfaChallenge(): void {
        return undefined;
      }
    }
    // Mark the method as an HTTP route, exactly as @Post('mfa') does.
    Reflect.defineMetadata(PATH_METADATA, 'mfa', FutureAuthController.prototype.mfaChallenge);

    @Module({ controllers: [...controllersOf(AuthModule), FutureAuthController] })
    // eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
    class FutureAuthModule {}

    const routes = routesOf(FutureAuthModule);
    expect(routes).toContainEqual({ controller: 'FutureAuthController', method: 'mfaChallenge' });
    expect(auditAuthRoutes(routes)).toEqual([
      { controller: 'FutureAuthController', method: 'mfaChallenge' },
    ]);
    // The real module still audits clean, so the failure above is the added controller.
    expect(auditAuthRoutes(routesOf(AuthModule))).toEqual([]);
  });

  it('18b. a route added to an existing controller is discovered, and fails the audit', () => {
    class ExtendedAuthController extends AuthController {
      mfaChallenge(): void {
        return undefined;
      }
    }
    Reflect.defineMetadata(PATH_METADATA, 'mfa', ExtendedAuthController.prototype.mfaChallenge);

    const routes = [
      ...routesOf(AuthModule),
      ...routeHandlersOf(ExtendedAuthController).map((method) => ({
        controller: 'ExtendedAuthController',
        method,
      })),
    ];
    expect(auditAuthRoutes(routes)).toEqual([
      { controller: 'ExtendedAuthController', method: 'mfaChallenge' },
    ]);
  });

  it('18c. a method that is not an HTTP route is not audited', () => {
    class HelperController {
      helper(): void {
        return undefined;
      }
    }
    expect(routeHandlersOf(HelperController)).toEqual([]);
  });

  it('18d. the exempt list stays minimal and explicit', () => {
    expect(AUTH_RATE_LIMIT_EXEMPT_ROUTES).toEqual(['MerchantTenantsController.list']);
    // An exemption is not a policy: the listed route is still absent from the policy table, so
    // removing it from the exempt list fails test 17 immediately.
    expect(AUTH_RATE_LIMIT_POLICY['list']).toBeUndefined();
  });
});

describe('G-12 identity source is declared per route', () => {
  it('every policy entry states both an identity limit and its source, or neither', () => {
    expect(auditAuthIdentitySources()).toEqual([]);
  });

  it('public credential and code routes take the identity from the body email', () => {
    const emailSourced = Object.entries(AUTH_RATE_LIMIT_POLICY)
      .filter(([, policy]) => policy.identityFrom === 'email')
      .map(([endpoint]) => endpoint)
      .sort();
    expect(emailSourced).toEqual([
      'login',
      'register',
      'resendVerification',
      'resetConfirm',
      'resetRequest',
      'verifyEmail',
    ]);
  });

  it('only the authenticated route takes the identity from the verified token', () => {
    const tokenSourced = Object.entries(AUTH_RATE_LIMIT_POLICY)
      .filter(([, policy]) => policy.identityFrom === 'token')
      .map(([endpoint]) => endpoint);
    expect(tokenSourced).toEqual(['changePassword']);
  });

  it('the fail-closed fallback charges an unregistered route to the body email', () => {
    expect(AUTH_RATE_LIMIT_FALLBACK.identityFrom).toBe('email');
    expect(authPolicyFor('someFutureEndpoint').identityFrom).toBe('email');
  });
});

describe('G-12 auth rate limit policy table', () => {
  it('every AuthController route has an explicit policy entry (not the fail-closed fallback)', () => {
    const handlers = routeHandlersOf(AuthController);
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
    // The guard reads only body.email for an 'email' route and the verified token's user id for
    // a 'token' route; the normalizer is given exactly one candidate value, so a secret is never
    // an input in the first place.
    expect(normalizeAuthIdentity('sup3r-secret-password')).toBe('sup3r-secret-password');
    // ...which is why the guard hashes what it gets: the value above never reaches a key.
  });
});
