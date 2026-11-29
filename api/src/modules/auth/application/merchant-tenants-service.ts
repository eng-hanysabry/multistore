import { TenantTransactionRunner } from '../../../common/tenancy/tenant-transaction-runner';
import {
  MerchantTenantRow,
  MerchantTenantsRepository,
} from '../domain/merchant-tenants-repository';

/**
 * IP-7 B2: the stores a merchant user can pick from. The user id comes from the verified
 * access token only. The transaction runs under MERCHANT RLS with NO tenant context:
 * membership_self limits memberships to the user's own rows and
 * tenants_merchant_member_read limits tenants to ACTIVE ones with an ACTIVE membership,
 * so the database itself cannot return another user's or an inactive store.
 */
export class MerchantTenantsService {
  constructor(
    private readonly runner: TenantTransactionRunner,
    private readonly repo: MerchantTenantsRepository,
  ) {}

  list(userId: string): Promise<MerchantTenantRow[]> {
    return this.runner.run({ role: 'MERCHANT', userId }, (tx) =>
      this.repo.listActiveForCurrentUser(tx, userId),
    );
  }
}
