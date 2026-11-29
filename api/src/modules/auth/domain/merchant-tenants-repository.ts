import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';

/** One store the current user may manage. No ids, no storage, no member data (IP-7 B2). */
export interface MerchantTenantRow {
  readonly tenantCode: string;
  readonly name: string;
  readonly status: 'ACTIVE';
}

/**
 * Port for the merchant's own store list. Runs inside the caller's MERCHANT transaction;
 * the user is the one in the RLS context (app.user_id), never a parameter from a client.
 */
export interface MerchantTenantsRepository {
  listActiveForCurrentUser(tx: TxHandle, userId: string): Promise<MerchantTenantRow[]>;
}
