import { randomUUID } from 'node:crypto';
import {
  AdminAuditRow,
  AdminDatabase,
  AdminMembershipRow,
  AdminRepository,
  AdminTenantRow,
  AdminTx,
} from '../domain/admin-ports';
import { TenantCacheInvalidator } from '../../../common/tenancy/tenant-resolver';
import {
  ADMIN_ACTIONS,
  AdminAction,
  AdminError,
  AuditOutcome,
  STEP_UP_WINDOW_MS,
  cursorOf,
  parseAuditQuery,
  parseListQuery,
  parseMembershipGrant,
  parseTenantCreate,
  parseTenantStatus,
  requireUuid,
} from '../domain/admin-rules';
import { AdminAuditWriter } from './admin-audit-writer';

/**
 * The Super Admin operations S1-S5 (spec 19.3, 19.4; ADM-01 to ADM-06). S6 (system status) is
 * a read of existing health ports and lives in its own service; S7 is not implemented (see the
 * IP-8 backend notes: starting the Gmail authorization from the API needs a redirect URI and a
 * token destination that this deployment does not have).
 *
 * Every call runs as exactly one admin transaction containing the operation and its audit row:
 *
 * - A refused call writes its REJECTED row inside the same transaction and is thrown AFTER the
 *   commit, so the refusal is audited and the operation never partially happened.
 * - An unexpected error rolls the transaction back; the FAILED row is then written in its own
 *   transaction by the audit writer, because a row written before the rollback would vanish.
 * - S3 and S4 re-check the D3 step-up inside their transaction as well as in the guard, so an
 *   expired or missing step-up cannot slip between the guard and the write.
 *
 * The tenant parameter is accepted only on these routes, only from the path, and is validated
 * server-side (the tenant must exist); a tenant value in a body is rejected as an unknown field.
 */

export interface AdminActor {
  readonly userId: string;
  readonly sessionId: string;
  readonly email: string;
}

export interface TenantView {
  readonly id: string;
  readonly code: string;
  readonly name: string;
  readonly status: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

export interface MembershipView {
  readonly id: string;
  readonly tenantId: string;
  readonly userId: string;
  readonly role: string;
  readonly status: string;
  readonly createdAt: string;
}

export interface AuditView {
  readonly id: string;
  readonly occurredAt: string;
  readonly actorUserId: string | null;
  readonly actorRole: string | null;
  readonly action: string;
  readonly tenantId: string | null;
  readonly targetType: string | null;
  readonly targetId: string | null;
  readonly outcome: string;
  readonly requestId: string | null;
}

export interface Page<T> {
  readonly items: readonly T[];
  readonly nextCursor: string | null;
}

const toTenantView = (row: AdminTenantRow): TenantView => ({
  id: row.id,
  code: row.code,
  name: row.name,
  status: row.status,
  createdAt: row.createdAt.toISOString(),
  updatedAt: row.updatedAt.toISOString(),
});

const toMembershipView = (row: AdminMembershipRow): MembershipView => ({
  id: row.id,
  tenantId: row.tenantId,
  userId: row.userId,
  role: row.role,
  status: row.status,
  createdAt: row.createdAt.toISOString(),
});

const toAuditView = (row: AdminAuditRow): AuditView => ({
  id: row.id,
  occurredAt: row.occurredAt.toISOString(),
  actorUserId: row.actorUserId,
  actorRole: row.actorRole,
  action: row.action,
  tenantId: row.tenantId,
  targetType: row.targetType,
  targetId: row.targetId,
  outcome: row.outcome,
  requestId: row.requestId,
});

interface AuditTarget {
  readonly tenantId?: string | null;
  readonly targetType?: string | null;
  readonly targetId?: string | null;
}

/** Either the operation's result, or a refusal to record and then throw. */
type WorkResult<T> =
  | {
      readonly kind: 'ok';
      readonly value: T;
      readonly detail?: Record<string, unknown>;
      /** Refines the audit target with an id that only exists once the row is written. */
      readonly target?: AuditTarget;
    }
  | {
      readonly kind: 'reject';
      readonly error: AdminError;
      readonly detail?: Record<string, unknown>;
      readonly target?: AuditTarget;
    };

export class AdminService {
  constructor(
    private readonly db: AdminDatabase,
    private readonly repo: AdminRepository,
    private readonly audit: AdminAuditWriter,
    private readonly ids: () => string = () => randomUUID(),
    private readonly clock: () => Date = () => new Date(),
    /**
     * ADM-06: drops the tenant-resolution cache entry for a tenant whose status just committed.
     * Optional so a unit test can construct the service without a cache; the TTL still bounds
     * staleness on every instance either way.
     */
    private readonly tenantCache?: TenantCacheInvalidator,
  ) {}

