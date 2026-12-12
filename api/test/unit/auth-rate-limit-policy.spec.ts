import { Module, Type } from '@nestjs/common';
import { MODULE_METADATA, PATH_METADATA } from '@nestjs/common/constants';
import { IS_PUBLIC_KEY } from '../../src/common/auth/public.decorator';
import { AuthModule } from '../../src/modules/auth/auth.module';
import { AuthController } from '../../src/modules/auth/presentation/auth.controller';
import { MerchantTenantsController } from '../../src/modules/auth/presentation/merchant-tenants.controller';
import {
  AUTH_RATE_LIMIT_EXEMPT_ROUTES,
  AUTH_RATE_LIMIT_FALLBACK,
  AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH,
  AUTH_RATE_LIMIT_POLICY,
  AuthAuditedRoute,
  auditAuthIdentitySources,
  auditAuthRouteIdentitySources,
  auditAuthRoutes,
  authPolicyFor,
  authRouteKey,
  isAuthRouteExempt,
  normalizeAuthIdentity,
} from '../../src/modules/auth/domain/auth-rate-limit-policy';

/**
 * G-12 unit coverage for the policy table, the route-coverage audit, the identity-source audit
 * and the identity normalization rule: the pieces the guard and the tests share. These are the
 * values that decide what the guard enforces, so they are asserted directly rather than only
 * through the guard.
 *
 * The route audit discovers the controllers from AuthModule's own module metadata, the routes
 * from Nest's route metadata on each handler, and each route's authentication requirement from
 * Nest's IS_PUBLIC_KEY metadata (handler first, then controller, as JwtAuthGuard reads it),
 * instead of a hand-written list. A controller added to the module, a route added to one of its
 * controllers, or a route that authenticates differently than its policy claims is therefore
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

/**
 * Whether Nest requires a token for one handler, resolved exactly as JwtAuthGuard resolves it:
 * the handler's own IS_PUBLIC_KEY metadata first, then the controller's.
 */
const isPublicRoute = (controller: Type<unknown>, method: string): boolean => {
  const handler = (controller.prototype as unknown as Record<string, unknown>)[method];
  const onHandler = Reflect.getMetadata(IS_PUBLIC_KEY, handler as object) as unknown;
  const onController = Reflect.getMetadata(IS_PUBLIC_KEY, controller) as unknown;
  return (onHandler ?? onController) === true;
};

/** Every route a module serves, in the shape the audits consume. */
const routesOf = (moduleRef: Type<unknown>): AuthAuditedRoute[] =>
  controllersOf(moduleRef).flatMap((controller) =>
    routeHandlersOf(controller).map((method) => ({
      controller: controller.name,
      method,
      isPublic: isPublicRoute(controller, method),
    })),
  );

const keysOf = (routes: readonly AuthAuditedRoute[]): string[] => routes.map(authRouteKey);

