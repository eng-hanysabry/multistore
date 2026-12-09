import { randomUUID } from 'node:crypto';
import { Prisma } from '@prisma/client';
import {
  AdminAuditRow,
  AdminMembershipRow,
  AdminRepository,
  AdminStepUpRow,
  AdminTenantRow,
  AdminTx,
  AdminUserRow,
  AuditEntry,
  AuditFilter,
  TenantPageQuery,
} from '../domain/admin-ports';
import { AdminError } from '../domain/admin-rules';

/**
 * Every admin query, on the privileged connection, inside the caller's transaction. Raw SQL for
 * the same reason the tenant repositories use it: the RLS policies are the authorization
 * boundary, and the statements stay readable next to the schema they run against.
 *
 * Ids are generated here with randomUUID() (spec 5.6: client-side ids, never a database
 * default). Nothing in this file returns a column the admin role is not granted: password
 * hashes, tokens and codes are never selected (ADM-05).
 */

type Queryable = {
  $queryRaw<T = unknown>(
    query: TemplateStringsArray | Prisma.Sql,
    ...values: unknown[]
  ): Promise<T>;
  $executeRaw(query: TemplateStringsArray | Prisma.Sql, ...values: unknown[]): Promise<number>;
};

const q = (tx: AdminTx): Queryable => tx as Queryable;

interface RawTenant {
  id: string;
  code: string;
  name: string;
  status: string;
  created_at: Date;
  updated_at: Date;
}

interface RawMembership {
  id: string;
  tenant_id: string;
  user_id: string;
  role: string;
  status: string;
  created_at: Date;
}

interface RawAudit {
  id: string;
  occurred_at: Date;
  actor_user_id: string | null;
  actor_role: string | null;
  action: string;
  tenant_id: string | null;
  target_type: string | null;
  target_id: string | null;
  outcome: string;
  request_id: string | null;
}

const tenantOf = (r: RawTenant): AdminTenantRow => ({
  id: r.id,
  code: r.code,
  name: r.name,
  status: r.status,
  createdAt: r.created_at,
  updatedAt: r.updated_at,
});

const membershipOf = (r: RawMembership): AdminMembershipRow => ({
  id: r.id,
  tenantId: r.tenant_id,
  userId: r.user_id,
  role: r.role,
  status: r.status,
  createdAt: r.created_at,
});

const auditOf = (r: RawAudit): AdminAuditRow => ({
  id: r.id,
  occurredAt: r.occurred_at,
  actorUserId: r.actor_user_id,
  actorRole: r.actor_role,
  action: r.action,
  tenantId: r.tenant_id,
  targetType: r.target_type,
  targetId: r.target_id,
  outcome: r.outcome,
  requestId: r.request_id,
});

const TENANT_COLUMNS = Prisma.sql`id::text AS id, code, name, status, created_at, updated_at`;
const MEMBERSHIP_COLUMNS = Prisma.sql`id::text AS id, tenant_id::text AS tenant_id, user_id::text AS user_id, role, status, created_at`;

export class PrismaAdminRepository implements AdminRepository {
  async listTenants(tx: AdminTx, query: TenantPageQuery): Promise<AdminTenantRow[]> {
    // Keyset pagination on (created_at, id): stable, bounded, and never an OFFSET scan.
    const after = query.cursor
      ? Prisma.sql`AND (created_at, id) < (${query.cursor.at}::timestamptz, ${query.cursor.id}::uuid)`
      : Prisma.empty;
    const rows = await q(tx).$queryRaw<RawTenant[]>(Prisma.sql`
      SELECT ${TENANT_COLUMNS} FROM tenants
      WHERE true ${after}
      ORDER BY created_at DESC, id DESC
      LIMIT ${query.limit + 1}`);
    return rows.map(tenantOf);
  }

  async findTenant(tx: AdminTx, id: string): Promise<AdminTenantRow | null> {
    const rows = await q(tx).$queryRaw<RawTenant[]>(Prisma.sql`
      SELECT ${TENANT_COLUMNS} FROM tenants WHERE id = ${id}::uuid`);
    const row = rows[0];
    return row ? tenantOf(row) : null;
  }

