import {
  ADMIN_ROUTE_EXEMPTIONS,
  ADMIN_ROUTE_INVENTORY,
  adminRouteKey,
  isAdminPath,
} from '../../src/modules/admin/domain/admin-route-inventory';
import {
  RegisteredRoute,
  auditAdminRouteProtection,
  effectiveGuards,
} from '../../src/modules/admin/domain/admin-route-protection-rules';

/**
 * The guard tokens are sentinels here on purpose: the rules only compare identities, so the unit
 * test stays free of framework imports and can assert on guard lists a running app would never
 * produce. The real classes are supplied by the boot check and proven by the HTTP suite.
 */
const THROTTLE = 'guard:admin-throttle';
const SUPER_ADMIN = 'guard:super-admin';
const STEP_UP = 'guard:step-up';
const GUARDS = { throttle: THROTTLE, superAdmin: SUPER_ADMIN, stepUp: STEP_UP };

/**
 * IP-8 Phase 3 (plan section 7.2, 7.3, 7.6): the admin route inventory and the boot check that
 * compares it with what Nest registered. The boot check is the part that has to be right, so it
 * is driven here with the exact mistakes it exists to catch, not only with a happy path.
 */

const guarded = (path: string, method = 'GET', withStepUp = false): RegisteredRoute => ({
  method,
  path,
  controller: 'FakeController',
  handler: 'handler',
  guards: withStepUp ? [THROTTLE, SUPER_ADMIN, STEP_UP] : [THROTTLE, SUPER_ADMIN],
});

/** The full, correctly guarded inventory, with one route's guard list replaced. */
const withOverride = (key: string, guards: readonly unknown[]): RegisteredRoute[] =>
  ADMIN_ROUTE_INVENTORY.map((r) =>
    adminRouteKey(r) === key
      ? { ...guarded(r.path, r.method, r.stepUp), guards }
      : guarded(r.path, r.method, r.stepUp),
  );

const problems = (routes: RegisteredRoute[]): string[] =>
  auditAdminRouteProtection(routes, { guards: GUARDS }).map((o) => `${o.route}:${o.problem}`);

describe('IP-8 admin route inventory', () => {
  it('has one row per route, unique, with the fields section 7.2 requires documented', () => {
    const keys = ADMIN_ROUTE_INVENTORY.map((r) => adminRouteKey(r));
    expect(new Set(keys).size).toBe(keys.length);
    expect(ADMIN_ROUTE_INVENTORY).toHaveLength(8);
    for (const route of ADMIN_ROUTE_INVENTORY) {
      expect(route.authorization).toBe('jwt+super_admin');
      expect(route.tests.length).toBeGreaterThan(0);
      expect(route.controller).toBeTruthy();
      expect(route.handler).toBeTruthy();
      // Every route names the action its refusals are recorded under; S6 is the one route whose
      // success is not audited, and its refusals use ADMIN_STATUS_READ rather than a generic
      // marker, so the S5 filter can select them.
      expect(route.auditAction).toBeTruthy();
      if (route.operation === 'S6') expect(route.auditAction).toBe('ADMIN_STATUS_READ');
      expect(route.auditOnRefusal).toBe(true);
    }
  });

  it('puts step-up on exactly S3 and S4, which is what D3 approved', () => {
    const withStepUp = ADMIN_ROUTE_INVENTORY.filter((r) => r.stepUp).map((r) => adminRouteKey(r));
    expect(withStepUp).toEqual([
      'PATCH /admin/tenants/:tenantId',
      'POST /admin/tenants/:tenantId/memberships',
      'DELETE /admin/tenants/:tenantId/memberships/:userId',
    ]);
  });

  it('has no exemptions, because the specification justifies none', () => {
    expect(ADMIN_ROUTE_EXEMPTIONS).toEqual([]);
  });

  it('treats only /admin and /admin/* as the protected surface', () => {
    expect(isAdminPath('/admin/tenants')).toBe(true);
    expect(isAdminPath('admin/status')).toBe(true);
    expect(isAdminPath('/admin')).toBe(true);
    expect(isAdminPath('/adminish')).toBe(false);
    expect(isAdminPath('/auth/login')).toBe(false);
  });
});

describe('IP-8 admin route protection check', () => {
  it('passes a fully guarded set that matches the inventory', () => {
    const routes = ADMIN_ROUTE_INVENTORY.map((r) => guarded(r.path, r.method, r.stepUp));
    expect(auditAdminRouteProtection(routes, { guards: GUARDS })).toEqual([]);
  });

  it('catches a route registered under /admin with no inventory row', () => {
    const routes = [
      ...ADMIN_ROUTE_INVENTORY.map((r) => guarded(r.path, r.method, r.stepUp)),
      guarded('/admin/tenants/:tenantId/hard-delete', 'DELETE'),
    ];
    expect(problems(routes)).toEqual([
      'DELETE /admin/tenants/:tenantId/hard-delete:not_in_inventory',
    ]);
  });

  it('catches an inventory row that no longer exists in the app', () => {
    const routes = ADMIN_ROUTE_INVENTORY.filter((r) => r.handler !== 'status').map((r) =>
      guarded(r.path, r.method, r.stepUp),
    );
    expect(problems(routes)).toEqual(['GET /admin/status:inventory_entry_not_registered']);
  });

  it('catches a missing throttle guard, a missing super admin guard and the wrong order', () => {
    expect(problems(withOverride('GET /admin/status', [SUPER_ADMIN]))).toEqual([
      'GET /admin/status:missing_throttle_guard',
    ]);
    expect(problems(withOverride('GET /admin/status', [THROTTLE]))).toEqual([
      'GET /admin/status:missing_super_admin_guard',
    ]);
    expect(problems(withOverride('GET /admin/status', [SUPER_ADMIN, THROTTLE]))).toEqual([
      'GET /admin/status:guard_order_wrong',
    ]);
  });

  it('catches a missing step-up guard and a step-up guard on a route that must not have one', () => {
    expect(
      problems(withOverride('PATCH /admin/tenants/:tenantId', [THROTTLE, SUPER_ADMIN])),
    ).toEqual(['PATCH /admin/tenants/:tenantId:missing_step_up_guard']);
    expect(problems(withOverride('GET /admin/status', [THROTTLE, SUPER_ADMIN, STEP_UP]))).toEqual([
      'GET /admin/status:unexpected_step_up_guard',
    ]);
  });

  it('ignores routes outside /admin, so existing endpoints are not affected', () => {
    const onlyNonAdmin = [guarded('/auth/login', 'POST'), guarded('/health/live')];
    expect(auditAdminRouteProtection(onlyNonAdmin, { guards: GUARDS, inventory: [] })).toEqual([]);
  });

  it('combines controller and handler guards in Nest order', () => {
    expect(effectiveGuards([THROTTLE], [STEP_UP])).toEqual([THROTTLE, STEP_UP]);
  });
});
