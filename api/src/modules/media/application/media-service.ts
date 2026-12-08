import { createHash, randomUUID } from 'node:crypto';
import {
  TenantTransactionRunner,
  TxHandle,
} from '../../../common/tenancy/tenant-transaction-runner';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { ImageProcessor, ProcessedImage } from '../domain/image-processor';
import { MediaIdempotencyRepository } from '../domain/media-idempotency-repository';
import { MediaError } from '../domain/media-errors';
import { MediaRecord, MediaRepository, NewMediaRow } from '../domain/media-repository';
import {
  IMAGE_VARIANTS,
  ImageVariant,
  MediaKind,
  MediaStatus,
  VariantMeta,
  VariantsJson,
  WEBP_CONTENT_TYPE,
  assertMediaChangeable,
  assertMediaDeletable,
  assertMediaServable,
  assertOriginalFilename,
  assertUuidParam,
  variantObjectKey,
} from '../domain/media-rules';
import { StorageProvider } from '../domain/storage-provider';

/** Verified caller scope: userId from the token, tenantId from the URL resolution (6.3). */
export interface MerchantScope {
  readonly tenantId: string;
  readonly userId: string;
}

/** Caller scope for image serving: identity only when a token verified (6.3). */
export interface ServingScope {
  readonly tenantId: string;
  readonly userId?: string;
  readonly role?: 'MERCHANT' | 'CUSTOMER' | 'SUPER_ADMIN';
}

export interface UploadedFile {
  readonly bytes: Uint8Array;
  readonly originalFilename?: string;
}

/** What the API may show about a media row: never a storage key or provider field (8.3). */
export interface MediaView {
  readonly id: string;
  readonly productId: string | null;
  readonly kind: MediaRecord['kind'];
  readonly status: MediaStatus;
  readonly contentType: string;
  readonly byteSize: number | null;
  readonly widthPx: number | null;
  readonly heightPx: number | null;
  readonly createdAt: string;
}

export interface MutationResult<T> {
  readonly status: number;
  readonly body: T;
  readonly replayed: boolean;
}

/**
 * DI-2: outcome of assigning an existing logo inside a caller's transaction. The branding
 * module declares the same shape as its own port, so the two modules meet through a
 * structural contract and neither imports the other's types.
 */
export interface LogoAssignment {
  readonly assigned: boolean;
  readonly removedStorageKeys: readonly string[];
}

export interface ServedImage {
  readonly bytes: Uint8Array;
  readonly contentType: string;
  /** 'public' only while the owning product is PUBLISHED; drafts are always private. */
  readonly visibility: 'public' | 'private';
}

/** Upper bound on concurrent sharp pipelines per process (8.6.9 memory bound). */
const MAX_CONCURRENT_PROCESSING = 2;

const sha256 = (data: Uint8Array | string): string =>
  createHash('sha256').update(data).digest('hex');

const isUniqueViolation = (e: unknown): boolean =>
  typeof e === 'object' && e !== null && (e as { code?: string }).code === '23505';

const toView = (r: MediaRecord): MediaView => ({
  id: r.id,
  productId: r.productId,
  kind: r.kind,
  status: r.status,
  contentType: r.contentType,
  byteSize: r.byteSize,
  widthPx: r.widthPx,
  heightPx: r.heightPx,
  createdAt: r.createdAt,
});

/**
 * Media use cases (IP-5 Step 6; spec 7, 8.6.9, 10.7; schema design G). StorageProvider
 * owns bytes, the database owns metadata, and the two are never assumed atomic (Batch 3
 * authorization section 10): objects are stored BEFORE the metadata row, an ACTIVE row
 * is only written once every required object exists, external deletes happen only AFTER
 * the database commit, and every object whose cleanup fails is preserved in an ORPHANED
 * row for manual reconciliation (DI-1 stays Deferred: no retry or cleanup job).
 */
export class MediaService {
  private active = 0;
  private readonly waiting: (() => void)[] = [];

