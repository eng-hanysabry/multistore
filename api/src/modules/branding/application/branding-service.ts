import { TenantTransactionRunner } from '../../../common/tenancy/tenant-transaction-runner';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { ContactDetails } from '../../../common/validation/field-policies';
import { BrandingError } from '../domain/branding-errors';
import { MerchantLogoLifecycle } from '../domain/branding-logo-lifecycle';
import { BrandingRepository, BrandingRow } from '../domain/branding-repository';
import {
  BrandingInput,
  ImageVariant,
  LogoStorage,
  assertBrandingInput,
  assertContactDetailsInput,
  assertLogoMediaId,
  resolveLogoUpdate,
} from '../domain/branding-rules';

export interface PublicScope {
  readonly tenantId: string;
  /** Always set: TenantResolverGuard resolved and validated the URL code (6.3). */
  readonly tenantCode: string;
  readonly userId?: string;
}

export interface MerchantScope {
  readonly tenantId: string;
  readonly userId: string;
}

/** Public store profile: published branding + contact details, no internal fields. */
export interface StoreProfile {
  readonly displayName: string;
  readonly primaryColor: string;
  readonly secondaryColor: string | null;
  /** Present only when a servable logo exists; built from the verified URL code. */
  readonly logoUrl: string | null;
  readonly contactDetails: ContactDetails;
}

export interface MerchantBranding {
  readonly displayName: string;
  readonly primaryColor: string;
  readonly secondaryColor: string | null;
  readonly logoMediaId: string | null;
  readonly updatedAt: string;
}

export interface ServedLogo {
  readonly bytes: Uint8Array;
  readonly contentType: string;
}

/**
 * Branding use cases (IP-6 Step 2; D1-D4, D8). Public reads run under GUEST/CUSTOMER
 * RLS so only ACTIVE tenants' rows are visible; merchant writes run under MERCHANT RLS
 * scoped to the resolved URL tenant. PATCH replaces the full record, so replays are
 * naturally idempotent (A-18 semantics for a full-state update).
 *
 * DI-2: the logo field is the one exception to "full replace". It has three states -
 * absent (keep the current logo), explicit null (remove it) and an id (assign it) - and
 * the two states that change the logo are executed by the merchant logo lifecycle, in the
 * same transaction as the branding fields, never by a direct column write here.
 */
export class BrandingService {
  constructor(
    private readonly runner: TenantTransactionRunner,
    private readonly repo: BrandingRepository,
    private readonly storage: LogoStorage,
    private readonly logos: MerchantLogoLifecycle,
  ) {}

  private publicCtx(scope: PublicScope): TenantContext {
    return scope.userId === undefined
      ? { role: 'GUEST', tenantId: scope.tenantId, tenantCode: scope.tenantCode }
      : {
          role: 'CUSTOMER',
          tenantId: scope.tenantId,
          tenantCode: scope.tenantCode,
          userId: scope.userId,
        };
  }

  private merchantCtx(scope: MerchantScope): TenantContext {
    return { role: 'MERCHANT', tenantId: scope.tenantId, userId: scope.userId };
  }

  private toProfile(row: BrandingRow | null, contact: unknown, tenantCode: string): StoreProfile {
    return {
      displayName: row?.displayName ?? '',
      primaryColor: row?.primaryColor ?? '',
      secondaryColor: row?.secondaryColor ?? null,
      logoUrl: row?.logoMediaId ? `/t/${tenantCode}/branding/logo` : null,
      contactDetails: (contact ?? {}) as ContactDetails,
    };
  }

  async getStoreProfile(scope: PublicScope): Promise<StoreProfile | null> {
    return this.runner.run(this.publicCtx(scope), async (tx) => {
      const row = await this.repo.findPublicBranding(tx);
      const contact = await this.repo.findPublicContactDetails(tx);
      // A tenant with no branding row and no contact details has no published profile.
      if (row === null && (contact === null || contact === undefined)) return null;
      return this.toProfile(row, contact, scope.tenantCode);
    });
  }