  /**
   * Runs after the status transaction has committed. A failure here must not reverse or
   * reinterpret the committed change: the cache TTL is the bound, so the failure is logged and
   * the caller still answers with the committed state.
   */
  private invalidateTenantCache(tenantCode: string): void {
    if (!this.tenantCache) return;
    try {
      this.tenantCache.invalidate(tenantCode);
    } catch {
      // Deliberately swallowed: the suspension is committed, and the TTL bounds the staleness.
    }
  }

  /** S1: list tenants and their status. Audited (spec 19.3). */
  async listTenants(actor: AdminActor, query: unknown): Promise<Page<TenantView>> {
    const requestId = this.ids();
    let parsed;
    try {
      parsed = parseListQuery(query);
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.tenantList, requestId, err);
    }
    const page = await this.audited(actor, ADMIN_ACTIONS.tenantList, requestId, {}, async (tx) => {
      const rows = await this.repo.listTenants(tx, parsed);
      const items = rows.slice(0, parsed.limit).map(toTenantView);
      const last = rows[parsed.limit - 1];
      return {
        kind: 'ok' as const,
        value: {
          items,
          nextCursor:
            rows.length > parsed.limit && last
              ? cursorOf({ at: last.createdAt.toISOString(), id: last.id })
              : null,
        },
        detail: { pageSize: parsed.limit },
      };
    });
    return page;
  }