  constructor(
    private readonly runner: TenantTransactionRunner,
    private readonly media: MediaRepository,
    private readonly idempotency: MediaIdempotencyRepository,
    private readonly storage: StorageProvider,
    private readonly processor: ImageProcessor,
    private readonly ids: () => string = () => randomUUID(),
  ) {}

  private ctx(scope: MerchantScope): TenantContext {
    return { role: 'MERCHANT', tenantId: scope.tenantId, userId: scope.userId };
  }

  /** Bounded sharp concurrency: excess requests wait for a processing slot. */
  private async processBounded(input: Uint8Array): Promise<ProcessedImage> {
    if (this.active >= MAX_CONCURRENT_PROCESSING)
      await new Promise<void>((resolve) => this.waiting.push(resolve));
    this.active += 1;
    try {
      return await this.processor.process(input);
    } finally {
      this.active -= 1;
      const next = this.waiting.shift();
      if (next) next();
    }
  }

  /** Idempotency-Key shape (G.7): 1 to 128 characters. */
  private assertKey(key: string): void {
    if (key.length < 1 || key.length > 128) throw new MediaError('VALIDATION');
  }

  /**
   * Deterministic request fingerprint (10.7): the action plus the payload fields that
   * give the request its meaning. For uploads the payload carries the SHA-256 of the
   * file bytes, never the bytes themselves.
   */
  private fingerprint(action: string, payload: unknown): string {
    return sha256(`${action}\n${JSON.stringify(payload)}`);
  }

  /**
   * Replay pre-check (M7-R-06): a request whose identity is already recorded is answered
   * from the stored result BEFORE any image processing or storage side effect, so a retry
   * neither redoes the work nor turns a storage failure into a 500 for an operation that
   * already succeeded. It runs after the guard chain and the cheap request checks, and it
   * is only a fast path: the authoritative claim is still the unique-constraint insert
   * inside the write transaction, so two concurrent duplicates cannot both execute.
   */
  private async replayOf<T>(
    scope: MerchantScope,
    action: string,
    key: string | undefined,
    payload: unknown,
  ): Promise<MutationResult<T> | null> {
    if (key === undefined) return null;
    this.assertKey(key);
    const requestHash = this.fingerprint(action, payload);
    return this.runner.run(this.ctx(scope), async (tx) => {
      const found = await this.idempotency.find(tx, action, key);
      if (!found) return null;
      if (found.requestHash !== requestHash) throw new MediaError('IDEMPOTENCY_CONFLICT');
      return { status: found.responseStatus, body: found.responseBody as T, replayed: true };
    });
  }

  private async idempotent<T>(
    scope: MerchantScope,
    action: string,
    key: string | undefined,
    payload: unknown,
    work: (tx: TxHandle) => Promise<MutationResult<T>>,
  ): Promise<MutationResult<T>> {
    if (key === undefined) return this.runner.run(this.ctx(scope), work);
    this.assertKey(key);
    const requestHash = this.fingerprint(action, payload);
    const lookup = async (tx: TxHandle): Promise<MutationResult<T> | undefined> => {
      const found = await this.idempotency.find(tx, action, key);
      if (!found) return undefined;
      if (found.requestHash !== requestHash) throw new MediaError('IDEMPOTENCY_CONFLICT');
      return { status: found.responseStatus, body: found.responseBody as T, replayed: true };
    };
    try {
      return await this.runner.run(this.ctx(scope), async (tx) => {
        const replay = await lookup(tx);
        if (replay) return replay;
        const result = await work(tx);
        const inserted = await this.idempotency.insert(tx, {
          id: this.ids(),
          action,
          key,
          requestHash,
          responseStatus: result.status,
          responseBody: result.body ?? null,
        });
        if (!inserted) throw new ConcurrentInsert();
        return result;
      });
    } catch (e) {
      if (!isUniqueViolation(e) && !(e instanceof ConcurrentInsert)) throw e;
      return this.runner.run(this.ctx(scope), async (tx) => {
        const replay = await lookup(tx);
        if (!replay) throw e;
        return replay;
      });
    }
  }