  async serveLogo(scope: PublicScope, variant: ImageVariant): Promise<ServedLogo> {
    const found = await this.runner.run(this.publicCtx(scope), async (tx) => {
      const row = await this.repo.findPublicBranding(tx);
      if (!row?.logoMediaId) return null;
      const media = await this.repo.findMediaById(tx, row.logoMediaId);
      // RLS (media_logo_public_read) already enforces ACTIVE tenant + STORE_LOGO +
      // ACTIVE status; the explicit checks repeat the boundary at the service layer.
      if (!media || media.kind !== 'STORE_LOGO' || media.status !== 'ACTIVE') return null;
      return media;
    });
    if (!found) throw new BrandingError('NOT_FOUND');
    const variants = found.variants as Record<string, { key?: string } | undefined> | null;
    const key = variants?.[variant]?.key ?? found.driveFileKey;
    if (!key) throw new BrandingError('NOT_FOUND');
    const obj = await this.storage.retrieve(key);
    if (!obj) throw new BrandingError('NOT_FOUND');
    return { bytes: obj.bytes, contentType: found.contentType };
  }

  async getMerchantBranding(scope: MerchantScope): Promise<MerchantBranding | null> {
    return this.runner.run(this.merchantCtx(scope), async (tx) => {
      const row = await this.repo.findForMerchant(tx);
      return row ? this.toMerchant(row) : null;
    });
  }

  async updateBranding(scope: MerchantScope, input: BrandingInput): Promise<MerchantBranding> {
    assertBrandingInput(input);
    const logo = resolveLogoUpdate(input.logoMediaId);
    // A malformed id is rejected before a transaction opens (STM-21); existence, kind,
    // state and tenant ownership are checked inside the transaction, under the pointer lock.
    if (logo.kind === 'assign') assertLogoMediaId(logo.mediaId);
    const written = await this.runner.run(this.merchantCtx(scope), async (tx) => {
      // Branding fields first: the upsert takes the store_branding row lock that every logo
      // mutation serializes on, and it creates the row a store needs before it can have a
      // logo. It never writes logo_media_id, so an omitted field cannot disturb the logo.
      await this.repo.upsert(tx, {
        tenantId: scope.tenantId,
        displayName: input.displayName,
        primaryColor: input.primaryColor,
        secondaryColor: input.secondaryColor ?? null,
      });
      let removedStorageKeys: readonly string[] = [];
      if (logo.kind === 'assign') {
        const assignment = await this.logos.assignLogoWithinTransaction(tx, logo.mediaId);
        // Unknown, another tenant's, wrong-kind or inactive media: one VALIDATION answer, so
        // the rejection never reveals another tenant's media and the transaction rolls back.
        if (!assignment.assigned) throw new BrandingError('VALIDATION');
        removedStorageKeys = assignment.removedStorageKeys;
      } else if (logo.kind === 'remove') {
        removedStorageKeys = await this.logos.removeLogoWithinTransaction(tx);
      }
      const row = await this.repo.findForMerchant(tx);
      if (!row) throw new BrandingError('INVALID_STATE');
      return { branding: this.toMerchant(row), removedStorageKeys };
    });
    // The replaced logo's objects are deleted only after the commit; a failed delete is
    // kept as an ORPHANED row by the lifecycle (DI-1: no automated cleanup).
    await this.logos.deleteLogoObjects(scope, written.removedStorageKeys);
    return written.branding;
  }

  async getMerchantContact(scope: MerchantScope): Promise<ContactDetails> {
    return this.runner.run(this.merchantCtx(scope), async (tx) => {
      return ((await this.repo.findContactForMerchant(tx)) ?? {}) as ContactDetails;
    });
  }

  async updateContactDetails(scope: MerchantScope, value: unknown): Promise<ContactDetails> {
    const details = assertContactDetailsInput(value);
    return this.runner.run(this.merchantCtx(scope), async (tx) => {
      await this.repo.updateContactDetails(tx, details);
      return ((await this.repo.findContactForMerchant(tx)) ?? {}) as ContactDetails;
    });
  }

  private toMerchant(row: BrandingRow): MerchantBranding {
    return {
      displayName: row.displayName,
      primaryColor: row.primaryColor,
      secondaryColor: row.secondaryColor,
      logoMediaId: row.logoMediaId,
      updatedAt: row.updatedAt,
    };
  }
}