  async findTenantByCode(tx: AdminTx, code: string): Promise<AdminTenantRow | null> {
    const rows = await q(tx).$queryRaw<RawTenant[]>(Prisma.sql`
      SELECT ${TENANT_COLUMNS} FROM tenants WHERE code = ${code}`);
    const row = rows[0];
    return row ? tenantOf(row) : null;
  }

  async createTenant(
    tx: AdminTx,
    row: { id: string; code: string; name: string; status: string },
  ): Promise<AdminTenantRow> {
    const rows = await q(tx).$queryRaw<RawTenant[]>(Prisma.sql`
      INSERT INTO tenants (id, code, name, status)
      VALUES (${row.id}::uuid, ${row.code}, ${row.name}, ${row.status})
      RETURNING ${TENANT_COLUMNS}`);
    const created = rows[0];
    if (!created) throw new AdminError('UNAVAILABLE', 'tenant_create_failed');
    return tenantOf(created);
  }

  async updateTenantStatus(
    tx: AdminTx,
    id: string,
    status: string,
  ): Promise<AdminTenantRow | null> {
    const rows = await q(tx).$queryRaw<RawTenant[]>(Prisma.sql`
      UPDATE tenants SET status = ${status}, updated_at = now()
      WHERE id = ${id}::uuid
      RETURNING ${TENANT_COLUMNS}`);
    const row = rows[0];
    return row ? tenantOf(row) : null;
  }

  async findUser(tx: AdminTx, id: string): Promise<AdminUserRow | null> {
    // The admin grant is column-level: id, email, status, created_at. Nothing else is readable.
    const rows = await q(tx).$queryRaw<{ id: string; email: string; status: string }[]>(
      Prisma.sql`SELECT id::text AS id, email, status FROM users WHERE id = ${id}::uuid`,
    );
    return rows[0] ?? null;
  }

  async findMembership(
    tx: AdminTx,
    tenantId: string,
    userId: string,
  ): Promise<AdminMembershipRow | null> {
    const rows = await q(tx).$queryRaw<RawMembership[]>(Prisma.sql`
      SELECT ${MEMBERSHIP_COLUMNS} FROM memberships
      WHERE tenant_id = ${tenantId}::uuid AND user_id = ${userId}::uuid`);
    const row = rows[0];
    return row ? membershipOf(row) : null;
  }

  async upsertMembership(
    tx: AdminTx,
    row: { id: string; tenantId: string; userId: string; role: string; status: string },
  ): Promise<AdminMembershipRow> {
    const rows = await q(tx).$queryRaw<RawMembership[]>(Prisma.sql`
      INSERT INTO memberships (id, tenant_id, user_id, role, status)
      VALUES (${row.id}::uuid, ${row.tenantId}::uuid, ${row.userId}::uuid, ${row.role}, ${row.status})
      RETURNING ${MEMBERSHIP_COLUMNS}`);
    const created = rows[0];
    if (!created) throw new AdminError('UNAVAILABLE', 'membership_write_failed');
    return membershipOf(created);
  }

  async setMembershipStatus(
    tx: AdminTx,
    tenantId: string,
    userId: string,
    status: string,
  ): Promise<AdminMembershipRow | null> {
    // A revoke keeps the row and its history; the unique (tenant_id, user_id) row is reused by
    // a later grant, so a membership is never duplicated.
    const rows = await q(tx).$queryRaw<RawMembership[]>(Prisma.sql`
      UPDATE memberships SET status = ${status}
      WHERE tenant_id = ${tenantId}::uuid AND user_id = ${userId}::uuid
      RETURNING ${MEMBERSHIP_COLUMNS}`);
    const row = rows[0];
    return row ? membershipOf(row) : null;
  }