  /** Builds the three keyed variants for a new generation of one asset (G-4). */
  private keyedVariants(
    tenantId: string,
    assetId: string,
    processed: ProcessedImage,
    generation: string,
  ): VariantsJson {
    const meta = (variant: ImageVariant): VariantMeta => ({
      key: variantObjectKey(tenantId, assetId, variant, generation),
      widthPx: processed.variants[variant].widthPx,
      heightPx: processed.variants[variant].heightPx,
      byteSize: processed.variants[variant].byteSize,
    });
    return { original: meta('original'), thumb: meta('thumb'), display: meta('display') };
  }

  /**
   * Stores all three variants. On a partial variant storage failure (section 10) every
   * object already stored is compensated before the safe STORAGE_FAILURE is thrown, so
   * no unreferenced objects are left behind (orphans are recorded by compensate()).
   */
  private async storeVariants(
    scope: MerchantScope,
    productId: string | null,
    processed: ProcessedImage,
    variants: VariantsJson,
    kind: MediaKind = 'PRODUCT_IMAGE',
  ): Promise<void> {
    const stored: VariantMeta[] = [];
    try {
      for (const variant of IMAGE_VARIANTS) {
        const m = variants[variant];
        await this.storage.store({
          key: m.key,
          bytes: processed.variants[variant].bytes,
          contentType: WEBP_CONTENT_TYPE,
        });
        stored.push(m);
      }
    } catch {
      await this.compensate(scope, productId, stored, kind);
      throw new MediaError('STORAGE_FAILURE');
    }
  }

  /**
   * Compensation after a partial failure (section 10): delete every object already
   * stored. An object whose delete fails is NOT dropped silently — it is preserved in
   * an ORPHANED row (key retained, no automated cleanup, DI-1 Deferred).
   */
  private async compensate(
    scope: MerchantScope,
    productId: string | null,
    stored: readonly VariantMeta[],
    kind: MediaKind = 'PRODUCT_IMAGE',
  ): Promise<void> {
    for (const m of stored) {
      try {
        await this.storage.delete(m.key);
      } catch {
        await this.recordOrphan(scope, productId, m, kind).catch(() => undefined);
      }
    }
  }

  /** Persists a bare object key as an orphan when its dimensions are not recoverable. */
  private async recordOrphanKey(
    scope: MerchantScope,
    productId: string | null,
    key: string,
    kind: MediaKind = 'PRODUCT_IMAGE',
  ): Promise<void> {
    await this.recordOrphan(scope, productId, { key, widthPx: 0, heightPx: 0, byteSize: 0 }, kind);
  }

  /** Persists one orphaned object reference for the manual reconciliation runbook (G-7). */
  private async recordOrphan(
    scope: MerchantScope,
    productId: string | null,
    orphan: VariantMeta,
    kind: MediaKind = 'PRODUCT_IMAGE',
  ): Promise<void> {
    await this.runner.run(this.ctx(scope), async (tx) => {
      const row: NewMediaRow = {
        id: this.ids(),
        productId,
        kind,
        status: 'ORPHANED',
        driveFileKey: orphan.key,
        originalFilename: null,
        contentType: WEBP_CONTENT_TYPE,
        byteSize: orphan.byteSize,
        widthPx: orphan.widthPx > 0 ? orphan.widthPx : null,
        heightPx: orphan.heightPx > 0 ? orphan.heightPx : null,
        variants: null,
        uploadedBy: scope.userId,
      };
      await this.media.insert(tx, row);
    });
  }

  /**
   * D-9 fast path: refuse before any processing or storage when the product is already
   * PUBLISHED. The authoritative check repeats under a row lock inside the write
   * transaction (see lockProductStatus), which covers a concurrent publish.
   */
  private async assertProductEditable(scope: MerchantScope, productId: string): Promise<void> {
    const status = await this.runner.run(this.ctx(scope), (tx) =>
      this.media.productStatus(tx, productId),
    );
    if (status !== null) assertMediaChangeable(status);
  }

