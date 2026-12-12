import { PrismaClient } from '@prisma/client';
import { TenantTransactionRunner } from '../../../common/tenancy/tenant-transaction-runner';
import { AdminIdentityReader, SuperAdminIdentity } from '../domain/admin-ports';

/**
 * The caller's own row, read on the ORDINARY runtime connection under a SUPER_ADMIN context.
 *
 * Why not the admin connection: an authorization check must not need the privileged credential.
 * Reading the caller's own row through multistore_app keeps the admin connection out of every
 * request that has not already been authorized, which is what the 6.4 boundary ("no ordinary
 * API request can reach the Super Admin database connection") is about. The two self-read
 * policies added in the IP-8 migration scope these reads to `id = app.user_id`, exactly like
 * the CUSTOMER/MERCHANT self-reads, so no other row is reachable.
 *
 * The password hash is read here for D3 only, and is never logged, cached or returned to a
 * client: ADM-05 forbids the admin role any grant on it, which is why step-up verification
 * cannot run on the admin connection at all.
 */
export class PrismaAdminIdentityReader implements AdminIdentityReader {
  constructor(private readonly runner: TenantTransactionRunner) {}

  async loadSuperAdmin(userId: string, sessionId: string): Promise<SuperAdminIdentity | null> {
    return this.runner.run({ role: 'SUPER_ADMIN', userId }, async (tx) => {
      const db = tx as PrismaClient;
      const users = await db.$queryRaw<
        { id: string; email: string; status: string; is_super_admin: boolean }[]
      >`SELECT id::text AS id, email, status, is_super_admin FROM users WHERE id = ${userId}::uuid`;
      const user = users[0];
      if (!user) return null;
      const sessions = await db.$queryRaw<{ revoked_at: Date | null; expires_at: Date }[]>`
        SELECT revoked_at, expires_at FROM sessions
        WHERE id = ${sessionId}::uuid AND user_id = ${userId}::uuid`;
      const session = sessions[0];
      const now = new Date();
      return {
        userId: user.id,
        email: user.email,
        active: user.status === 'ACTIVE',
        isSuperAdmin: user.is_super_admin === true,
        // A logged-out, revoked or expired session is not a valid admin context even while its
        // access token is still inside its 15-minute lifetime (8.3 revoked-access handling).
        sessionActive:
          session !== undefined && session.revoked_at === null && session.expires_at > now,
      };
    });
  }

  async readPasswordHash(userId: string): Promise<string | null> {
    return this.runner.run({ role: 'SUPER_ADMIN', userId }, async (tx) => {
      const db = tx as PrismaClient;
      const rows = await db.$queryRaw<{ password_hash: string }[]>`
        SELECT password_hash FROM users WHERE id = ${userId}::uuid`;
      return rows[0]?.password_hash ?? null;
    });
  }
}