  async listAudit(tx: AdminTx, filter: AuditFilter): Promise<AdminAuditRow[]> {
    const after = filter.cursor
      ? Prisma.sql`AND (occurred_at, id) < (${filter.cursor.at}::timestamptz, ${filter.cursor.id}::uuid)`
      : Prisma.empty;
    const actor =
      filter.actorUserId === undefined
        ? Prisma.empty
        : Prisma.sql`AND actor_user_id = ${filter.actorUserId}::uuid`;
    const tenant =
      filter.tenantId === undefined
        ? Prisma.empty
        : Prisma.sql`AND tenant_id = ${filter.tenantId}::uuid`;
    const action =
      filter.action === undefined ? Prisma.empty : Prisma.sql`AND action = ${filter.action}`;
    const outcome =
      filter.outcome === undefined ? Prisma.empty : Prisma.sql`AND outcome = ${filter.outcome}`;
    const from =
      filter.from === undefined
        ? Prisma.empty
        : Prisma.sql`AND occurred_at >= ${filter.from}::timestamptz`;
    const to =
      filter.to === undefined
        ? Prisma.empty
        : Prisma.sql`AND occurred_at <= ${filter.to}::timestamptz`;
    // `detail` is deliberately not selected: the operator sees who/what/when/outcome, never a
    // stored payload.
    const rows = await q(tx).$queryRaw<RawAudit[]>(Prisma.sql`
      SELECT id::text AS id, occurred_at, actor_user_id::text AS actor_user_id, actor_role, action,
             tenant_id::text AS tenant_id, target_type, target_id::text AS target_id, outcome,
             request_id::text AS request_id
      FROM audit_log
      WHERE true ${after} ${actor} ${tenant} ${action} ${outcome} ${from} ${to}
      ORDER BY occurred_at DESC, id DESC
      LIMIT ${filter.limit + 1}`);
    return rows.map(auditOf);
  }

  async insertAudit(tx: AdminTx, entry: AuditEntry): Promise<void> {
    await q(tx).$executeRaw(Prisma.sql`
      INSERT INTO audit_log
        (id, actor_user_id, actor_role, action, tenant_id, target_type, target_id, outcome, request_id, detail)
      VALUES (
        ${randomUUID()}::uuid,
        ${entry.actorUserId}::uuid,
        ${entry.actorRole},
        ${entry.action},
        ${entry.tenantId}::uuid,
        ${entry.targetType},
        ${entry.targetId}::uuid,
        ${entry.outcome},
        ${entry.requestId}::uuid,
        ${entry.detail === null ? null : JSON.stringify(entry.detail)}::jsonb
      )`);
  }

  async insertStepUp(
    tx: AdminTx,
    row: { id: string; userId: string; sessionId: string; verifiedAt: Date; expiresAt: Date },
  ): Promise<void> {
    await q(tx).$executeRaw(Prisma.sql`
      INSERT INTO admin_step_up (id, user_id, session_id, verified_at, expires_at)
      VALUES (${row.id}::uuid, ${row.userId}::uuid, ${row.sessionId}::uuid,
              ${row.verifiedAt.toISOString()}::timestamptz, ${row.expiresAt.toISOString()}::timestamptz)`);
  }

  async findValidStepUp(
    tx: AdminTx,
    userId: string,
    sessionId: string,
    at: Date,
  ): Promise<AdminStepUpRow | null> {
    // Bound to BOTH the user and the session: a step-up can never be reused by another account
    // or carried over to a different session (D3, ADM-04).
    const rows = await q(tx).$queryRaw<
      { user_id: string; session_id: string; verified_at: Date; expires_at: Date }[]
    >(Prisma.sql`
      SELECT user_id::text AS user_id, session_id::text AS session_id, verified_at, expires_at
      FROM admin_step_up
      WHERE user_id = ${userId}::uuid AND session_id = ${sessionId}::uuid
        AND expires_at > ${at.toISOString()}::timestamptz
      ORDER BY expires_at DESC
      LIMIT 1`);
    const row = rows[0];
    if (!row) return null;
    return {
      userId: row.user_id,
      sessionId: row.session_id,
      verifiedAt: row.verified_at,
      expiresAt: row.expires_at,
    };
  }
}