  async upload(
    scope: MerchantScope,
    productId: string,
    file: UploadedFile,
    key?: string,
  ): Promise<MutationResult<MediaView>> {
    assertUuidParam(productId);
    await this.assertProductEditable(scope, productId);
    const processed = await this.processBounded(file.bytes);
    const assetId = this.ids();
    const variants = this.keyedVariants(scope.tenantId, assetId, processed, this.ids());
    // Objects before metadata: an ACTIVE row never points at missing bytes. A partial
    // store failure is compensated inside storeVariants before STORAGE_FAILURE throws.
    await this.storeVariants(scope, productId, processed, variants);
    try {
      return await this.idempotent(
        scope,
        'media.upload',
        key,
        { productId, bytes: sha256(file.bytes) },
        async (tx) => {
          const status = await this.media.lockProductStatus(tx, productId);
          if (status === null) throw new MediaError('NOT_FOUND');
          assertMediaChangeable(status);
          await this.media.insert(tx, {
            id: assetId,
            productId,
            kind: 'PRODUCT_IMAGE',
            status: 'ACTIVE',
            driveFileKey: variants.original.key,
            originalFilename: assertOriginalFilename(file.originalFilename),
            contentType: WEBP_CONTENT_TYPE,
            byteSize: variants.original.byteSize,
            widthPx: processed.widthPx,
            heightPx: processed.heightPx,
            variants,
            uploadedBy: scope.userId,
          });
          const record = await this.media.findById(tx, assetId);
          return { status: 201, body: toView(record as MediaRecord), replayed: false };
        },
      );
    } catch (e) {
      // Metadata persistence failed after storage (section 10): compensate the objects;
      // anything that cannot be removed is preserved as an ORPHANED row.
      await this.compensate(scope, productId, Object.values(variants));
      throw e;
    }
  }

  /**
   * IP-7 B4: upload (or replace) the store logo. Same pipeline as product images
   * (sharp validation, three WebP variants, StorageProvider). Order: validate and process,
   * store the objects, then ONE database transaction that inserts the STORE_LOGO media row,
   * points store_branding.logo_media_id at it and removes the previous logo row. If the
   * transaction fails the new objects are compensated; the old logo stays current until
   * the transaction commits. The previous logo's external objects are deleted only after
   * the commit; a failed delete is kept as an ORPHANED row (DI-1: no cleanup job).
   * A tenant without a store_branding row cannot get a logo yet (BRANDING_REQUIRED).
   */
  async uploadLogo(
    scope: MerchantScope,
    file: UploadedFile,
    key?: string,
  ): Promise<MutationResult<MediaView>> {
    const payload = { bytes: sha256(file.bytes) };
    const replay = await this.replayOf<MediaView>(scope, 'media.logo.upload', key, payload);
    if (replay) return replay;
    const processed = await this.processBounded(file.bytes);
    const assetId = this.ids();
    const variants = this.keyedVariants(scope.tenantId, assetId, processed, this.ids());
    await this.storeVariants(scope, null, processed, variants, 'STORE_LOGO');
    let previousKeys: string[] = [];
    let result: MutationResult<MediaView>;
    try {
      result = await this.idempotent(scope, 'media.logo.upload', key, payload, async (tx) => {
        const pointer = await this.media.lockLogoPointer(tx);
        if (!pointer.branding) throw new MediaError('BRANDING_REQUIRED');
        await this.media.insert(tx, {
          id: assetId,
          productId: null,
          kind: 'STORE_LOGO',
          status: 'ACTIVE',
          driveFileKey: variants.original.key,
          // The client filename is never stored for logos and never used as a key.
          originalFilename: null,
          contentType: WEBP_CONTENT_TYPE,
          byteSize: variants.original.byteSize,
          widthPx: processed.widthPx,
          heightPx: processed.heightPx,
          variants,
          uploadedBy: scope.userId,
        });
        previousKeys = [...(await this.swapPointer(tx, pointer, assetId))];
        const record = await this.media.findById(tx, assetId);
        return { status: 201, body: toView(record as MediaRecord), replayed: false };
      });
    } catch (e) {
      await this.compensate(scope, null, Object.values(variants), 'STORE_LOGO');
      throw e;
    }
    if (result.replayed) {
      // An earlier request with this Idempotency-Key already did the work: the objects
      // stored for this duplicate are referenced by nothing, so remove them.
      await this.compensate(scope, null, Object.values(variants), 'STORE_LOGO');
      return result;
    }
    await this.deleteObjects(scope, previousKeys);
    return result;
  }

