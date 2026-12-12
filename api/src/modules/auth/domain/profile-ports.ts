import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';
import { ProfileLocale, ProfilePatch } from './profile-rules';

/** The Customer's own profile row, as the API returns it. */
export interface ProfileRow {
  readonly userId: string;
  readonly email: string;
  readonly displayName: string | null;
  readonly locale: ProfileLocale;
}

/**
 * Reads and writes the caller's own row. Every statement runs inside a tenant transaction with
 * app.user_id set, so the user_self and user_self_update RLS policies decide what is visible and
 * writable; the store never filters by an id taken from the request body.
 */
export interface ProfileStore {
  find(tx: TxHandle, userId: string): Promise<ProfileRow | null>;
  update(tx: TxHandle, userId: string, patch: ProfilePatch): Promise<ProfileRow | null>;
}
