/**
 * IP-8 admin domain rules (spec 19.1-19.5, ADM-01 to ADM-06). Pure functions and constants:
 * no framework, no database, so the service, the guards and the tests share one source of
 * truth for what a valid admin request is and what the audit vocabulary means.
 *
 * Two decisions live here and are worth stating:
 *
 * 1. Input is parsed here, not only in a DTO. The admin operations must audit EVERY call,
 *    including rejected ones (ADM-03), and the global ValidationPipe rejects a bad body before
 *    the handler runs - a request that never reaches the service cannot be audited by it. The
 *    controllers therefore take the raw body and query and the service validates them here,
 *    so a malformed admin call is still one audited REJECTED row.
 *
 * 2. Unknown fields are rejected explicitly. The global whitelist pipe only strips unknown
 *    fields on a DTO class; parsing an object against an exact key list keeps the same
 *    guarantee (spec 5.4) and is what stops a caller from smuggling a tenant_id, a role or an
 *    actor into an admin body.
 */

export type AdminErrorCode =
  | 'UNAUTHENTICATED'
  | 'FORBIDDEN'
  | 'STEP_UP_REQUIRED'
  | 'NOT_FOUND'
  | 'VALIDATION'
  | 'CONFLICT'
  | 'INVALID_STATE'
  | 'UNAVAILABLE';

/**
 * An admin operation error. `reason` is a short machine-readable tag that is safe to store in
 * the audit row and safe to log; it never carries a request value, a payload or a secret.
 */
export class AdminError extends Error {
  constructor(
    readonly code: AdminErrorCode,
    readonly reason: string,
    /** Correlates the response body with the audit row written for the same call. */
    readonly requestId?: string,
  ) {
    super(`${code}: ${reason}`);
    this.name = 'AdminError';
  }
}

/** Audit outcome vocabulary (spec 19.4 rule 9, plan batch 2). Mirrors the audit_log CHECK. */
export const AUDIT_OUTCOMES = ['ALLOWED', 'REJECTED', 'FAILED'] as const;
export type AuditOutcome = (typeof AUDIT_OUTCOMES)[number];

/**
 * The audited action names. One name per admin operation, stable, so the audit log can be
 * filtered and read without guessing. S6 appears here for its refusals only: spec 19.3 marks
 * system status as not audited on success.
 */
export const ADMIN_ACTIONS = {
  tenantList: 'ADMIN_TENANT_LIST',
  tenantCreate: 'ADMIN_TENANT_CREATE',
  tenantStatus: 'ADMIN_TENANT_STATUS',
  membershipGrant: 'ADMIN_MEMBERSHIP_GRANT',
  membershipRevoke: 'ADMIN_MEMBERSHIP_REVOKE',
  auditRead: 'ADMIN_AUDIT_READ',
  stepUp: 'ADMIN_STEP_UP',
  // S6 is not audited on success (spec 19.3). A refused S6 call is recorded under its own name
  // rather than a generic marker, so the S5 filter can select it (19.4 rule 9).
  statusRead: 'ADMIN_STATUS_READ',
} as const;
export type AdminAction = (typeof ADMIN_ACTIONS)[keyof typeof ADMIN_ACTIONS];

/** Every audit action name, for validation of the S5 `action` filter. */
export const ADMIN_ACTION_NAMES: readonly string[] = Object.freeze(Object.values(ADMIN_ACTIONS));

/** D3: password re-entry is valid for five minutes. Enforced again by the table CHECK. */
export const STEP_UP_WINDOW_MS = 5 * 60_000;

/** Pagination: never unbounded, and one page is at most 100 rows (S1, S5). */
export const DEFAULT_PAGE_SIZE = 50;
export const MAX_PAGE_SIZE = 100;

/** Tenant codes follow the same shape the public URL path and the table CHECK enforce. */
const TENANT_CODE = /^[a-z0-9-]{3,40}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_MS = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;
const MAX_NAME_LENGTH = 120;
const MAX_CURSOR_LENGTH = 120;

/** Tenant states a Super Admin may set. DELETED is terminal and is never a request value. */
export const SETTABLE_TENANT_STATUSES = ['ACTIVE', 'SUSPENDED'] as const;
export type SettableTenantStatus = (typeof SETTABLE_TENANT_STATUSES)[number];

/** Phase 1 has one membership role; the table CHECK allows only this value. */
export const MEMBERSHIP_ROLES = ['MERCHANT'] as const;
export type MembershipRole = (typeof MEMBERSHIP_ROLES)[number];

