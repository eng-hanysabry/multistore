import { PrismaClient } from '@prisma/client';
import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';
import {
  MerchantTenantRow,
  MerchantTenantsRepository,
} from '../domain/merchant-tenants-repository';

const txOf = (tx: TxHandle): PrismaClient => tx as PrismaClient;

/**
 * Lists the current user's ACTIVE merchant stores. The filters repeat what RLS already
 * enforces (defense in depth); the fixed ORDER BY keeps the list stable for the client.
 */
export class PrismaMerchantTenantsRepository implements MerchantTenantsRepository {
  async listActiveForCurrentUser(tx: TxHandle, userId: string): Promise<MerchantTenantRow[]> {
    const rows = await txOf(tx).$queryRaw<{ code: string; name: string }[]>`
      SELECT t.code, t.name
      FROM memberships m JOIN tenants t ON t.id = m.tenant_id
      WHERE m.user_id = ${userId}::uuid AND m.role = 'MERCHANT' AND m.status = 'ACTIVE'
        AND t.status = 'ACTIVE'
      ORDER BY lower(t.name), t.code`;
    return rows.map((r) => ({ tenantCode: r.code, name: r.name, status: 'ACTIVE' as const }));
  }
}
