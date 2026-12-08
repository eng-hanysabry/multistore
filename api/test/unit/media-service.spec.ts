import { MediaService, MerchantScope } from '../../src/modules/media/application/media-service';
import { ImageProcessor, ProcessedImage } from '../../src/modules/media/domain/image-processor';
import { MediaIdempotencyRepository } from '../../src/modules/media/domain/media-idempotency-repository';
import { MediaError } from '../../src/modules/media/domain/media-errors';
import {
  MediaRecord,
  MediaRepository,
  NewMediaRow,
} from '../../src/modules/media/domain/media-repository';
import {
  MediaStatus,
  VariantsJson,
  variantObjectKey,
} from '../../src/modules/media/domain/media-rules';
import { LocalStorageDouble } from '../../src/modules/media/infrastructure/local-storage-double';
import { TxHandle } from '../../src/common/tenancy/tenant-transaction-runner';

/**
 * Media use-case unit tests with fake persistence and a fake processor (5.3). The
 * storage provider is the real LocalStorageDouble so object bytes and compensation are
 * exercised for real; the double is configured to fail on demand for the section-10
 * partial-failure paths.
 */
const TENANT = '11111111-1111-4111-8111-111111111111';
const USER = '33333333-3333-4333-8333-333333333333';
const PRODUCT = '55555555-5555-4555-8555-555555555555';
const scope: MerchantScope = { tenantId: TENANT, userId: USER };

class FakeRepo implements MediaRepository {
  rows = new Map<string, MediaRecord>();
  productStatusValue: 'DRAFT' | 'PUBLISHED' | null = 'DRAFT';
  failInsert = false;
  /** IP-7 B4: the tenant's store_branding row (null = none) and its logo pointer. */
  branding: { logoMediaId: string | null } | null = { logoMediaId: null };

  async insert(_tx: TxHandle, row: NewMediaRow): Promise<void> {
    if (this.failInsert) throw new Error('db down');
    this.rows.set(row.id, {
      ...row,
      tenantId: TENANT,
      createdAt: '2026-11-27T00:00:00Z',
      updatedAt: '2026-11-27T00:00:00Z',
    });
  }
  async findById(_tx: TxHandle, id: string): Promise<MediaRecord | null> {
    return this.rows.get(id) ?? null;
  }
  async listByProduct(_tx: TxHandle, productId: string): Promise<MediaRecord[]> {
    return [...this.rows.values()].filter((r) => r.productId === productId);
  }
  async replaceObjects(
    _tx: TxHandle,
    id: string,
    next: {
      driveFileKey: string;
      contentType: string;
      byteSize: number;
      widthPx: number;
      heightPx: number;
      variants: VariantsJson;
    },
  ): Promise<boolean> {
    const row = this.rows.get(id);
    if (!row) return false;
    this.rows.set(id, {
      ...row,
      driveFileKey: next.driveFileKey,
      contentType: next.contentType,
      byteSize: next.byteSize,
      widthPx: next.widthPx,
      heightPx: next.heightPx,
      variants: next.variants,
      status: 'ACTIVE',
    });
    return true;
  }
  async setStatus(_tx: TxHandle, id: string, status: MediaStatus): Promise<boolean> {
    const row = this.rows.get(id);
    if (!row) return false;
    this.rows.set(id, { ...row, status });
    return true;
  }
  async deleteById(_tx: TxHandle, id: string): Promise<boolean> {
    return this.rows.delete(id);
  }
  /** How many times the locked pointer read was used (M7-R-01/R-02, DI-2: mutations lock). */
  lockedLogoPointerReads = 0;
  async lockLogoPointer(): Promise<{ branding: boolean; mediaId: string | null }> {
    this.lockedLogoPointerReads += 1;
    return this.branding
      ? { branding: true, mediaId: this.branding.logoMediaId }
      : { branding: false, mediaId: null };
  }
  async setLogoPointer(_tx: TxHandle, mediaId: string | null): Promise<boolean> {
    if (!this.branding) return false;
    this.branding.logoMediaId = mediaId;
    return true;
  }
  async productStatus(): Promise<'DRAFT' | 'PUBLISHED' | null> {
    return this.productStatusValue;
  }