export const isUuid = (value: unknown): value is string =>
  typeof value === 'string' && UUID.test(value);

export function requireUuid(value: unknown, field: string): string {
  if (!isUuid(value)) throw new AdminError('VALIDATION', `${field}_not_uuid`);
  return value;
}

/** An exact-key object: unknown fields are a rejection, not something to ignore (5.4). */
function exactObject(
  value: unknown,
  allowed: readonly string[],
  what: string,
): Record<string, unknown> {
  if (value === undefined || value === null) return {};
  if (typeof value !== 'object' || Array.isArray(value)) {
    throw new AdminError('VALIDATION', `${what}_not_object`);
  }
  const keys = Object.keys(value as Record<string, unknown>);
  const unknown = keys.filter((k) => !allowed.includes(k));
  if (unknown.length > 0) throw new AdminError('VALIDATION', `${what}_unknown_field`);
  return value as Record<string, unknown>;
}

function optionalString(value: unknown, field: string, maxLength: number): string | undefined {
  if (value === undefined || value === null) return undefined;
  if (typeof value !== 'string') throw new AdminError('VALIDATION', `${field}_not_string`);
  const trimmed = value.trim();
  if (trimmed === '') throw new AdminError('VALIDATION', `${field}_empty`);
  if (trimmed.length > maxLength) throw new AdminError('VALIDATION', `${field}_too_long`);
  return trimmed;
}

export interface TenantCreateInput {
  readonly code: string;
  readonly name: string;
}

/** S2: create a tenant. The code is the public store code, so it uses the same shape. */
export function parseTenantCreate(body: unknown): TenantCreateInput {
  const o = exactObject(body, ['code', 'name'], 'body');
  const code = optionalString(o['code'], 'code', 40);
  if (code === undefined || !TENANT_CODE.test(code)) {
    throw new AdminError('VALIDATION', 'code_shape');
  }
  const name = optionalString(o['name'], 'name', MAX_NAME_LENGTH);
  if (name === undefined) throw new AdminError('VALIDATION', 'name_required');
  return { code, name };
}

/** S3: suspend or reactivate. */
export function parseTenantStatus(body: unknown): { status: SettableTenantStatus } {
  const o = exactObject(body, ['status'], 'body');
  const status = o['status'];
  if (typeof status !== 'string' || !SETTABLE_TENANT_STATUSES.includes(status as never)) {
    throw new AdminError('VALIDATION', 'status_value');
  }
  return { status: status as SettableTenantStatus };
}

/** S4 grant: an explicit tenant comes from the path, never from the body. */
export function parseMembershipGrant(body: unknown): { userId: string; role: MembershipRole } {
  const o = exactObject(body, ['userId', 'role'], 'body');
  const userId = requireUuid(o['userId'], 'userId');
  const role = o['role'] ?? 'MERCHANT';
  if (typeof role !== 'string' || !MEMBERSHIP_ROLES.includes(role as never)) {
    throw new AdminError('VALIDATION', 'role_value');
  }
  return { userId, role: role as MembershipRole };
}

/** A single password field for D3. Nothing else is accepted; the value is never stored. */
export function parseStepUp(body: unknown): { password: string } {
  const o = exactObject(body, ['password'], 'body');
  const password = o['password'];
  if (typeof password !== 'string' || password.length === 0 || password.length > 512) {
    throw new AdminError('VALIDATION', 'password_shape');
  }
  return { password };
}

export interface PageQuery {
  readonly limit: number;
  /** Keyset cursor from the previous page; opaque to the client. */
  readonly cursor?: { readonly at: string; readonly id: string };
}

function parseLimit(value: unknown): number {
  if (value === undefined || value === null || value === '') return DEFAULT_PAGE_SIZE;
  const raw = typeof value === 'string' ? Number(value) : NaN;
  if (!Number.isInteger(raw) || raw < 1 || raw > MAX_PAGE_SIZE) {
    throw new AdminError('VALIDATION', 'limit_range');
  }
  return raw;
}

function parseCursor(value: unknown): { at: string; id: string } | undefined {
  if (value === undefined || value === null || value === '') return undefined;
  if (typeof value !== 'string' || value.length > MAX_CURSOR_LENGTH) {
    throw new AdminError('VALIDATION', 'cursor_shape');
  }
  const separator = value.lastIndexOf('|');
  if (separator <= 0) throw new AdminError('VALIDATION', 'cursor_shape');
  const at = value.slice(0, separator);
  const id = value.slice(separator + 1);
  if (!ISO_MS.test(at) || !isUuid(id)) throw new AdminError('VALIDATION', 'cursor_shape');
  return { at, id };
}