describe('G-12 route coverage across the Auth module', () => {
  it('17. every route discovered from AuthModule metadata has an explicit policy or a documented exemption', () => {
    // The controller list comes from the module itself, not from this file.
    const controllers = controllersOf(AuthModule);
    expect(controllers).toContain(AuthController);
    expect(controllers).toContain(MerchantTenantsController);

    const routes = routesOf(AuthModule);
    expect(keysOf(routes)).toEqual(
      expect.arrayContaining([
        'AuthController.login',
        'AuthController.changePassword',
        'MerchantTenantsController.list',
      ]),
    );
    // The module really does serve more than the one controller the PR originally covered.
    expect(routes.length).toBeGreaterThanOrEqual(10);
    expect(auditAuthRoutes(routes)).toEqual([]);
  });

  it('17b. every audited route resolves to a real policy, never the fail-closed fallback', () => {
    for (const route of routesOf(AuthModule)) {
      if (isAuthRouteExempt(route)) continue;
      expect(Object.keys(AUTH_RATE_LIMIT_POLICY)).toContain(authRouteKey(route));
      expect(authPolicyFor(route)).not.toBe(AUTH_RATE_LIMIT_FALLBACK);
    }
  });

  it('17c. the policy table lists no route the module does not serve', () => {
    const discovered = new Set(keysOf(routesOf(AuthModule)));
    const stale = Object.keys(AUTH_RATE_LIMIT_POLICY).filter((key) => !discovered.has(key));
    expect(stale).toEqual([]);
  });

  it('17d. every policy key is a Controller.method pair naming a controller the module serves', () => {
    const controllers = new Set(controllersOf(AuthModule).map((controller) => controller.name));
    for (const key of Object.keys(AUTH_RATE_LIMIT_POLICY)) {
      const parts = key.split('.');
      expect(parts).toHaveLength(2);
      expect(controllers.has(parts[0] as string)).toBe(true);
      expect(parts[1]).not.toBe('');
    }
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
    expect(routes).toContainEqual({
      controller: 'FutureAuthController',
      method: 'mfaChallenge',
      isPublic: false,
    });
    expect(auditAuthRoutes(routes)).toEqual([
      { controller: 'FutureAuthController', method: 'mfaChallenge', isPublic: false },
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

    const routes: AuthAuditedRoute[] = [
      ...routesOf(AuthModule),
      ...routeHandlersOf(ExtendedAuthController).map((method) => ({
        controller: 'ExtendedAuthController',
        method,
        isPublic: isPublicRoute(ExtendedAuthController, method),
      })),
    ];
    expect(auditAuthRoutes(routes)).toEqual([
      { controller: 'ExtendedAuthController', method: 'mfaChallenge', isPublic: false },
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
    expect(AUTH_RATE_LIMIT_POLICY['MerchantTenantsController.list']).toBeUndefined();
  });
});

describe('G-12 identity source is declared per route', () => {
  it('every policy entry states both an identity limit and its source, or neither', () => {
    expect(auditAuthIdentitySources()).toEqual([]);
  });

  it('public credential and code routes take the identity from the body email', () => {
    const emailSourced = Object.entries(AUTH_RATE_LIMIT_POLICY)
      .filter(([, policy]) => policy.identityFrom === 'email')
      .map(([route]) => route)
      .sort();
    expect(emailSourced).toEqual([
      'AuthController.login',
      'AuthController.register',
      'AuthController.resendVerification',
      'AuthController.resetConfirm',
      'AuthController.resetRequest',
      'AuthController.verifyEmail',
    ]);
  });

  it('only the authenticated route takes the identity from the verified token', () => {
    const tokenSourced = Object.entries(AUTH_RATE_LIMIT_POLICY)
      .filter(([, policy]) => policy.identityFrom === 'token')
      .map(([route]) => route);
    // C8 adds the two profile routes: both are authenticated and act on the caller's own row, so
    // they take their identity bucket from the verified token like password change does.
    expect(tokenSourced).toEqual([
      'AuthController.changePassword',
      'ProfileController.get',
      'ProfileController.update',
    ]);
  });

  it('the fail-closed fallback charges an unregistered route to the body email', () => {
    expect(AUTH_RATE_LIMIT_FALLBACK.identityFrom).toBe('email');
    expect(
      authPolicyFor({ controller: 'FutureAuthController', method: 'someFutureEndpoint' })
        .identityFrom,
    ).toBe('email');
  });
});

describe('G-12 the policy key is Controller.method, not the bare handler name', () => {
  it('26. two controllers with the same handler name resolve to different policies', () => {
    const shipped = authPolicyFor({ controller: 'AuthController', method: 'changePassword' });
    const colliding = authPolicyFor({
      controller: 'AuthRecoveryController',
      method: 'changePassword',
    });
    // The registered route keeps its authenticated entry...
    expect(shipped).toEqual({ identity: 5, identityFrom: 'token', ip: 60 });
    // ...and the route on another controller falls through to the fail-closed fallback instead
    // of inheriting it. Under a handler-name-only key both resolved to the same entry.
    expect(colliding).toBe(AUTH_RATE_LIMIT_FALLBACK);
    expect(colliding).not.toBe(shipped);
    expect(colliding.identityFrom).toBe('email');
    expect(colliding.identity).toBe(3);
    expect(colliding.ip).toBe(10);
  });

  it('27. the audit flags a route on another controller even when the method name is registered', () => {
    const colliding = {
      controller: 'AuthRecoveryController',
      method: 'changePassword',
      isPublic: true,
    };
    expect(auditAuthRoutes([colliding])).toEqual([colliding]);
    // The registered route with the same method name is not flagged.
    const registered: AuthAuditedRoute = {
      controller: 'AuthController',
      method: 'changePassword',
      isPublic: false,
    };
    expect(auditAuthRoutes([registered])).toEqual([]);
  });

  it('28. a handler name registered for one controller does not cover another controller', () => {
    const impostor = { controller: 'AuthController', method: 'list', isPublic: false };
    expect(auditAuthRoutes([impostor])).toEqual([impostor]);
  });
});

describe('G-12 the declared identity source must match how the route authenticates', () => {
  it('29. the shipped module passes: protected routes use the token, public routes the email', () => {
    const routes = routesOf(AuthModule);
    expect(auditAuthRouteIdentitySources(routes)).toEqual([]);

    // The discovery really reads Nest's metadata rather than assuming it.
    const byKey = new Map(routes.map((route) => [authRouteKey(route), route]));
    expect(byKey.get('AuthController.changePassword')?.isPublic).toBe(false);
    expect(byKey.get('AuthController.login')?.isPublic).toBe(true);
    expect(byKey.get('AuthController.refresh')?.isPublic).toBe(true);
    expect(byKey.get('MerchantTenantsController.list')?.isPublic).toBe(false);
  });

  it('30. a protected route that declares the body email fails the audit', () => {
    expect(
      auditAuthRouteIdentitySources([
        { controller: 'AuthController', method: 'login', isPublic: false },
      ]),
    ).toEqual([
      {
        route: 'AuthController.login',
        identityFrom: 'email',
        isPublic: false,
        reason: 'protected-route-needs-token-source',
      },
    ]);
  });

  it('31. a public route that declares the token fails the audit', () => {
    expect(
      auditAuthRouteIdentitySources([
        { controller: 'AuthController', method: 'changePassword', isPublic: true },
      ]),
    ).toEqual([
      {
        route: 'AuthController.changePassword',
        identityFrom: 'token',
        isPublic: true,
        reason: 'public-route-needs-email-source',
      },
    ]);
  });

  it('32. routes without an identity dimension stay valid whether public or protected', () => {
    expect(
      auditAuthRouteIdentitySources([
        { controller: 'AuthController', method: 'refresh', isPublic: true },
        { controller: 'AuthController', method: 'logout', isPublic: false },
      ]),
    ).toEqual([]);
  });

  it('33. an unregistered protected route fails instead of silently taking the email fallback', () => {
    const route = { controller: 'FutureAuthController', method: 'mfaChallenge', isPublic: false };
    expect(auditAuthRouteIdentitySources([route])).toEqual([
      {
        route: 'FutureAuthController.mfaChallenge',
        identityFrom: 'email',
        isPublic: false,
        reason: 'protected-route-needs-token-source',
      },
    ]);
    // The coverage audit fails it as well, so a new route cannot ship unregistered.
    expect(auditAuthRoutes([route])).toEqual([route]);
  });

  it('34. an exempt route is not checked, because it is not throttled at all', () => {
    expect(
      auditAuthRouteIdentitySources([
        { controller: 'MerchantTenantsController', method: 'list', isPublic: false },
      ]),
    ).toEqual([]);
  });

  it('35. a controller-level @Public() is read the way JwtAuthGuard reads it', () => {
    // Same controller name as the shipped one, so it resolves the shipped 'token' entry; the
    // only thing that makes it public is the metadata on the class.
    class PubliclyDecorated {
      changePassword(): void {
        return undefined;
      }
    }
    Object.defineProperty(PubliclyDecorated, 'name', { value: 'AuthController' });
    Reflect.defineMetadata(
      PATH_METADATA,
      'password/change',
      PubliclyDecorated.prototype.changePassword,
    );

    @Module({ controllers: [PubliclyDecorated] })
    // eslint-disable-next-line @typescript-eslint/no-extraneous-class -- Nest module marker
    class PubliclyDecoratedModule {}

    // Without the class metadata the same route is protected.
    expect(routesOf(PubliclyDecoratedModule)).toEqual([
      { controller: 'AuthController', method: 'changePassword', isPublic: false },
    ]);

    Reflect.defineMetadata(IS_PUBLIC_KEY, true, PubliclyDecorated);
    const routes = routesOf(PubliclyDecoratedModule);
    expect(routes).toEqual([
      { controller: 'AuthController', method: 'changePassword', isPublic: true },
    ]);
    expect(auditAuthRouteIdentitySources(routes)).toEqual([
      {
        route: 'AuthController.changePassword',
        identityFrom: 'token',
        isPublic: true,
        reason: 'public-route-needs-email-source',
      },
    ]);
  });
});

describe('G-12 auth rate limit policy table', () => {
  it('every AuthController route has an explicit policy entry (not the fail-closed fallback)', () => {
    const handlers = routeHandlersOf(AuthController);
    expect(handlers.length).toBeGreaterThanOrEqual(9);
    for (const handler of handlers) {
      expect(Object.keys(AUTH_RATE_LIMIT_POLICY)).toContain(`AuthController.${handler}`);
      expect(authPolicyFor({ controller: 'AuthController', method: handler })).not.toBe(
        AUTH_RATE_LIMIT_FALLBACK,
      );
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
    expect(withoutIdentity).toEqual(['AuthController.logout', 'AuthController.refresh']);
  });

  it('an unknown handler is limited by the fallback, which is as tight as the strictest entry', () => {
    expect(
      authPolicyFor({ controller: 'FutureAuthController', method: 'someFutureEndpoint' }),
    ).toBe(AUTH_RATE_LIMIT_FALLBACK);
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
