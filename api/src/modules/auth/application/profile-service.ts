import { TenantTransactionRunner } from '../../../common/tenancy/tenant-transaction-runner';
import { AppRole } from '../../../common/tenancy/tenant-context';
import { ProfileRow, ProfileStore } from '../domain/profile-ports';
import { ProfilePatch, parseProfilePatch } from '../domain/profile-rules';

export interface ProfileActor {
  readonly role: AppRole;
  readonly userId: string;
}

/**
 * C8: read and update the caller's own profile. The actor comes from the verified token, never
 * from the request, and every query runs inside a tenant transaction with app.user_id set so the
 * RLS policies decide ownership.
 */
export class ProfileService {
  constructor(
    private readonly runner: TenantTransactionRunner,
    private readonly store: ProfileStore,
  ) {}

  async get(actor: ProfileActor): Promise<ProfileRow | null> {
    return this.runner.run({ role: actor.role, userId: actor.userId }, (tx) =>
      this.store.find(tx, actor.userId),
    );
  }

  async update(
    actor: ProfileActor,
    input: { displayName?: unknown; locale?: unknown },
  ): Promise<ProfileRow | null> {
    const patch: ProfilePatch = parseProfilePatch(input);
    return this.runner.run({ role: actor.role, userId: actor.userId }, (tx) =>
      this.store.update(tx, actor.userId, patch),
    );
  }
}