/** The cursor a client sends back: the ordering key of the last row it received. */
export function cursorOf(row: { at: string; id: string }): string {
  return `${row.at}|${row.id}`;
}

/** S1: list tenants. */
export function parseListQuery(query: unknown): PageQuery {
  const o = exactObject(query, ['limit', 'cursor'], 'query');
  const cursor = parseCursor(o['cursor']);
  const limit = parseLimit(o['limit']);
  return cursor === undefined ? { limit } : { limit, cursor };
}

export interface AuditQuery extends PageQuery {
  readonly actorUserId?: string;
  readonly tenantId?: string;
  readonly action?: string;
  readonly outcome?: AuditOutcome;
  readonly from?: string;
  readonly to?: string;
}

/** S5: read the audit log with validated filters and bounded pagination. */
export function parseAuditQuery(query: unknown): AuditQuery {
  const o = exactObject(
    query,
    ['limit', 'cursor', 'actorUserId', 'tenantId', 'action', 'outcome', 'from', 'to'],
    'query',
  );
  const base = parseListQuery({ limit: o['limit'], cursor: o['cursor'] });
  const actorUserId =
    o['actorUserId'] === undefined ? undefined : requireUuid(o['actorUserId'], 'actorUserId');
  const tenantId = o['tenantId'] === undefined ? undefined : requireUuid(o['tenantId'], 'tenantId');
  const action = optionalString(o['action'], 'action', 60);
  if (action !== undefined && !ADMIN_ACTION_NAMES.includes(action)) {
    // Only the known admin actions are filterable: an arbitrary string would be a free-text
    // probe against the table.
    throw new AdminError('VALIDATION', 'action_unknown');
  }
  const outcome = o['outcome'];
  if (
    outcome !== undefined &&
    (typeof outcome !== 'string' || !AUDIT_OUTCOMES.includes(outcome as never))
  ) {
    throw new AdminError('VALIDATION', 'outcome_value');
  }
  const from = parseInstant(o['from'], 'from');
  const to = parseInstant(o['to'], 'to');
  if (from !== undefined && to !== undefined && from > to) {
    throw new AdminError('VALIDATION', 'range_inverted');
  }
  return {
    ...base,
    ...(actorUserId === undefined ? {} : { actorUserId }),
    ...(tenantId === undefined ? {} : { tenantId }),
    ...(action === undefined ? {} : { action }),
    ...(outcome === undefined ? {} : { outcome: outcome as AuditOutcome }),
    ...(from === undefined ? {} : { from }),
    ...(to === undefined ? {} : { to }),
  };
}

/** An ISO-8601 instant from a query string, compared as text (UTC, millisecond form). */
function parseInstant(value: unknown, field: string): string | undefined {
  if (value === undefined || value === null || value === '') return undefined;
  if (typeof value !== 'string' || !ISO_MS.test(value)) {
    throw new AdminError('VALIDATION', `${field}_shape`);
  }
  if (Number.isNaN(Date.parse(value))) throw new AdminError('VALIDATION', `${field}_shape`);
  return value;
}

/**
 * The detail keys an audit row may carry. Anything else is dropped, so a payload cannot be
 * smuggled into the audit trail: no passwords, tokens, headers or request bodies (6.8, ADM-03).
 */
export const AUDIT_DETAIL_KEYS: readonly string[] = Object.freeze([
  'operation',
  'reason',
  'tenantStatus',
  'membershipRole',
  'membershipStatus',
  'previousStatus',
  'stepUpExpiresAt',
  'pageSize',
]);

const AUDIT_DETAIL_MAX_LENGTH = 120;

/** Keep only allowlisted detail keys with primitive, bounded values. */
export function sanitizeAuditDetail(
  detail: Record<string, unknown> | undefined,
): Record<string, string | number | boolean> | null {
  if (!detail) return null;
  const out: Record<string, string | number | boolean> = {};
  for (const [key, value] of Object.entries(detail)) {
    if (!AUDIT_DETAIL_KEYS.includes(key)) continue;
    if (typeof value === 'string') {
      out[key] = value.slice(0, AUDIT_DETAIL_MAX_LENGTH);
    } else if (typeof value === 'number' && Number.isFinite(value)) {
      out[key] = value;
    } else if (typeof value === 'boolean') {
      out[key] = value;
    }
  }
  return Object.keys(out).length > 0 ? out : null;
}
