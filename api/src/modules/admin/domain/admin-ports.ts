import { AuditOutcome } from './admin-rules';

/**
 * Ports for the admin module (IP-8). Two data sources, deliberately separate:
 *
 * - ADMIN_DATABASE: the privileged connection (`ADMIN_DATABASE_URL` as multistore_admin, spec
 *   6.6). Only AdminModule holds it, and only admin operations and the admin audit trail run on
 *   it.
 * - ADMIN_IDENTITY: the ordinary runtime connection, used for the caller's own row (the Super
 *   Admin re-check and the D3 password verification). It is a separate port so no admin code
 *   path can borrow the privileged connection for an authorization check, and so the admin role
 *   never needs a grant on password hashes (ADM-05).
 */

/** Opaque transaction handle; only the infrastructure implementation knows it is Prisma. */
export type AdminTx = unknown;

/** The privileged database, exposed only as transactions (one operation, one transaction). */
export interface AdminDatabase {
  transaction<T>(work: (tx: AdminTx) => Promise<T>): Promise<T>;
}
export const ADMIN_DATABASE = Symbol('ADMIN_DATABASE');

export interface AdminTenantRow {
  readonly id: string;
  readonly code: string;
  readonly name: string;
  readonly status: string;
  readonly createdAt: Date;
  readonly updatedAt: Date;
}

export interface AdminUserRow {
  readonly id: string;
  readonly email: string;
  readonly status: string;
}

export interface AdminMembershipRow {
  readonly id: string;
  readonly tenantId: string;
  readonly userId: string;
  readonly role: string;
  readonly status: string;
  readonly createdAt: Date;
}

/** An audit row as S5 returns it. `detail` is never selected: no payload leaves the table. */
export interface AdminAuditRow {
  readonly id: string;
  readonly occurredAt: Date;
  readonly actorUserId: string | null;
  readonly actorRole: string | null;
  readonly action: string;
  readonly tenantId: string | null;
  readonly targetType: string | null;
  readonly targetId: string | null;
  readonly outcome: string;
  readonly requestId: string | null;
}

export interface AdminStepUpRow {
  readonly userId: string;
  readonly sessionId: string;
  readonly verifiedAt: Date;
  readonly expiresAt: Date;
}

/** One audit row to write. Built only from allowlisted fields (see admin-rules). */
export interface AuditEntry {
  readonly actorUserId: string | null;
  readonly actorRole: string | null;
  readonly action: string;
  readonly tenantId: string | null;
  readonly targetType: string | null;
  readonly targetId: string | null;
  readonly outcome: AuditOutcome;
  readonly requestId: string | null;
  readonly detail: Record<string, string | number | boolean> | null;
}

export interface AuditFilter {
  readonly limit: number;
  readonly cursor?: { readonly at: string; readonly id: string };
  readonly actorUserId?: string;
  readonly tenantId?: string;
  readonly action?: string;
  readonly outcome?: AuditOutcome;
  readonly from?: string;
  readonly to?: string;
}

export interface TenantPageQuery {
  readonly limit: number;
  readonly cursor?: { readonly at: string; readonly id: string };
}

/**
 * Persistence for the admin operations. Every method runs inside the caller's transaction, so
 * an operation and its audit row commit or roll back together (the audit cannot be skipped by
 * an operation that succeeded, and cannot exist for one that failed).
 */
export interface AdminRepository {
  listTenants(tx: AdminTx, query: TenantPageQuery): Promise<AdminTenantRow[]>;
  findTenant(tx: AdminTx, id: string): Promise<AdminTenantRow | null>;
  findTenantByCode(tx: AdminTx, code: string): Promise<AdminTenantRow | null>;
  createTenant(
    tx: AdminTx,
    row: { id: string; code: string; name: string; status: string },
  ): Promise<AdminTenantRow>;
  updateTenantStatus(tx: AdminTx, id: string, status: string): Promise<AdminTenantRow | null>;
  findUser(tx: AdminTx, id: string): Promise<AdminUserRow | null>;
  findMembership(tx: AdminTx, tenantId: string, userId: string): Promise<AdminMembershipRow | null>;
  upsertMembership(
    tx: AdminTx,
    row: { id: string; tenantId: string; userId: string; role: string; status: string },
  ): Promise<AdminMembershipRow>;
  setMembershipStatus(
    tx: AdminTx,
    tenantId: string,
    userId: string,
    status: string,
  ): Promise<AdminMembershipRow | null>;
  listAudit(tx: AdminTx, filter: AuditFilter): Promise<AdminAuditRow[]>;
  insertAudit(tx: AdminTx, entry: AuditEntry): Promise<void>;
  insertStepUp(
    tx: AdminTx,
    row: { id: string; userId: string; sessionId: string; verifiedAt: Date; expiresAt: Date },
  ): Promise<void>;
  findValidStepUp(
    tx: AdminTx,
    userId: string,
    sessionId: string,
    at: Date,
  ): Promise<AdminStepUpRow | null>;
}
export const ADMIN_REPOSITORY = Symbol('ADMIN_REPOSITORY');

/**
 * The caller's own identity state, read from the ordinary runtime connection.
 * `loadSuperAdmin` is the per-request re-check the guard performs (spec 6.6 point 2): the
 * token claim alone never authorizes an admin request.
 */
export interface SuperAdminIdentity {
  readonly userId: string;
  readonly email: string;
  readonly active: boolean;
  readonly isSuperAdmin: boolean;
  readonly sessionActive: boolean;
}

/**
 * Readiness of the ordinary runtime connection plus the RLS canary. Structurally the port the
 * health module already implements, declared here so S6 reuses the existing probe through the
 * wiring instead of importing another module's internals.
 */
export interface DatabaseReadinessProbe {
  readiness(): Promise<{ readonly databaseOk: boolean; readonly rlsCanaryOk: boolean }>;
}

/**
 * Password verification for D3. Structurally the same port the auth module uses (spec 9:
 * one hashing mechanism); declared here so the admin module depends on the capability, not on
 * another module's internals, and the wiring passes the existing argon2id implementation in.
 */
export interface PasswordVerifier {
  verify(hash: string, plain: string): Promise<boolean>;
}
export const PASSWORD_VERIFIER = Symbol('PASSWORD_VERIFIER');

export interface AdminIdentityReader {
  loadSuperAdmin(userId: string, sessionId: string): Promise<SuperAdminIdentity | null>;
  /** The password hash for D3 verification; never logged, never returned to a client. */
  readPasswordHash(userId: string): Promise<string | null>;
}
export const ADMIN_IDENTITY = Symbol('ADMIN_IDENTITY');
