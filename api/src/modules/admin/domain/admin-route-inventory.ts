/**
 * IP-8 Phase 3: the complete admin route inventory (plan section 7.2).
 *
 * One row per registered `/admin/*` route, and nothing else may exist. The inventory is the
 * source of truth that three separate checks read:
 *
 * 1. `adminRouteProtectionOffenders` compares it with what Nest actually registered, so a route
 *    added without a row fails at boot and in the tests instead of shipping unprotected.
 * 2. The HTTP suite drives its negative coverage from it, so a new row cannot be added without
 *    the refusal tests running against the real route.
 * 3. The docs table in `docs/ip8/IP8_admin_route_protection.md` is generated from the same list.
 *
 * The plan's Phase 1 estimate was "approximately 34 admin routes". The real number after
 * implementation is eight, because Phase 1 narrowed the surface to S1-S7 and S6/S7 are single
 * routes: S7 is not implemented (an accepted deferral, user message 90687306), and S1-S5 collapse
 * into eight handlers rather than one route per verb per resource. The count is recorded here rather than repeated from the estimate.
 */

export type AdminRouteMethod = 'GET' | 'POST' | 'PATCH' | 'DELETE';

/** Every admin route requires a verified token AND the Super Admin role re-read from the database. */
export const ADMIN_AUTHORIZATION = 'jwt+super_admin' as const;

export interface AdminRouteSpec {
  readonly method: AdminRouteMethod;
  /** Path as registered, including the controller prefix. */
  readonly path: string;
  readonly controller: string;
  readonly handler: string;
  /** Operation from spec 19.3, or null for the D3 step-up endpoint itself. */
  readonly operation: 'S1' | 'S2' | 'S3' | 'S4' | 'S5' | 'S6' | 'D3' | null;
  readonly authorization: typeof ADMIN_AUTHORIZATION;
  readonly stepUp: boolean;
  /**
   * How the tenant/resource parameter is validated. `path-uuid` means the value comes from the
   * path, is checked as a UUID, and the row is then loaded and written through the admin
   * connection; a Super Admin has no per-tenant ownership, so an unknown id is a 404 and never a
   * cross-tenant leak. `none` means the route takes no tenant parameter.
   */
  readonly tenantValidation: 'none' | 'path-uuid';
  /** The audited action name, or null when the operation is not audited (spec 19.3: S6). */
  readonly auditAction: string | null;
  /** Whether a refused call to this route writes a REJECTED row. */
  readonly auditOnRefusal: boolean;
  /** The tests that cover this route. Every row names at least one. */
  readonly tests: readonly string[];
  /** Set only when a route is deliberately outside the shared boundary, with the reason. */
  readonly exemptReason?: string;
}

export const ADMIN_ROUTE_INVENTORY: readonly AdminRouteSpec[] = Object.freeze([
  {
    method: 'GET',
    path: '/admin/tenants',
    controller: 'AdminTenantController',
    handler: 'listTenants',
    operation: 'S1',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: false,
    tenantValidation: 'none',
    auditAction: 'ADMIN_TENANT_LIST',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (route inventory negative sweep)',
      'test/rls/admin-http.rls.spec.ts (S1 allowed and audited)',
    ],
  },
  {
    method: 'POST',
    path: '/admin/tenants',
    controller: 'AdminTenantController',
    handler: 'createTenant',
    operation: 'S2',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: false,
    tenantValidation: 'none',
    auditAction: 'ADMIN_TENANT_CREATE',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (route inventory negative sweep)',
      'test/rls/admin-http.rls.spec.ts (S2 allowed, duplicate 409, malformed 400, all audited)',
    ],
  },
  {
    method: 'PATCH',
    path: '/admin/tenants/:tenantId',
    controller: 'AdminTenantController',
    handler: 'setTenantStatus',
    operation: 'S3',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: true,
    tenantValidation: 'path-uuid',
    auditAction: 'ADMIN_TENANT_STATUS',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (missing and expired step-up, unknown tenant)',
      'test/rls/admin-http.rls.spec.ts (S3 step-up refusal then success)',
    ],
  },
  {
    method: 'POST',
    path: '/admin/tenants/:tenantId/memberships',
    controller: 'AdminMembershipController',
    handler: 'grantMembership',
    operation: 'S4',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: true,
    tenantValidation: 'path-uuid',
    auditAction: 'ADMIN_MEMBERSHIP_GRANT',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (step-up and unknown tenant)',
      'test/rls/admin-http.rls.spec.ts (S4 grant, smuggled tenantId rejected)',
    ],
  },
  {
    method: 'DELETE',
    path: '/admin/tenants/:tenantId/memberships/:userId',
    controller: 'AdminMembershipController',
    handler: 'revokeMembership',
    operation: 'S4',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: true,
    tenantValidation: 'path-uuid',
    auditAction: 'ADMIN_MEMBERSHIP_REVOKE',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (step-up and unknown membership)',
      'test/rls/admin-http.rls.spec.ts (S4 revoke)',
    ],
  },
  {
    method: 'GET',
    path: '/admin/audit-log',
    controller: 'AdminAuditController',
    handler: 'listAuditLog',
    operation: 'S5',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: false,
    tenantValidation: 'none',
    auditAction: 'ADMIN_AUDIT_READ',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (route inventory negative sweep)',
      'test/rls/admin-http.rls.spec.ts (S5 filters, no detail column)',
    ],
  },
  {
    method: 'GET',
    path: '/admin/status',
    controller: 'AdminStatusController',
    handler: 'status',
    operation: 'S6',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: false,
    tenantValidation: 'none',
    // Spec 19.3 marks system status as not audited on success: a successful read writes nothing.
    // A refused call is recorded under ADMIN_STATUS_READ, because 19.4 rule 9 covers rejected
    // calls and the refusal is a security event ADM-03 wants on the record.
    auditAction: 'ADMIN_STATUS_READ',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (route inventory negative sweep)',
      'test/rls/admin-http.rls.spec.ts (S6 without a Gmail call, not audited)',
    ],
  },
  {
    method: 'POST',
    path: '/admin/step-up',
    controller: 'AdminStepUpController',
    handler: 'verify',
    operation: 'D3',
    authorization: ADMIN_AUTHORIZATION,
    stepUp: false,
    tenantValidation: 'none',
    auditAction: 'ADMIN_STEP_UP',
    auditOnRefusal: true,
    tests: [
      'test/rls/admin-route-protection.rls.spec.ts (route inventory negative sweep)',
      'test/rls/admin-http.rls.spec.ts (wrong password 403, correct password 200)',
    ],
  },
]);

/** `GET /admin/tenants`, the key both the inventory and the runtime check compare on. */
export function adminRouteKey(route: { readonly method: string; readonly path: string }): string {
  return `${route.method.toUpperCase()} ${route.path}`;
}

/**
 * Paths under `/admin` that are deliberately not part of the admin surface. Empty, and it stays
 * empty unless a route is justified by the specification: plan section 7.3 requires every
 * exemption to be justified and documented, so there is nowhere to hide one.
 */
export const ADMIN_ROUTE_EXEMPTIONS: readonly string[] = Object.freeze([]);

/** Is this registered path inside the protected admin surface? */
export function isAdminPath(path: string): boolean {
  const normalized = path.startsWith('/') ? path : `/${path}`;
  return normalized === '/admin' || normalized.startsWith('/admin/');
}
