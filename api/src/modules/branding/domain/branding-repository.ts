import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';

/** Branding row: internal shape; the public projection never exposes raw media fields. */
export interface BrandingRow {
  readonly tenantId: string;
  readonly displayName: string;
  readonly primaryColor: string;
  readonly secondaryColor: string | null;
  readonly logoMediaId: string | null;
  readonly updatedAt: string;
}

/** Logo media facts needed for serving; drive_file_key stays server-side (8.3). */
export interface LogoMediaRow {
  readonly id: string;
  readonly status: string;
  readonly kind: string;
  readonly contentType: string;
  readonly driveFileKey: string | null;
  readonly variants: unknown;
}

export interface BrandingRepository {
  /** Public read under GUEST/CUSTOMER RLS: only ACTIVE tenants' rows are visible. */
  findPublicBranding(tx: TxHandle): Promise<BrandingRow | null>;
  /** Public read of tenants.contact_details under the same RLS context. */
  findPublicContactDetails(tx: TxHandle): Promise<unknown | null>;
  /** Merchant read of their own tenant's branding row (any state). */
  findForMerchant(tx: TxHandle): Promise<BrandingRow | null>;
  /** Merchant read of their own tenant's contact_details. */
  findContactForMerchant(tx: TxHandle): Promise<unknown | null>;
  /**
   * Writes the branding fields only (DI-2). `logo_media_id` is deliberately outside this
   * signature and this statement: the logo pointer is owned by the merchant logo lifecycle
   * (upload, removal and the branding PATCH through `MerchantLogoLifecycle`), so no caller
   * can move it without the coordination and cleanup that path provides.
   */
  upsert(tx: TxHandle, row: Omit<BrandingRow, 'updatedAt' | 'logoMediaId'>): Promise<void>;
  updateContactDetails(tx: TxHandle, details: unknown): Promise<void>;
  /** Media row by id under the current RLS context (cross-tenant rows are invisible). */
  findMediaById(tx: TxHandle, mediaId: string): Promise<LogoMediaRow | null>;
}
