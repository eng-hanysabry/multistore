/**
 * IP-8: rate limiting for the admin surface. Pure policy (no framework import) so the guard and
 * the tests share one table, in the same shape as the auth module's G-12 table.
 *
 * Why the admin surface is throttled at all:
 *
 * - Every admin call that reaches the guard writes an audit row, including a refused one
 *   (ADM-03). Without a per-origin ceiling the audit table would be an unbounded write target
 *   for any caller holding a token. The ip bucket is that ceiling for attributable traffic: a
 *   request the limiter refuses never reaches the guard, so it never writes.
 *
 *   It is NOT a ceiling on anonymous traffic. The global JwtAuthGuard runs as an APP_GUARD
 *   before this controller-level throttler, so a request with no token is answered 401 and
 *   never reaches either the limiter or the audit writer. That is deliberate (auditing
 *   anonymous 401s would make audit_log an unauthenticated write target), and it means
 *   anonymous probing of /admin/* is bounded only by whatever the deployment puts in front of
 *   the API. Recorded as an open limitation, not as covered by this table.
 * - The step-up endpoint verifies a password, so it is the one route with an identity bucket
 *   (charged to the verified token's user id, hashed, never to a body field). 5 per minute per
 *   account makes online guessing pointless; 20 per minute per origin bounds a script.
 *
 * The limits are per application instance, exactly like the auth and public-catalog limiters
 * (in-memory storage). That limitation is documented, not hidden: it is not a distributed
 * limit, and it is not a security boundary - authorization never depends on it.
 */
export interface AdminEndpointPolicy {
  /** Requests per window for one authenticated user; only routes that verify a credential set it. */
  readonly identity?: number;
  /** Requests per window for one client IP, across every caller behind it. */
  readonly ip: number;
}

/** Window for every admin bucket: one minute, matching the auth and catalog limiters. */
export const ADMIN_RATE_LIMIT_WINDOW_MS = 60_000;
/** Block after the ip bucket is exceeded. Short: one origin is usually a shared network. */
export const ADMIN_RATE_LIMIT_IP_BLOCK_MS = 60_000;
/** Block after the step-up identity bucket is exceeded. */
export const ADMIN_RATE_LIMIT_IDENTITY_BLOCK_MS = 60_000;

export const ADMIN_RATE_LIMIT_POLICY: Readonly<Record<string, AdminEndpointPolicy>> = Object.freeze(
  {
    // Reads: a page of tenants or audit rows, cheap and idempotent.
    'AdminTenantController.listTenants': { ip: 60 },
    'AdminAuditController.listAuditLog': { ip: 60 },
    'AdminStatusController.status': { ip: 60 },
    // Writes: fewer per origin, because each one is an audited privileged change.
    'AdminTenantController.createTenant': { ip: 30 },
    'AdminTenantController.setTenantStatus': { ip: 30 },
    'AdminMembershipController.grantMembership': { ip: 30 },
    'AdminMembershipController.revokeMembership': { ip: 30 },
    // D3: password verification, so it also has an identity bucket (see the header).
    'AdminStepUpController.verify': { identity: 5, ip: 20 },
  },
);

/**
 * A route with no entry is limited by this instead of being left unlimited, and the coverage
 * audit fails until its real policy is added (the same fail-closed shape the auth table uses).
 */
export const ADMIN_RATE_LIMIT_FALLBACK: AdminEndpointPolicy = Object.freeze({ ip: 10 });

export interface AdminRouteRef {
  readonly controller: string;
  readonly method: string;
}

/** `Controller.method`, so a handler name on another controller can never inherit an entry. */
export function adminRouteKey(route: AdminRouteRef): string {
  return `${route.controller}.${route.method}`;
}

export function adminPolicyFor(route: AdminRouteRef): AdminEndpointPolicy {
  return ADMIN_RATE_LIMIT_POLICY[adminRouteKey(route)] ?? ADMIN_RATE_LIMIT_FALLBACK;
}

/** Routes with neither an entry nor an exemption: empty means the table covers every route. */
export function auditAdminRoutes(routes: readonly AdminRouteRef[]): AdminRouteRef[] {
  return routes.filter((route) => ADMIN_RATE_LIMIT_POLICY[adminRouteKey(route)] === undefined);
}