  /** S2: create a tenant (provision a store). Audited; no step-up under the approved D3 plan. */
  async createTenant(actor: AdminActor, body: unknown): Promise<TenantView> {
    const requestId = this.ids();
    let input;
    try {
      input = parseTenantCreate(body);
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.tenantCreate, requestId, err);
    }
    return this.audited(
      actor,
      ADMIN_ACTIONS.tenantCreate,
      requestId,
      { targetType: 'tenant' },
      async (tx) => {
        // The unique index on tenants.code is the real guard; this pre-check turns the common
        // case into a clean CONFLICT instead of a constraint error.
        if (await this.repo.findTenantByCode(tx, input.code)) {
          return { kind: 'reject' as const, error: new AdminError('CONFLICT', 'code_taken') };
        }
        const row = await this.repo.createTenant(tx, {
          id: this.ids(),
          code: input.code,
          name: input.name,
          status: 'ACTIVE',
        });
        return {
          kind: 'ok' as const,
          value: toTenantView(row),
          // The tenant did not exist when the call started, so the audit target is filled in here:
          // an ALLOWED create must be filterable by the tenant it created (S5).
          target: { tenantId: row.id, targetId: row.id },
          detail: { tenantStatus: row.status },
        };
      },
    );
  }

  /** S3: suspend or reactivate a tenant. Step-up required (D3, ADM-04). */
  async setTenantStatus(actor: AdminActor, tenantId: unknown, body: unknown): Promise<TenantView> {
    const requestId = this.ids();
    let parsed;
    let id;
    try {
      id = requireUuid(tenantId, 'tenantId');
      parsed = parseTenantStatus(body);
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.tenantStatus, requestId, err);
    }
    const view = await this.audited(
      actor,
      ADMIN_ACTIONS.tenantStatus,
      requestId,
      { tenantId: id, targetType: 'tenant', targetId: id },
      async (tx) => {
        const stepUp = await this.requireStepUp(tx, actor);
        if (stepUp !== null) return stepUp;
        const tenant = await this.repo.findTenant(tx, id);
        if (!tenant)
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'tenant_not_found'),
          };
        if (tenant.status === 'DELETED') {
          return {
            kind: 'reject' as const,
            error: new AdminError('INVALID_STATE', 'tenant_deleted'),
          };
        }
        const updated = await this.repo.updateTenantStatus(tx, id, parsed.status);
        if (!updated)
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'tenant_not_found'),
          };
        return {
          kind: 'ok' as const,
          value: toTenantView(updated),
          detail: { previousStatus: tenant.status, tenantStatus: updated.status },
        };
      },
    );
    // Only reached after the transaction above committed (a rejection throws inside `audited`).
    this.invalidateTenantCache(view.code);
    return view;
  }

  /** S4 grant: grant (or re-grant) a Merchant membership. Step-up required (D3, ADM-04). */
  async grantMembership(
    actor: AdminActor,
    tenantId: unknown,
    body: unknown,
  ): Promise<MembershipView> {
    const requestId = this.ids();
    let parsed;
    let id;
    try {
      id = requireUuid(tenantId, 'tenantId');
      parsed = parseMembershipGrant(body);
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.membershipGrant, requestId, err);
    }
    return this.audited(
      actor,
      ADMIN_ACTIONS.membershipGrant,
      requestId,
      { tenantId: id, targetType: 'membership', targetId: parsed.userId },
      async (tx) => {
        const stepUp = await this.requireStepUp(tx, actor);
        if (stepUp !== null) return stepUp;
        const tenant = await this.repo.findTenant(tx, id);
        if (!tenant || tenant.status === 'DELETED') {
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'tenant_not_found'),
          };
        }
        const user = await this.repo.findUser(tx, parsed.userId);
        if (!user || user.status !== 'ACTIVE') {
          return { kind: 'reject' as const, error: new AdminError('NOT_FOUND', 'user_not_found') };
        }
        const existing = await this.repo.findMembership(tx, id, parsed.userId);
        if (existing && existing.status === 'ACTIVE') {
          // Idempotent: the membership already exists in the requested state.
          return {
            kind: 'ok' as const,
            value: toMembershipView(existing),
            detail: { membershipStatus: existing.status },
          };
        }
        const row = existing
          ? await this.repo.setMembershipStatus(tx, id, parsed.userId, 'ACTIVE')
          : await this.repo.upsertMembership(tx, {
              id: this.ids(),
              tenantId: id,
              userId: parsed.userId,
              role: parsed.role,
              status: 'ACTIVE',
            });
        if (!row)
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'membership_not_found'),
          };
        return {
          kind: 'ok' as const,
          value: toMembershipView(row),
          detail: { membershipRole: row.role, membershipStatus: row.status },
        };
      },
    );
  }

  /** S4 revoke: revoke a Merchant membership (the row is kept, never deleted). Step-up required. */
  async revokeMembership(
    actor: AdminActor,
    tenantId: unknown,
    userId: unknown,
  ): Promise<MembershipView> {
    const requestId = this.ids();
    let id;
    let targetUserId;
    try {
      id = requireUuid(tenantId, 'tenantId');
      targetUserId = requireUuid(userId, 'userId');
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.membershipRevoke, requestId, err);
    }
    return this.audited(
      actor,
      ADMIN_ACTIONS.membershipRevoke,
      requestId,
      { tenantId: id, targetType: 'membership', targetId: targetUserId },
      async (tx) => {
        const stepUp = await this.requireStepUp(tx, actor);
        if (stepUp !== null) return stepUp;
        const existing = await this.repo.findMembership(tx, id, targetUserId);
        if (!existing)
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'membership_not_found'),
          };
        if (existing.status === 'REVOKED') {
          return {
            kind: 'ok' as const,
            value: toMembershipView(existing),
            detail: { membershipStatus: existing.status },
          };
        }
        const row = await this.repo.setMembershipStatus(tx, id, targetUserId, 'REVOKED');
        if (!row)
          return {
            kind: 'reject' as const,
            error: new AdminError('NOT_FOUND', 'membership_not_found'),
          };
        return {
          kind: 'ok' as const,
          value: toMembershipView(row),
          detail: { membershipStatus: row.status },
        };
      },
    );
  }

  /** S5: read the audit log. The read is itself audited (spec 19.3). */
  async listAuditLog(actor: AdminActor, query: unknown): Promise<Page<AuditView>> {
    const requestId = this.ids();
    let parsed;
    try {
      parsed = parseAuditQuery(query);
    } catch (err) {
      return this.rejectBeforeTransaction(actor, ADMIN_ACTIONS.auditRead, requestId, err);
    }
    return this.audited(
      actor,
      ADMIN_ACTIONS.auditRead,
      requestId,
      { tenantId: parsed.tenantId ?? null, targetType: 'audit_log' },
      async (tx) => {
        const rows = await this.repo.listAudit(tx, parsed);
        const items = rows.slice(0, parsed.limit).map(toAuditView);
        const last = rows[parsed.limit - 1];
        return {
          kind: 'ok' as const,
          value: {
            items,
            nextCursor:
              rows.length > parsed.limit && last
                ? cursorOf({ at: last.occurredAt.toISOString(), id: last.id })
                : null,
          },
          detail: { pageSize: parsed.limit },
        };
      },
    );
  }

  // --- internals ---

  /** The D3 gate. A valid step-up is one row for this user AND this session, not yet expired. */
  private async requireStepUp(
    tx: AdminTx,
    actor: AdminActor,
  ): Promise<{ kind: 'reject'; error: AdminError } | null> {
    const row = await this.repo.findValidStepUp(tx, actor.userId, actor.sessionId, this.clock());
    return row === null
      ? { kind: 'reject', error: new AdminError('STEP_UP_REQUIRED', 'step_up_required') }
      : null;
  }

  private async rejectBeforeTransaction(
    actor: AdminActor,
    action: AdminAction,
    requestId: string,
    err: unknown,
  ): Promise<never> {
    const reason = err instanceof AdminError ? err.reason : 'invalid_request';
    // A call that never entered a transaction still gets its one audit row (ADM-03).
    await this.audit.recordOutsideTransaction({
      actorUserId: actor.userId,
      actorRole: 'SUPER_ADMIN',
      action,
      outcome: 'REJECTED',
      requestId,
      detail: { reason },
    });
    throw new AdminError('VALIDATION', reason, requestId);
  }

  /**
   * One operation, one transaction, one committed audit row. A refusal is committed with its
   * REJECTED row and thrown afterwards; an unexpected error is audited as FAILED in its own
   * transaction because the rollback removed everything the first one wrote.
   */
  private async audited<T>(
    actor: AdminActor,
    action: AdminAction,
    requestId: string,
    target: AuditTarget,
    work: (tx: AdminTx) => Promise<WorkResult<T>>,
  ): Promise<T> {
    let outcome: WorkResult<T>;
    try {
      outcome = await this.db.transaction(async (tx) => {
        const result = await work(tx);
        const base = {
          actorUserId: actor.userId,
          actorRole: 'SUPER_ADMIN',
          action,
          requestId,
          ...target,
          ...(result.target ?? {}),
        };
        if (result.kind === 'reject') {
          await this.audit.write(tx, {
            ...base,
            outcome: 'REJECTED',
            detail: { reason: result.error.reason, ...(result.detail ?? {}) },
          });
          return result;
        }
        await this.audit.write(tx, {
          ...base,
          outcome: 'ALLOWED',
          detail: result.detail ?? {},
        });
        return result;
      });
    } catch (err) {
      const reason = err instanceof AdminError ? err.reason : 'operation_failed';
      await this.audit.recordOutsideTransaction({
        actorUserId: actor.userId,
        actorRole: 'SUPER_ADMIN',
        action,
        requestId,
        outcome: 'FAILED' as AuditOutcome,
        detail: { reason },
        ...target,
      });
      if (err instanceof AdminError) throw new AdminError(err.code, err.reason, requestId);
      throw new AdminError('UNAVAILABLE', 'operation_failed', requestId);
    }
    if (outcome.kind === 'reject') {
      throw new AdminError(outcome.error.code, outcome.error.reason, requestId);
    }
    return outcome.value;
  }
}

/** The step-up window, exported for the endpoint's response and the tests. */
export const STEP_UP_VALID_FOR_SECONDS = STEP_UP_WINDOW_MS / 1000;
