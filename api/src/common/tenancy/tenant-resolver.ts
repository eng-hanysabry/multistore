/**
 * Server-side tenant resolution (spec 6.3, 6.7): the tenant code from the URL path is
 * resolved against the tenants table by the server. Unknown, malformed or suspended codes
 * all resolve to null — the caller answers 404 with no detail.
 */
export interface ResolvedTenant {
  readonly tenantId: string;
  readonly tenantCode: string;
}

export interface TenantResolver {
  resolve(tenantCode: string): Promise<ResolvedTenant | null>;
}

/**
 * Drops any cached resolution for a tenant code. Used after a committed tenant-status change so
 * the instance that served the change stops serving the previous state immediately; the cache TTL
 * remains the bound for every other instance (ADM-06).
 */
export interface TenantCacheInvalidator {
  invalidate(tenantCode: string): void;
}

export const TENANT_RESOLVER = Symbol('TENANT_RESOLVER');
export const TENANT_CACHE = Symbol('TENANT_CACHE');