  /**
   * IP-7 B4: remove the store logo. The pointer is cleared and the STORE_LOGO row removed
   * in one transaction; external objects are deleted after the commit and a failed delete
   * is kept as an ORPHANED row (the pointer is never restored). Product media is never
   * touched (only the kind STORE_LOGO row the pointer names). No logo: 204, no change.
   */
  async removeLogo(scope: MerchantScope, key?: string): Promise<MutationResult<null>> {
    const replay = await this.replayOf<null>(scope, 'media.logo.delete', key, {});
    if (replay) return replay;
    let removed: string[] = [];
    const result = await this.idempotent(scope, 'media.logo.delete', key, {}, async (tx) => {
      const pointer = await this.media.lockLogoPointer(tx);
      if (pointer.mediaId === null) return { status: 204, body: null, replayed: false };
      removed = [...(await this.clearPointer(tx, pointer.mediaId))];
      return { status: 204, body: null, replayed: false };
    });
    if (!result.replayed) await this.deleteObjects(scope, removed);
    return result;
  }

  /**
   * DI-2: assign an existing logo inside the caller's transaction (the branding PATCH).
   * This is the branding module's entry into the same lifecycle as upload and removal: the
   * pointer is read under the row lock that serializes every logo mutation, the target is
   * validated as an ACTIVE STORE_LOGO this tenant can see (RLS makes another tenant's row
   * invisible, so it is rejected exactly like an unknown id), and the previous row is
   * deleted in the same transaction. An id that is already current is a no-op: nothing is
   * deleted and no object is re-uploaded or removed.
   */
  async assignLogoWithinTransaction(tx: TxHandle, mediaId: string): Promise<LogoAssignment> {
    const pointer = await this.media.lockLogoPointer(tx);
    if (!pointer.branding) return { assigned: false, removedStorageKeys: [] };
    if (pointer.mediaId === mediaId) return { assigned: true, removedStorageKeys: [] };
    const record = await this.media.findById(tx, mediaId);
    if (!record || record.kind !== 'STORE_LOGO' || record.status !== 'ACTIVE')
      return { assigned: false, removedStorageKeys: [] };
    return { assigned: true, removedStorageKeys: await this.swapPointer(tx, pointer, mediaId) };
  }

  /** DI-2: clear the logo inside the caller's transaction (the branding PATCH with null). */
  async removeLogoWithinTransaction(tx: TxHandle): Promise<readonly string[]> {
    const pointer = await this.media.lockLogoPointer(tx);
    if (pointer.mediaId === null) return [];
    return this.clearPointer(tx, pointer.mediaId);
  }

  /** DI-2: post-commit object cleanup for a logo the branding PATCH replaced or removed. */
  async deleteLogoObjects(scope: MerchantScope, keys: readonly string[]): Promise<void> {
    await this.deleteObjects(scope, keys);
  }