  /** When set, the locked read sees a status the fast-path read did not (a concurrent publish). */
  lockedStatusValue: 'DRAFT' | 'PUBLISHED' | null | undefined = undefined;
  async lockProductStatus(): Promise<'DRAFT' | 'PUBLISHED' | null> {
    return this.lockedStatusValue === undefined ? this.productStatusValue : this.lockedStatusValue;
  }
}

class FakeIdempotency implements MediaIdempotencyRepository {
  records = new Map<
    string,
    { requestHash: string; responseStatus: number; responseBody: unknown }
  >();
  async find(
    _tx: TxHandle,
    action: string,
    key: string,
  ): Promise<{ requestHash: string; responseStatus: number; responseBody: unknown } | null> {
    return this.records.get(`${action}:${key}`) ?? null;
  }
  async insert(
    _tx: TxHandle,
    row: {
      action?: string;
      key: string;
      requestHash: string;
      responseStatus: number;
      responseBody: unknown;
    },
  ): Promise<boolean> {
    const k = `${(row as { action?: string }).action ?? 'media.upload'}:${row.key}`;
    if (this.records.has(k)) return false;
    this.records.set(k, {
      requestHash: row.requestHash,
      responseStatus: row.responseStatus,
      responseBody: row.responseBody,
    });
    return true;
  }
}

class FailingStorage extends LocalStorageDouble {
  failOnStoreKeys: string[] = [];
  failOnDeleteKeys: string[] = [];
  storeCount = 0;
  override async store(input: { key: string; bytes: Uint8Array; contentType: string }) {
    this.storeCount += 1;
    if (this.failOnStoreKeys.some((k) => input.key.includes(k))) throw new Error('store failed');
    return super.store(input);
  }
  override async delete(key: string): Promise<boolean> {
    if (this.failOnDeleteKeys.some((k) => key.includes(k))) throw new Error('delete failed');
    return super.delete(key);
  }
  keys(): string[] {
    return [...(this as unknown as { objects: Map<string, unknown> }).objects.keys()];
  }
}

const processedImage = (bytes = 1000): ProcessedImage => ({
  widthPx: 800,
  heightPx: 600,
  variants: {
    original: {
      key: '',
      widthPx: 800,
      heightPx: 600,
      byteSize: bytes,
      bytes: new Uint8Array(bytes).fill(1),
    },
    thumb: {
      key: '',
      widthPx: 256,
      heightPx: 192,
      byteSize: 100,
      bytes: new Uint8Array(100).fill(2),
    },
    display: {
      key: '',
      widthPx: 800,
      heightPx: 600,
      byteSize: 300,
      bytes: new Uint8Array(300).fill(3),
    },
  },
});

class FakeProcessor implements ImageProcessor {
  next: ProcessedImage = processedImage();
  calls = 0;
  async process(): Promise<ProcessedImage> {
    this.calls += 1;
    return this.next;
  }
}

const runner = {
  run: <T>(_ctx: unknown, work: (tx: TxHandle) => Promise<T>): Promise<T> => work({}),
};

