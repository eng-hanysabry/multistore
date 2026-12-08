import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';

/**
 * DI-2: the merchant logo lifecycle as the branding module needs it.
 *
 * The branding PATCH is a logo mutation like upload and removal, so it must not write
 * `store_branding.logo_media_id` itself. It declares the operations it needs and the media
 * module's `MediaService` satisfies this port structurally (the same way the branding
 * module already consumes the media module's storage provider), which keeps the lifecycle
 * implementation single and the module graph acyclic: branding depends on media, media
 * never depends on branding.
 */

/** Verified merchant scope: tenant from the resolved URL, user from the token (6.3). */
export interface LogoScope {
  readonly tenantId: string;
  readonly userId: string;
}

/** Outcome of an assignment attempt inside the caller's transaction. */
export interface LogoAssignment {
  /** False when the id names no ACTIVE STORE_LOGO this tenant is allowed to assign. */
  readonly assigned: boolean;
  /** Storage keys of the logo row that was replaced; deleted after the caller commits. */
  readonly removedStorageKeys: readonly string[];
}

export interface MerchantLogoLifecycle {
  /**
   * Must run inside the caller's transaction. Locks the logo pointer (the serialization
   * point shared with upload and removal), validates that the target is an ACTIVE
   * STORE_LOGO of this tenant, points the store at it and deletes the previous logo row.
   * Assigning the id that is already current is a no-op with no destructive side effect.
   */
  assignLogoWithinTransaction(tx: TxHandle, mediaId: string): Promise<LogoAssignment>;
  /**
   * Must run inside the caller's transaction. Locks the pointer, clears it, deletes the
   * logo row it named and returns that row's storage keys.
   */
  removeLogoWithinTransaction(tx: TxHandle): Promise<readonly string[]>;
  /**
   * Must run after the caller commits. Deletes the replaced logo's objects; an object that
   * cannot be deleted is preserved as an ORPHANED row (DI-1: no automated cleanup).
   */
  deleteLogoObjects(scope: LogoScope, keys: readonly string[]): Promise<void>;
}