  /**
   * The one place that moves the logo pointer and deletes the row it used to name. Every
   * caller holds the pointer row lock from `lockLogoPointer`, so the row read here cannot be
   * replaced or removed by a concurrent logo mutation before this transaction commits.
   */
  private async swapPointer(
    tx: TxHandle,
    pointer: { branding: boolean; mediaId: string | null },
    newMediaId: string,
  ): Promise<readonly string[]> {
    if (!(await this.media.setLogoPointer(tx, newMediaId)))
      throw new MediaError('BRANDING_REQUIRED');
    if (pointer.mediaId === null || pointer.mediaId === newMediaId) return [];
    const previous = await this.media.findById(tx, pointer.mediaId);
    if (!previous || previous.kind !== 'STORE_LOGO') return [];
    const keys = keysOf(previous);
    await this.media.deleteById(tx, previous.id);
    return keys;
  }

  /** The one place that clears the logo pointer and deletes the row it named. */
  private async clearPointer(tx: TxHandle, currentMediaId: string): Promise<readonly string[]> {
    const record = await this.media.findById(tx, currentMediaId);
    await this.media.setLogoPointer(tx, null);
    if (!record || record.kind !== 'STORE_LOGO') return [];
    const keys = keysOf(record);
    await this.media.deleteById(tx, record.id);
    return keys;
  }

  /** Post-commit external cleanup for logos: a failed delete is preserved as ORPHANED. */
  private async deleteObjects(scope: MerchantScope, keys: readonly string[]): Promise<void> {
    for (const k of keys) {
      try {
        await this.storage.delete(k);
      } catch {
        await this.recordOrphanKey(scope, null, k, 'STORE_LOGO').catch(() => undefined);
      }
    }
  }

  async list(scope: MerchantScope, productId: string): Promise<MediaView[]> {
    assertUuidParam(productId);
    return this.runner.run(this.ctx(scope), async (tx) => {
      const status = await this.media.productStatus(tx, productId);
      if (status === null) throw new MediaError('NOT_FOUND');
      return (await this.media.listByProduct(tx, productId)).map(toView);
    });
  }

  async replace(
    scope: MerchantScope,
    productId: string,
    mediaId: string,
    file: UploadedFile,
  ): Promise<MediaView> {
    assertUuidParam(productId);
    assertUuidParam(mediaId);
    await this.assertProductEditable(scope, productId);
    const processed = await this.processBounded(file.bytes);
    const variants = this.keyedVariants(scope.tenantId, mediaId, processed, this.ids());
    let oldKeys: string[] = [];
    // Partial store failure: compensated inside storeVariants, new generation removed.
    await this.storeVariants(scope, productId, processed, variants);
    let view: MediaView;
    try {
      view = await this.runner.run(this.ctx(scope), async (tx) => {
        const status = await this.media.lockProductStatus(tx, productId);
        if (status === null) throw new MediaError('NOT_FOUND');
        assertMediaChangeable(status);
        const record = await this.media.findById(tx, mediaId);
        if (!record || record.productId !== productId || record.kind !== 'PRODUCT_IMAGE')
          throw new MediaError('NOT_FOUND');
        oldKeys = keysOf(record);
        const ok = await this.media.replaceObjects(tx, mediaId, {
          driveFileKey: variants.original.key,
          contentType: WEBP_CONTENT_TYPE,
          byteSize: variants.original.byteSize,
          widthPx: processed.widthPx,
          heightPx: processed.heightPx,
          variants,
        });
        if (!ok) throw new MediaError('NOT_FOUND');
        return toView((await this.media.findById(tx, mediaId)) as MediaRecord);
      });
    } catch (e) {
      // New objects stored but the swap failed: remove the new generation, keep the old.
      await this.compensate(scope, productId, Object.values(variants));
      throw e;
    }
    // G-4: old external objects are deleted only after the database commit. A failed
    // delete preserves the old reference in an ORPHANED row; the replacement stands.
    for (const oldKey of oldKeys) {
      try {
        await this.storage.delete(oldKey);
      } catch {
        await this.recordOrphan(scope, productId, {
          key: oldKey,
          widthPx: view.widthPx ?? 0,
          heightPx: view.heightPx ?? 0,
          byteSize: 0,
        }).catch(() => undefined);
      }
    }
    return view;
  }