let seq = 0;
const ids = (): string => `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;

const setup = () => {
  const repo = new FakeRepo();
  const idem = new FakeIdempotency();
  const storage = new FailingStorage();
  const processor = new FakeProcessor();
  const service = new MediaService(runner, repo, idem, storage, processor, ids);
  return { repo, idem, storage, processor, service };
};

const file = { bytes: new Uint8Array([9, 9, 9]), originalFilename: 'photo.png' };

describe('MediaService upload', () => {
  it('stores all three variants with server-generated keys and activates the row', async () => {
    const { service, repo, storage } = setup();
    const result = await service.upload(scope, PRODUCT, file);
    expect(result.status).toBe(201);
    const row = [...repo.rows.values()][0] as MediaRecord;
    expect(row.status).toBe('ACTIVE');
    expect(row.kind).toBe('PRODUCT_IMAGE');
    expect(row.contentType).toBe('image/webp');
    expect(row.widthPx).toBe(800);
    const keys = [row.variants?.original.key, row.variants?.thumb.key, row.variants?.display.key];
    for (const k of keys) {
      expect(k).toMatch(
        new RegExp(`^media/${TENANT}/${row.id}/(original|thumb|display)/[0-9a-f-]{36}$`),
      );
      expect(k).not.toContain('photo.png');
    }
    expect(row.driveFileKey).toBe(row.variants?.original.key);
    // exact bytes retrievable per variant (contract-level check through the double)
    expect((await storage.retrieve(keys[0] as string))?.bytes).toEqual(
      new Uint8Array(1000).fill(1),
    );
    expect((await storage.retrieve(keys[1] as string))?.bytes).toEqual(new Uint8Array(100).fill(2));
    expect((await storage.retrieve(keys[2] as string))?.bytes).toEqual(new Uint8Array(300).fill(3));
    // the API view never carries a key
    expect(JSON.stringify(result.body)).not.toContain('media/');
  });

  it('rejects a product that does not exist with NOT_FOUND and stores nothing extra', async () => {
    const { service, repo, storage } = setup();
    repo.productStatusValue = null;
    await expect(service.upload(scope, PRODUCT, file)).rejects.toMatchObject({ code: 'NOT_FOUND' });
    expect([...repo.rows.values()].filter((r) => r.status === 'ACTIVE')).toHaveLength(0);
    // metadata failure compensation removed the stored objects
    expect(storage.keys()).toHaveLength(0);
  });

  it('partial variant storage failure: compensates stored objects, no ACTIVE row', async () => {
    const { service, repo, storage } = setup();
    storage.failOnStoreKeys = ['/display/'];
    await expect(service.upload(scope, PRODUCT, file)).rejects.toMatchObject({
      code: 'STORAGE_FAILURE',
    });
    expect([...repo.rows.values()].filter((r) => r.status === 'ACTIVE')).toHaveLength(0);
    expect(storage.keys()).toHaveLength(0); // original+thumb compensated
  });

  it('failed cleanup preserves the object reference in an ORPHANED row', async () => {
    const { service, repo, storage } = setup();
    storage.failOnStoreKeys = ['/display/'];
    storage.failOnDeleteKeys = ['/thumb/']; // compensation delete of thumb fails
    await expect(service.upload(scope, PRODUCT, file)).rejects.toMatchObject({
      code: 'STORAGE_FAILURE',
    });
    const orphans = [...repo.rows.values()].filter((r) => r.status === 'ORPHANED');
    expect(orphans).toHaveLength(1);
    expect(orphans[0]?.driveFileKey).toContain('/thumb/');
    expect(storage.keys()).toEqual([orphans[0]?.driveFileKey]); // object still exists
  });

  it('metadata persistence failure after storage: objects compensated, error propagated', async () => {
    const { service, repo, storage } = setup();
    repo.failInsert = true;
    await expect(service.upload(scope, PRODUCT, file)).rejects.toThrow('db down');
    expect(storage.keys()).toHaveLength(0);
    expect(repo.rows.size).toBe(0);
  });

  it('idempotency: replay returns the stored first result; a different payload conflicts', async () => {
    const { service } = setup();
    const first = await service.upload(scope, PRODUCT, file, 'k1');
    const replay = await service.upload(scope, PRODUCT, file, 'k1');
    expect(replay.replayed).toBe(true);
    expect(replay.body.id).toBe(first.body.id);
    await expect(
      service.upload(scope, PRODUCT, { bytes: new Uint8Array([1]) }, 'k1'),
    ).rejects.toMatchObject({ code: 'IDEMPOTENCY_CONFLICT' });
  });
});

describe('MediaService replace', () => {
  it('swaps to new keys and deletes old objects only after the commit', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const id = up.body.id;
    const oldKeys = [...storage.keys()];
    const view = await service.replace(scope, PRODUCT, id, { bytes: new Uint8Array([7]) });
    const row = [...repo.rows.values()].find((r) => r.id === id) as MediaRecord;
    const newKeys = [
      row.variants?.original.key,
      row.variants?.thumb.key,
      row.variants?.display.key,
    ];
    for (const nk of newKeys) expect(oldKeys).not.toContain(nk);
    for (const ok of oldKeys) expect(await storage.retrieve(ok)).toBeNull();
    for (const nk of newKeys) expect(await storage.retrieve(nk as string)).not.toBeNull();
    expect(view.status).toBe('ACTIVE');
  });

  it('IP-7 D-9: replace on a published product is refused and touches nothing', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const keysBefore = storage.keys().sort();
    const rowBefore = JSON.stringify(repo.rows.get(up.body.id));
    repo.productStatusValue = 'PUBLISHED';
    await expect(
      service.replace(scope, PRODUCT, up.body.id, { bytes: new Uint8Array([7]) }),
    ).rejects.toMatchObject({ code: 'MEDIA_ON_PUBLISHED_PRODUCT' });
    expect(storage.keys().sort()).toEqual(keysBefore);
    expect(JSON.stringify(repo.rows.get(up.body.id))).toBe(rowBefore);
  });

  it('IP-7 D-9: upload on a published product is refused before any storage or row', async () => {
    const { service, repo, storage } = setup();
    repo.productStatusValue = 'PUBLISHED';
    await expect(service.upload(scope, PRODUCT, file)).rejects.toMatchObject({
      code: 'MEDIA_ON_PUBLISHED_PRODUCT',
    });
    expect(storage.keys()).toHaveLength(0);
    expect(repo.rows.size).toBe(0);
  });

  it('IP-7 D-9 race: a product published after the fast check is refused under the lock and compensated (upload)', async () => {
    const { service, repo, storage } = setup();
    repo.lockedStatusValue = 'PUBLISHED'; // fast-path read said DRAFT
    await expect(service.upload(scope, PRODUCT, file)).rejects.toMatchObject({
      code: 'MEDIA_ON_PUBLISHED_PRODUCT',
    });
    expect(storage.keys()).toHaveLength(0);
    expect(repo.rows.size).toBe(0);
  });

  it('IP-7 D-9 race: a product published after the fast check is refused under the lock and compensated (replace)', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const keysBefore = storage.keys().sort();
    const rowBefore = JSON.stringify(repo.rows.get(up.body.id));
    repo.lockedStatusValue = 'PUBLISHED';
    await expect(
      service.replace(scope, PRODUCT, up.body.id, { bytes: new Uint8Array([7]) }),
    ).rejects.toMatchObject({ code: 'MEDIA_ON_PUBLISHED_PRODUCT' });
    expect(storage.keys().sort()).toEqual(keysBefore);
    expect(JSON.stringify(repo.rows.get(up.body.id))).toBe(rowBefore);
  });

  it('a failed old-object delete keeps the old key in an ORPHANED row', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const oldOriginal = (await storage.keys()).find((k) => k.includes('/original/')) as string;
    storage.failOnDeleteKeys = [oldOriginal];
    await service.replace(scope, PRODUCT, up.body.id, { bytes: new Uint8Array([7]) });
    const orphans = [...repo.rows.values()].filter((r) => r.status === 'ORPHANED');
    expect(orphans).toHaveLength(1);
    expect(orphans[0]?.driveFileKey).toBe(oldOriginal);
    expect(await storage.retrieve(oldOriginal)).not.toBeNull(); // object preserved
  });

  it('replaces nothing when the media belongs to another product', async () => {
    const { service } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    await expect(
      service.replace(scope, '66666666-6666-4666-8666-666666666666', up.body.id, file),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});

describe('MediaService delete', () => {
  it('deletes the row and the external objects for a DRAFT product', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const result = await service.deleteMedia(scope, PRODUCT, up.body.id);
    expect(result.status).toBe(204);
    expect(repo.rows.has(up.body.id)).toBe(false);
    expect(storage.keys()).toHaveLength(0);
  });

  it('repeated deletion is a clean NOT_FOUND', async () => {
    const { service } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    await service.deleteMedia(scope, PRODUCT, up.body.id);
    await expect(service.deleteMedia(scope, PRODUCT, up.body.id)).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
  });

  it('a published product image cannot be deleted: unpublish first', async () => {
    const { service, repo } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    repo.productStatusValue = 'PUBLISHED';
    await expect(service.deleteMedia(scope, PRODUCT, up.body.id)).rejects.toMatchObject({
      code: 'MEDIA_ON_PUBLISHED_PRODUCT',
    });
    expect(repo.rows.has(up.body.id)).toBe(true);
  });

  it('failed external delete keeps the object reference in an ORPHANED row', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const thumbKey = storage.keys().find((k) => k.includes('/thumb/')) as string;
    storage.failOnDeleteKeys = [thumbKey];
    await service.deleteMedia(scope, PRODUCT, up.body.id);
    expect(repo.rows.has(up.body.id)).toBe(false); // metadata delete stands
    const orphans = [...repo.rows.values()].filter((r) => r.status === 'ORPHANED');
    expect(orphans).toHaveLength(1);
    expect(orphans[0]?.driveFileKey).toBe(thumbKey);
    expect(await storage.retrieve(thumbKey)).not.toBeNull();
  });
});

describe('MediaService serve', () => {
  it('serves exact variant bytes; guests get public visibility only when published', async () => {
    const { service, repo } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    const draft = await service.serve({ tenantId: TENANT }, PRODUCT, up.body.id, 'thumb');
    expect(draft.visibility).toBe('private'); // product DRAFT: RLS would hide it; service still private
    void draft;
    repo.productStatusValue = 'PUBLISHED';
    const pub = await service.serve({ tenantId: TENANT }, PRODUCT, up.body.id, 'thumb');
    expect(pub.visibility).toBe('public');
    expect(pub.bytes).toEqual(new Uint8Array(100).fill(2));
    expect(pub.contentType).toBe('image/webp');
    const disp = await service.serve({ tenantId: TENANT }, PRODUCT, up.body.id, 'display');
    expect(disp.bytes).toEqual(new Uint8Array(300).fill(3));
  });

  it('never serves non-ACTIVE rows and never a missing object', async () => {
    const { service, repo, storage } = setup();
    const up = await service.upload(scope, PRODUCT, file);
    await repo.setStatus({}, up.body.id, 'ORPHANED');
    await expect(
      service.serve({ tenantId: TENANT }, PRODUCT, up.body.id, 'display'),
    ).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
    await repo.setStatus({}, up.body.id, 'ACTIVE');
    for (const k of storage.keys()) await storage.delete(k);
    await expect(
      service.serve({ tenantId: TENANT }, PRODUCT, up.body.id, 'display'),
    ).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
  });

  it('key convention: variantObjectKey rejects non-UUID parts', () => {
    expect(() => variantObjectKey('x', PRODUCT, 'thumb', PRODUCT)).toThrow(MediaError);
  });
});

describe('IP-7 B4: store logo upload, replace and delete', () => {
  const logoRows = (repo: FakeRepo): MediaRecord[] =>
    [...repo.rows.values()].filter((r) => r.kind === 'STORE_LOGO' && r.status === 'ACTIVE');

  it('upload creates one ACTIVE STORE_LOGO row for the tenant and points branding at it', async () => {
    const { service, repo, storage } = setup();
    const res = await service.uploadLogo(scope, file);
    expect(res.status).toBe(201);
    const row = logoRows(repo)[0] as MediaRecord;
    expect(row.productId).toBeNull();
    expect(row.tenantId).toBe(TENANT);
    expect(row.contentType).toBe('image/webp');
    expect(row.originalFilename).toBeNull(); // the client filename is never kept for logos
    expect(repo.branding?.logoMediaId).toBe(row.id);
    for (const v of [row.variants?.original, row.variants?.thumb, row.variants?.display]) {
      expect(v?.key).toMatch(
        new RegExp(`^media/${TENANT}/${row.id}/(original|thumb|display)/[0-9a-f-]{36}$`),
      );
    }
    expect(storage.keys()).toHaveLength(3);
    expect(JSON.stringify(res.body)).not.toMatch(/media\//); // no storage key in the view
  });

  it('upload without a branding row is refused and leaves no objects behind', async () => {
    const { service, repo, storage } = setup();
    repo.branding = null;
    await expect(service.uploadLogo(scope, file)).rejects.toMatchObject({
      code: 'BRANDING_REQUIRED',
    });
    expect(logoRows(repo)).toHaveLength(0);
    expect(storage.keys()).toHaveLength(0);
  });

  it('a storage failure leaves no pointer, no row and no objects', async () => {
    const { service, repo, storage } = setup();
    storage.failOnStoreKeys = ['/display/'];
    await expect(service.uploadLogo(scope, file)).rejects.toMatchObject({
      code: 'STORAGE_FAILURE',
    });
    expect(repo.branding?.logoMediaId).toBeNull();
    expect(logoRows(repo)).toHaveLength(0);
    expect(storage.keys()).toHaveLength(0);
  });

  it('a database failure after storage compensates the new objects and keeps the old logo', async () => {
    const { service, repo, storage } = setup();
    const first = await service.uploadLogo(scope, file);
    const oldKeys = storage.keys();
    repo.failInsert = true;
    await expect(service.uploadLogo(scope, file)).rejects.toThrow('db down');
    repo.failInsert = false;
    expect(repo.branding?.logoMediaId).toBe(first.body.id); // old pointer intact
    expect(storage.keys().sort()).toEqual(oldKeys.sort()); // only the old objects remain
  });

  it('replace points at the new logo, drops the old row and deletes old objects after commit', async () => {
    const { service, repo, storage } = setup();
    const first = await service.uploadLogo(scope, file);
    const oldKeys = storage.keys();
    const second = await service.uploadLogo(scope, file);
    expect(repo.branding?.logoMediaId).toBe(second.body.id);
    expect(repo.rows.has(first.body.id)).toBe(false);
    expect(logoRows(repo)).toHaveLength(1);
    for (const k of oldKeys) expect(storage.keys()).not.toContain(k);
    expect(storage.keys()).toHaveLength(3);
  });

  it('replace keeps the new logo when the old object cannot be deleted (ORPHANED row kept)', async () => {
    const { service, repo, storage } = setup();
    await service.uploadLogo(scope, file);
    const oldThumb = storage.keys().find((k) => k.includes('/thumb/')) as string;
    storage.failOnDeleteKeys = [oldThumb];
    const second = await service.uploadLogo(scope, file);
    expect(repo.branding?.logoMediaId).toBe(second.body.id);
    const orphans = [...repo.rows.values()].filter((r) => r.status === 'ORPHANED');
    expect(orphans).toHaveLength(1);
    expect(orphans[0]?.kind).toBe('STORE_LOGO');
    expect(orphans[0]?.productId).toBeNull();
    expect(orphans[0]?.driveFileKey).toBe(oldThumb);
  });

  it('the same Idempotency-Key replays the first result and creates no second logo', async () => {
    const { service, repo, storage } = setup();
    const a = await service.uploadLogo(scope, file, 'k-1');
    const b = await service.uploadLogo(scope, file, 'k-1');
    expect(b.replayed).toBe(true);
    expect(b.body.id).toBe(a.body.id);
    expect(logoRows(repo)).toHaveLength(1);
    expect(storage.keys()).toHaveLength(3); // the duplicate's objects were removed
  });

  it('the same Idempotency-Key with different bytes is a conflict', async () => {
    const { service } = setup();
    await service.uploadLogo(scope, file, 'k-2');
    await expect(
      service.uploadLogo(scope, { bytes: new Uint8Array([1, 2, 3, 4]) }, 'k-2'),
    ).rejects.toMatchObject({ code: 'IDEMPOTENCY_CONFLICT' });
  });

  it('delete clears the pointer, removes the row and the objects, and spares product media', async () => {
    const { service, repo, storage } = setup();
    const img = await service.upload(scope, PRODUCT, file);
    await service.uploadLogo(scope, file);
    const res = await service.removeLogo(scope);
    expect(res.status).toBe(204);
    expect(repo.branding?.logoMediaId).toBeNull();
    expect(logoRows(repo)).toHaveLength(0);
    expect(repo.rows.has(img.body.id)).toBe(true); // product image untouched
    expect(storage.keys()).toHaveLength(3); // only the product image's objects remain
  });

  it('delete with no logo (or no branding row) is a safe no-op', async () => {
    const { service, repo } = setup();
    expect((await service.removeLogo(scope)).status).toBe(204);
    repo.branding = null;
    expect((await service.removeLogo(scope)).status).toBe(204);
  });

  it('delete keeps the pointer cleared when external cleanup fails and records an ORPHANED row', async () => {
    const { service, repo, storage } = setup();
    await service.uploadLogo(scope, file);
    const key = storage.keys().find((k) => k.includes('/display/')) as string;
    storage.failOnDeleteKeys = [key];
    await service.removeLogo(scope);
    expect(repo.branding?.logoMediaId).toBeNull();
    const orphans = [...repo.rows.values()].filter((r) => r.status === 'ORPHANED');
    expect(orphans.map((o) => o.driveFileKey)).toEqual([key]);
    expect(orphans[0]?.kind).toBe('STORE_LOGO');
  });

  it('delete is idempotent with an Idempotency-Key', async () => {
    const { service } = setup();
    await service.uploadLogo(scope, file);
    const a = await service.removeLogo(scope, 'd-1');
    const b = await service.removeLogo(scope, 'd-1');
    expect(a.replayed).toBe(false);
    expect(b.replayed).toBe(true);
  });

  it('both logo mutations read the pointer under the lock (M7-R-01/R-02, DI-2)', async () => {
    const { service, repo } = setup();
    await service.uploadLogo(scope, file);
    await service.removeLogo(scope);
    // The unlocked pointer read no longer exists on the port; every mutation takes the lock.
    expect(repo.lockedLogoPointerReads).toBe(2);
  });

  it('a replay is answered before image processing and before any storage write (M7-R-06)', async () => {
    const { service, processor, storage } = setup();
    const first = await service.uploadLogo(scope, file, 'r-1');
    const keysAfterFirst = storage.keys().length;
    const storesAfterFirst = storage.storeCount;
    const b = await service.uploadLogo(scope, file, 'r-1');
    expect(b.replayed).toBe(true);
    expect(b.body).toEqual(first.body);
    expect(processor.calls).toBe(1); // no second sharp pass
    expect(storage.storeCount).toBe(storesAfterFirst); // no second storage write
    expect(storage.keys()).toHaveLength(keysAfterFirst);
  });

  it('a replay still answers 201 when storage would now fail (M7-R-06)', async () => {
    const { service, storage } = setup();
    const first = await service.uploadLogo(scope, file, 'r-2');
    storage.failOnStoreKeys = ['/original/'];
    const b = await service.uploadLogo(scope, file, 'r-2');
    expect(b.replayed).toBe(true);
    expect(b.status).toBe(201);
    expect(b.body).toEqual(first.body);
  });

  it('a replay does not depend on the logo still being removable (delete replays its own result)', async () => {
    const { service } = setup();
    await service.uploadLogo(scope, file);
    const a = await service.removeLogo(scope, 'r-3');
    await service.uploadLogo(scope, file); // a newer logo now exists
    const b = await service.removeLogo(scope, 'r-3');
    expect(a.status).toBe(204);
    expect(b.replayed).toBe(true); // the retry replays, it does not remove the newer logo
  });
});

describe('DI-2: the logo operations the branding PATCH runs inside its own transaction', () => {
  const logoRows = (repo: FakeRepo): MediaRecord[] =>
    [...repo.rows.values()].filter((r) => r.kind === 'STORE_LOGO' && r.status === 'ACTIVE');

  const insertLogoRow = async (
    repo: FakeRepo,
    id: string,
    status: MediaStatus = 'ACTIVE',
  ): Promise<void> => {
    const variants = {
      original: { key: `media/${TENANT}/${id}/original/g`, widthPx: 10, heightPx: 10, byteSize: 1 },
      thumb: { key: `media/${TENANT}/${id}/thumb/g`, widthPx: 5, heightPx: 5, byteSize: 1 },
      display: { key: `media/${TENANT}/${id}/display/g`, widthPx: 10, heightPx: 10, byteSize: 1 },
    };
    await repo.insert({} as TxHandle, {
      id,
      productId: null,
      kind: 'STORE_LOGO',
      status,
      driveFileKey: variants.original.key,
      originalFilename: null,
      contentType: 'image/webp',
      byteSize: 1,
      widthPx: 10,
      heightPx: 10,
      variants,
      uploadedBy: USER,
    });
  };

  const OTHER_LOGO = '77777777-7777-4777-8777-777777777777';
  const UNKNOWN_LOGO = '99999999-9999-4999-8999-999999999999';

  it('assigning an ACTIVE logo of this tenant moves the pointer and returns the replaced objects', async () => {
    const { service, repo, storage } = setup();
    await service.uploadLogo(scope, file);
    await insertLogoRow(repo, OTHER_LOGO);
    const outcome = await service.assignLogoWithinTransaction({} as TxHandle, OTHER_LOGO);
    expect(outcome.assigned).toBe(true);
    expect(repo.branding?.logoMediaId).toBe(OTHER_LOGO);
    expect(logoRows(repo).map((r) => r.id)).toEqual([OTHER_LOGO]); // the previous row is gone
    expect(outcome.removedStorageKeys).toHaveLength(3);
    // Nothing leaves storage before the caller commits; the cleanup is the post-commit step.
    expect(storage.keys()).toHaveLength(3);
    await service.deleteLogoObjects(scope, outcome.removedStorageKeys);
    expect(storage.keys()).toHaveLength(0);
  });

  it('refuses an unknown, wrong-kind or inactive id and leaves the pointer and rows alone', async () => {
    const { service, repo } = setup();
    const first = await service.uploadLogo(scope, file);
    const inactive = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    await insertLogoRow(repo, inactive, 'FAILED');
    for (const id of [UNKNOWN_LOGO, inactive]) {
      expect(await service.assignLogoWithinTransaction({} as TxHandle, id)).toEqual({
        assigned: false,
        removedStorageKeys: [],
      });
    }
    expect(repo.branding?.logoMediaId).toBe(first.body.id);
    expect(logoRows(repo).map((r) => r.id)).toEqual([first.body.id]);
  });

  it('a product image id is not assignable as a logo', async () => {
    const { service, repo } = setup();
    await service.uploadLogo(scope, file);
    const product = await service.upload(scope, PRODUCT, file);
    expect(await service.assignLogoWithinTransaction({} as TxHandle, product.body.id)).toEqual({
      assigned: false,
      removedStorageKeys: [],
    });
    expect(logoRows(repo)).toHaveLength(1);
  });

  it('assigning the id that is already current is a no-op: nothing deleted, no duplicate work', async () => {
    const { service, repo, storage } = setup();
    const first = await service.uploadLogo(scope, file);
    const outcome = await service.assignLogoWithinTransaction({} as TxHandle, first.body.id);
    expect(outcome).toEqual({ assigned: true, removedStorageKeys: [] });
    expect(repo.branding?.logoMediaId).toBe(first.body.id);
    expect(logoRows(repo)).toHaveLength(1);
    expect(storage.keys()).toHaveLength(3);
  });

  it('a tenant with no branding row cannot be assigned a logo', async () => {
    const { service, repo } = setup();
    repo.branding = null;
    expect(await service.assignLogoWithinTransaction({} as TxHandle, UNKNOWN_LOGO)).toEqual({
      assigned: false,
      removedStorageKeys: [],
    });
  });

  it('removing inside the transaction clears the pointer and returns the objects for post-commit cleanup', async () => {
    const { service, repo, storage } = setup();
    await service.uploadLogo(scope, file);
    const keys = await service.removeLogoWithinTransaction({} as TxHandle);
    expect(keys).toHaveLength(3);
    expect(repo.branding?.logoMediaId).toBeNull();
    expect(logoRows(repo)).toHaveLength(0);
    expect(storage.keys()).toHaveLength(3); // nothing deleted before the caller commits
    await service.deleteLogoObjects(scope, keys);
    expect(storage.keys()).toHaveLength(0);
  });

  it('removing with no logo returns nothing and changes nothing', async () => {
    const { service, repo } = setup();
    expect(await service.removeLogoWithinTransaction({} as TxHandle)).toEqual([]);
    expect(repo.branding?.logoMediaId).toBeNull();
  });
});
