import { Injectable, OnModuleDestroy } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';
import { AdminError } from '../domain/admin-rules';
import { AdminDatabase, AdminTx } from '../domain/admin-ports';

/**
 * The privileged admin connection (spec 6.6): `ADMIN_DATABASE_URL` as multistore_admin, and
 * nothing else. Two properties matter and are enforced here rather than trusted:
 *
 * 1. It never falls back to DATABASE_URL. Prisma resolves a missing `datasourceUrl` from the
 *    schema's `env("DATABASE_URL")`, so the client is only ever built with an explicit URL, and
 *    an empty or missing URL produces UnavailableAdminDatabase instead of a client. The config
 *    parser separately refuses an ADMIN_DATABASE_URL whose login is not multistore_admin.
 * 2. The connection is exposed only as `transaction()`: one admin operation is one transaction,
 *    so the operation and its audit row commit or roll back together, and no caller can hold a
 *    client and run statements outside a transaction.
 */
export class AdminPrismaDatabase implements AdminDatabase {
  private readonly client: PrismaClient;

  constructor(datasourceUrl: string, timeoutMs = 10_000) {
    if (!datasourceUrl) {
      throw new Error('AdminPrismaDatabase requires an explicit ADMIN_DATABASE_URL');
    }
    this.client = new PrismaClient({ datasourceUrl });
    this.timeoutMs = timeoutMs;
  }

  private readonly timeoutMs: number;

  transaction<T>(work: (tx: AdminTx) => Promise<T>): Promise<T> {
    return this.client.$transaction((tx) => work(tx), { timeout: this.timeoutMs });
  }

  /** The role this connection actually runs as; asserted by the admin grants/role test. */
  async currentRole(): Promise<string> {
    const rows = await this.client.$queryRaw<{ u: string }[]>`SELECT current_user::text AS u`;
    return rows[0]?.u ?? '';
  }

  async close(): Promise<void> {
    await this.client.$disconnect();
  }
}

/**
 * Stands in for the admin connection when ADMIN_DATABASE_URL is not configured. The API still
 * boots (health and every tenant-facing route keep working) and every admin operation answers a
 * safe 503 instead of accidentally using the ordinary application connection.
 */
export class UnavailableAdminDatabase implements AdminDatabase {
  transaction<T>(work: (tx: AdminTx) => Promise<T>): Promise<T> {
    // The callback is accepted and never invoked: refusing here means no admin query can run on
    // the application connection by accident.
    void work;
    return Promise.reject(new AdminError('UNAVAILABLE', 'admin_database_not_configured'));
  }
}

/** Closes the admin client on shutdown, when one was created (no client otherwise). */
@Injectable()
export class AdminDatabaseLifecycle implements OnModuleDestroy {
  constructor(private readonly db: AdminDatabase) {}

  async onModuleDestroy(): Promise<void> {
    if (this.db instanceof AdminPrismaDatabase) await this.db.close();
  }
}