  async deleteMedia(
    scope: MerchantScope,
    productId: string,
    mediaId: string,
    key?: string,
  ): Promise<MutationResult<null>> {
    assertUuidParam(productId);
    assertUuidParam(mediaId);
    let removed: string[] = [];
    const result = await this.idempotent(
      scope,
      'media.delete',
      key,
      { productId, mediaId },
      async (tx) => {
        const record = await this.media.findById(tx, mediaId);
        if (!record || record.productId !== productId || record.kind !== 'PRODUCT_IMAGE')
          throw new MediaError('NOT_FOUND');
        const productStatus = await this.media.productStatus(tx, productId);
        if (productStatus === null) throw new MediaError('NOT_FOUND');
        assertMediaDeletable(productStatus);
        removed = keysOf(record);
        const ok = await this.media.deleteById(tx, mediaId);
        if (!ok) throw new MediaError('NOT_FOUND');
        return { status: 204, body: null, replayed: false };
      },
    );
    if (!result.replayed) {
      // External cleanup after the commit (G-4). A failed delete keeps the object
      // reference in an ORPHANED row — metadata is never silently dropped (section 10).
      for (const oldKey of removed) {
        try {
          await this.storage.delete(oldKey);
        } catch {
          await this.recordOrphanKey(scope, productId, oldKey).catch(() => undefined);
        }
      }
    }
    return result;
  }

  /**
   * Authorized image serving (spec 7, 8.6.9): the read runs under the caller's own RLS
   * context, so the database itself decides visibility — GUEST/CUSTOMER see only ACTIVE
   * images of published products (media_public_read), a merchant member of the URL
   * tenant sees drafts. The tenant, the product and the row all come from the URL and
   * the verified token, never from request input.
   */
  async serve(
    scope: ServingScope,
    productId: string,
    mediaId: string,
    variant: ImageVariant,
  ): Promise<ServedImage> {
    assertUuidParam(productId);
    assertUuidParam(mediaId);
    const ctx: TenantContext =
      scope.role === 'MERCHANT'
        ? { role: 'MERCHANT', tenantId: scope.tenantId, userId: scope.userId }
        : scope.userId !== undefined
          ? { role: 'CUSTOMER', tenantId: scope.tenantId, userId: scope.userId }
          : { role: 'GUEST', tenantId: scope.tenantId };
    const found = await this.runner.run(ctx, async (tx) => {
      const record = await this.media.findById(tx, mediaId);
      if (!record || record.productId !== productId || record.kind !== 'PRODUCT_IMAGE') return null;
      assertMediaServable(record.status);
      const status = await this.media.productStatus(tx, productId);
      return { record, productStatus: status };
    });
    if (!found) throw new MediaError('NOT_FOUND');
    const meta =
      variant === 'original' ? found.record.variants?.original : found.record.variants?.[variant];
    const key = meta?.key ?? found.record.driveFileKey;
    if (!key) throw new MediaError('NOT_FOUND');
    const object = await this.storage.retrieve(key);
    if (!object) throw new MediaError('NOT_FOUND');
    return {
      bytes: object.bytes,
      contentType: object.contentType,
      visibility: found.productStatus === 'PUBLISHED' ? 'public' : 'private',
    };
  }
}

/** Every external object key a row points at (original plus derived variants). */
function keysOf(record: MediaRecord): string[] {
  const keys: string[] = [];
  if (record.variants) {
    for (const v of IMAGE_VARIANTS) {
      const k = record.variants[v]?.key;
      if (k) keys.push(k);
    }
  }
  if (record.driveFileKey && !keys.includes(record.driveFileKey)) keys.push(record.driveFileKey);
  return keys;
}

/** Internal control-flow marker: idempotency insert lost the unique race. */
class ConcurrentInsert extends Error {}
