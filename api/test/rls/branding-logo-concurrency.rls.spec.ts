import { PrismaClient } from '@prisma/client';
import { PrismaTenantTransactionRunner } from '../../src/infrastructure/prisma/tenant-transaction-runner';
import {
  BrandingService,
  MerchantScope,
} from '../../src/modules/branding/application/branding-service';
import { PrismaBrandingRepository } from '../../src/modules/branding/infrastructure/prisma-branding-repository';
import { BrandingError } from '../../src/modules/branding/domain/branding-errors';
import { MediaService } from '../../src/modules/media/application/media-service';
import {
  RetrievedObject,
  StorageProvider,
  StoreObjectInput,
  StoredObject,
} from '../../src/modules/media/domain/storage-provider';
import { StorageError } from '../../src/modules/media/domain/storage-errors';
import { PrismaMediaRepository } from '../../src/modules/media/infrastructure/prisma-media-repository';
import { PrismaMediaIdempotencyRepository } from '../../src/modules/media/infrastructure/prisma-media-idempotency-repository';
import { SharpImageProcessor } from '../../src/modules/media/infrastructure/sharp-image-processor';
import sharp from 'sharp';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * DI-2 under real PostgreSQL with RLS on: the branding PATCH is a logo mutation like
 * upload and removal, so the three interleavings the debt record called static findings are
 * executed here.
 *
 * 1. branding update + upload
 * 2. branding update + remove
 * 3. branding update + branding update
 *
 * Every scenario drives two independent Prisma clients, each with its own connection, through
 * the real BrandingService, MediaService, repositories, RLS transaction runner and sharp
 * processor. Only object storage is a controllable in-memory double, which records every
 * store and delete and can block or fail on demand.
 *
 * Synchronisation is deterministic and never a sleep-based guess: a deferred gate inside the
 * storage double holds one request inside its storage phase, a third connection holds the
 * store_branding row lock to queue the write transactions in a chosen order, and the suite
 * waits until PostgreSQL actually reports the blocked sessions (`wait_event_type = 'Lock'`)
 * before releasing the lock.
 */

const TENANT_A = seedId(9110);
const TENANT_B = seedId(9111);
const USER_A = seedId(9112);
const USER_B = seedId(9113);

class ControlledStorage implements StorageProvider {
  objects = new Map<string, { bytes: Uint8Array; contentType: string }>();
  storeCalls: string[] = [];
  deleteCalls: string[] = [];
  failStore = false;
  failDeleteKeys: string[] = [];
  gate: (() => Promise<void>) | null = null;

  async store(input: StoreObjectInput): Promise<StoredObject> {
    this.storeCalls.push(input.key);
    if (this.gate) await this.gate();
    if (this.failStore) throw new StorageError('PROVIDER_FAILURE', 'server_error');
    this.objects.set(input.key, {
      bytes: new Uint8Array(input.bytes),
      contentType: input.contentType,
    });
    return { key: input.key, contentType: input.contentType, byteSize: input.bytes.byteLength };
  }

  async retrieve(key: string): Promise<RetrievedObject | null> {
    const hit = this.objects.get(key);
    if (!hit) return null;
    return {
      key,
      contentType: hit.contentType,
      byteSize: hit.bytes.byteLength,
      bytes: new Uint8Array(hit.bytes),
    };
  }

  async delete(key: string): Promise<boolean> {
    this.deleteCalls.push(key);
    if (this.failDeleteKeys.some((k) => key.includes(k)))
      throw new StorageError('PROVIDER_FAILURE', 'server_error');
    return this.objects.delete(key);
  }

  reset(): void {
    this.objects.clear();
    this.storeCalls = [];
    this.deleteCalls = [];
    this.failStore = false;
    this.failDeleteKeys = [];
    this.gate = null;
  }
}

const su = async <T>(fn: (c: ReturnType<typeof superClient>) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const png = (w: number, h: number, r = 10): Promise<Buffer> =>
  sharp({ create: { width: w, height: h, channels: 3, background: { r, g: 90, b: 160 } } })
    .png()
    .toBuffer();

/** A gate the test opens explicitly, to hold one request inside its storage phase. */
const manualGate = (): { gate: () => Promise<void>; open: () => void } => {
  let open: () => void = () => undefined;
  const promise = new Promise<void>((res) => {
    open = res;
  });
  return { gate: () => promise, open: () => open() };
};

/**
 * Waits until PostgreSQL reports at least `count` sessions blocked on a lock, so the next step
 * never races the setup: the requests are provably queued behind the held row lock.
 */
const waitForLockWaiters = async (count: number): Promise<void> => {
  for (let i = 0; i < 400; i += 1) {
    const n = (
      await su(async (c) =>
        c.query(
          "SELECT count(*)::int AS n FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'",
        ),
      )
    ).rows[0] as { n: number };
    if (n.n >= count) return;
    await new Promise((r) => setTimeout(r, 25));
  }
  throw new Error(`timed out waiting for ${count} blocked sessions`);
};

/** Holds the tenant's store_branding row so the next write transactions queue behind it. */
const holdBrandingRow = async (): Promise<() => Promise<void>> => {
  const c = superClient();
  await c.connect();
  await c.query('BEGIN');
  await c.query('SELECT 1 FROM store_branding WHERE tenant_id = $1 FOR UPDATE', [TENANT_A]);
  return async () => {
    await c.query('COMMIT');
    await c.end();
  };
};

const storage = new ControlledStorage();
const clients = [
  new PrismaClient({ datasourceUrl: appDatabaseUrl() }),
  new PrismaClient({ datasourceUrl: appDatabaseUrl() }),
];
const mediaOf = (i: number): MediaService =>
  new MediaService(
    new PrismaTenantTransactionRunner(clients[i] as PrismaClient),
    new PrismaMediaRepository(),
    new PrismaMediaIdempotencyRepository(),
    storage,
    new SharpImageProcessor(),
  );
const brandingOf = (i: number, media: MediaService): BrandingService =>
  new BrandingService(
    new PrismaTenantTransactionRunner(clients[i] as PrismaClient),
    new PrismaBrandingRepository(),
    storage,
    media,
  );

const mediaA = mediaOf(0);
const mediaB = mediaOf(1);
const brandingA = brandingOf(0, mediaA);
const brandingB = brandingOf(1, mediaB);

const scopeA: MerchantScope = { tenantId: TENANT_A, userId: USER_A };
const scopeB: MerchantScope = { tenantId: TENANT_B, userId: USER_B };

interface LogoState {
  rows: string[];
  pointer: string | null;
  /** Object keys referenced by the tenant's STORE_LOGO rows. */
  referenced: string[];
  stored: string[];
  orphaned: string[];
}

const logoState = (tenant = TENANT_A): Promise<LogoState> =>
  su(async (c) => {
    const rows = await c.query(
      "SELECT id::text, status, drive_file_key, variants FROM media_assets WHERE tenant_id=$1 AND kind='STORE_LOGO'",
      [tenant],
    );
    const pointer = (
      await c.query('SELECT logo_media_id::text AS p FROM store_branding WHERE tenant_id=$1', [
        tenant,
      ])
    ).rows[0]?.p as string | null;
    const referenced: string[] = [];
    const active: string[] = [];
    const orphaned: string[] = [];
    for (const r of rows.rows) {
      const status = r.status as string;
      if (status === 'ORPHANED') {
        orphaned.push(r.drive_file_key as string);
        continue;
      }
      active.push(r.id as string);
      if (r.drive_file_key) referenced.push(r.drive_file_key as string);
      const v = r.variants as Record<string, { key?: string }> | null;
      if (v) for (const k of Object.values(v)) if (k?.key) referenced.push(k.key);
    }
    return {
      rows: active,
      pointer,
      referenced: [...new Set(referenced)],
      stored: [...storage.objects.keys()],
      orphaned,
    };
  });

const brandingRow = (tenant = TENANT_A): Promise<{ displayName: string; primaryColor: string }> =>
  su(async (c) => {
    const r = (
      await c.query('SELECT display_name, primary_color FROM store_branding WHERE tenant_id=$1', [
        tenant,
      ])
    ).rows[0] as { display_name: string; primary_color: string };
    return { displayName: r.display_name, primaryColor: r.primary_color };
  });

const resetAll = async (): Promise<void> => {
  await su(async (c) => {
    await c.query('UPDATE store_branding SET logo_media_id = NULL');
    await c.query('DELETE FROM media_assets');
    await c.query('DELETE FROM idempotency_keys');
    await c.query('DROP TRIGGER IF EXISTS logo_db_failure ON store_branding');
    await c.query('DROP FUNCTION IF EXISTS logo_db_failure_fn()');
    await c.query("UPDATE store_branding SET display_name = 'Alpha', primary_color = '#112233'");
  });
  storage.reset();
};

/** Fails the next store_branding UPDATE, to inject a database failure mid-request. */
const blockBrandingUpdate = async (): Promise<void> => {
  await su((c) =>
    c.query(
      "CREATE OR REPLACE FUNCTION logo_db_failure_fn() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'injected failure'; END $$; CREATE TRIGGER logo_db_failure BEFORE UPDATE ON store_branding FOR EACH ROW EXECUTE FUNCTION logo_db_failure_fn();",
    ),
  );
};

const unblockBrandingUpdate = async (): Promise<void> => {
  await su(async (c) => {
    await c.query('DROP TRIGGER IF EXISTS logo_db_failure ON store_branding');
    await c.query('DROP FUNCTION IF EXISTS logo_db_failure_fn()');
  });
};

/** Uploads a logo through the real lifecycle, which makes it the current logo. */
const uploadLogo = async (service = mediaA): Promise<string> =>
  (await service.uploadLogo(scopeA, { bytes: new Uint8Array(await png(90, 90, 50)) })).body.id;

/**
 * Seeds an ACTIVE STORE_LOGO row with its three objects, without pointing the store at it:
 * an existing logo the branding PATCH can legitimately assign.
 */
const seedAssignableLogo = async (id: string): Promise<string[]> => {
  const keys = ['original', 'thumb', 'display'].map((v) => `media/${TENANT_A}/${id}/${v}/gen`);
  for (const k of keys)
    await storage.store({ key: k, bytes: new Uint8Array([1, 2, 3]), contentType: 'image/webp' });
  const variants = {
    original: { key: keys[0], widthPx: 10, heightPx: 10, byteSize: 3 },
    thumb: { key: keys[1], widthPx: 5, heightPx: 5, byteSize: 3 },
    display: { key: keys[2], widthPx: 10, heightPx: 10, byteSize: 3 },
  };
  await su((c) =>
    c.query(
      "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, drive_file_key, content_type, byte_size, width_px, height_px, variants, uploaded_by) VALUES ($1,$2,NULL,'STORE_LOGO','ACTIVE',$3,'image/webp',3,10,10,$4::jsonb,$5)",
      [id, TENANT_A, keys[0], JSON.stringify(variants), USER_A],
    ),
  );
  storage.storeCalls = [];
  return keys;
};

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261128120000_ip6_branding_and_contact');
  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'di2-a','A','ACTIVE'),($2,'di2-b','B','ACTIVE')",
      [TENANT_A, TENANT_B],
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'di2-a@example.com','h','ACTIVE'),($2,'di2-b@example.com','h','ACTIVE')",
      [USER_A, USER_B],
    );
    await c.query(
      "INSERT INTO store_branding (tenant_id, display_name, primary_color) VALUES ($1,'Alpha','#112233'),($2,'Beta','#445566')",
      [TENANT_A, TENANT_B],
    );
  });
}, 120_000);

afterAll(async () => {
  for (const c of clients) await c.$disconnect();
});

beforeEach(async () => {
  await resetAll();
});

describe('DI-2 scenario 1: branding update + upload', () => {
  it('a PATCH that omits the field cannot clear a logo that is mid-upload', async () => {
    const gate = manualGate();
    storage.gate = gate.gate;
    const upload = mediaB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(100, 100, 10)) });
    while (storage.storeCalls.length === 0) await new Promise((r) => setTimeout(r, 2));

    // The branding PATCH completes while the upload is still inside its storage phase.
    const patched = await brandingA.updateBranding(scopeA, {
      displayName: 'Alpha patched',
      primaryColor: '#abcdef',
    });
    gate.open();
    const up = await upload;

    const s = await logoState();
    // The PATCH answered from its own transaction, before the upload committed, so its
    // response shows no logo; the point is that it did not clear the logo the upload set.
    expect(patched.logoMediaId).toBeNull();
    expect(s.pointer).toBe(up.body.id);
    expect(s.rows).toEqual([up.body.id]);
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
    expect(s.orphaned).toHaveLength(0);
    expect(await brandingRow()).toEqual({
      displayName: 'Alpha patched',
      primaryColor: '#abcdef',
    });
  }, 60_000);

  it('a PATCH assigning a valid logo while an upload is in flight ends in a valid serial state', async () => {
    const existing = await uploadLogo();
    const existingKeys = (await logoState()).referenced;
    const target = seedId(9500);
    const targetKeys = await seedAssignableLogo(target);

    const gate = manualGate();
    storage.gate = gate.gate;
    const upload = mediaB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(120, 90, 200)) });
    while (storage.storeCalls.length === 0) await new Promise((r) => setTimeout(r, 2));

    const patched = await brandingB.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: target,
    });
    gate.open();
    const up = await upload;

    const s = await logoState();
    // Valid serial execution: the PATCH assigned the target, then the upload replaced it.
    expect(patched.logoMediaId).toBe(target);
    expect(s.pointer).toBe(up.body.id);
    expect(s.rows).toEqual([up.body.id]);
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
    for (const k of [...existingKeys, ...targetKeys]) expect(s.stored).not.toContain(k);
    expect(existing).toBeTruthy();
  }, 60_000);

  it('a rejected branding request does not affect the upload it overlaps', async () => {
    const gate = manualGate();
    storage.gate = gate.gate;
    const upload = mediaB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(110, 110, 30)) });
    while (storage.storeCalls.length === 0) await new Promise((r) => setTimeout(r, 2));

    const rejected = await brandingA
      .updateBranding(scopeA, {
        displayName: 'Nope',
        primaryColor: '#000000',
        logoMediaId: seedId(9501),
      })
      .catch((e: unknown) => e);
    gate.open();
    const up = await upload;

    const s = await logoState();
    expect(rejected).toBeInstanceOf(BrandingError);
    expect((rejected as BrandingError).code).toBe('VALIDATION');
    expect(s.pointer).toBe(up.body.id);
    expect(s.rows).toEqual([up.body.id]);
    expect(s.stored).toHaveLength(3);
    expect((await brandingRow()).displayName).toBe('Alpha'); // nothing partially applied
  }, 60_000);
});

describe('DI-2 scenario 2: branding update + remove', () => {
  it('a PATCH that omits the field queued before a removal leaves the store without a logo', async () => {
    await uploadLogo();
    const release = await holdBrandingRow();
    const patched = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha queued',
      primaryColor: '#222222',
    });
    await waitForLockWaiters(1);
    const removed = mediaB.removeLogo(scopeA);
    await waitForLockWaiters(2);
    await release();
    await Promise.all([patched, removed]);

    const s = await logoState();
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.stored).toHaveLength(0);
    expect(s.orphaned).toHaveLength(0);
    expect((await brandingRow()).displayName).toBe('Alpha queued');
  }, 60_000);

  it('explicit null overlapping a removal deletes each object once', async () => {
    const logo = await uploadLogo();
    storage.deleteCalls = [];
    const [patched, removed] = await Promise.all([
      brandingA.updateBranding(scopeA, {
        displayName: 'Alpha',
        primaryColor: '#112233',
        logoMediaId: null,
      }),
      mediaB.removeLogo(scopeA),
    ]);

    const s = await logoState();
    expect(patched.logoMediaId).toBeNull();
    expect(removed.status).toBe(204);
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.stored).toHaveLength(0);
    expect(storage.deleteCalls).toHaveLength(3);
    expect(new Set(storage.deleteCalls).size).toBe(3);
    expect(logo).toBeTruthy();
  }, 60_000);

  it('a PATCH assigning a logo while a removal is queued ends in the assigned logo', async () => {
    await uploadLogo();
    const target = seedId(9502);
    const targetKeys = await seedAssignableLogo(target);

    const release = await holdBrandingRow();
    const removed = mediaA.removeLogo(scopeA);
    await waitForLockWaiters(1);
    const patched = brandingB.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: target,
    });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([removed, patched]);

    const s = await logoState();
    // Serial equivalent: remove, then assign -> the assigned logo is current and its row exists.
    expect(s.pointer).toBe(target);
    expect(s.rows).toEqual([target]);
    expect([...s.stored].sort()).toEqual([...targetKeys].sort());
    expect(s.orphaned).toHaveLength(0);
  }, 60_000);

  it('a stale PATCH with null that started first cannot clear the logo an upload commits later', async () => {
    const release = await holdBrandingRow();
    const patched = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: null,
    });
    await waitForLockWaiters(1);
    const upload = mediaB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(100, 60, 30)) });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([patched, upload]);

    const s = await logoState();
    expect(s.rows).toHaveLength(1);
    expect(s.pointer).toBe(s.rows[0]); // the later upload is current, not a stale clear
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
  }, 60_000);
});

describe('DI-2 scenario 3: branding update + branding update', () => {
  it('an omitted field next to an assignment cannot overwrite the assigned logo', async () => {
    await uploadLogo();
    const target = seedId(9503);
    await seedAssignableLogo(target);

    const release = await holdBrandingRow();
    const assigning = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha assigned',
      primaryColor: '#112233',
      logoMediaId: target,
    });
    await waitForLockWaiters(1);
    const omitting = brandingB.updateBranding(scopeA, {
      displayName: 'Alpha omitted',
      primaryColor: '#334455',
    });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([assigning, omitting]);

    const s = await logoState();
    expect(s.pointer).toBe(target);
    expect(s.rows).toEqual([target]);
    expect(await brandingRow()).toEqual({
      displayName: 'Alpha omitted',
      primaryColor: '#334455',
    });
  }, 60_000);

  it('an omitted field next to a removal leaves the logo removed', async () => {
    await uploadLogo();
    const release = await holdBrandingRow();
    const removing = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha removing',
      primaryColor: '#112233',
      logoMediaId: null,
    });
    await waitForLockWaiters(1);
    const omitting = brandingB.updateBranding(scopeA, {
      displayName: 'Alpha omitting',
      primaryColor: '#556677',
    });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([removing, omitting]);

    const s = await logoState();
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.stored).toHaveLength(0);
    expect((await brandingRow()).displayName).toBe('Alpha omitting');
  }, 60_000);

  it('two PATCHes assigning different valid logos leave exactly one row and one pointer', async () => {
    const first = seedId(9504);
    const second = seedId(9505);
    const firstKeys = await seedAssignableLogo(first);
    const secondKeys = await seedAssignableLogo(second);

    const release = await holdBrandingRow();
    const a = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: first,
    });
    await waitForLockWaiters(1);
    const b = brandingB.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: second,
    });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([a, b]);

    const s = await logoState();
    // Serial equivalent: assign first, then assign second -> second is current, first is gone.
    expect(s.pointer).toBe(second);
    expect(s.rows).toEqual([second]);
    expect([...s.stored].sort()).toEqual([...secondKeys].sort());
    for (const k of firstKeys) expect(s.stored).not.toContain(k);
    expect(s.orphaned).toHaveLength(0);
  }, 60_000);

  it('an older PATCH committing after a newer one still leaves a serial-equivalent state', async () => {
    const first = seedId(9506);
    const second = seedId(9507);
    await seedAssignableLogo(first);
    const secondKeys = await seedAssignableLogo(second);

    const release = await holdBrandingRow();
    const newer = brandingB.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: second,
    });
    await waitForLockWaiters(1);
    const older = brandingA.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: first,
    });
    await waitForLockWaiters(2);
    await release();
    await Promise.all([newer, older]);

    const s = await logoState();
    // The queue order is the serial order: second, then first. First is therefore current.
    expect(s.pointer).toBe(first);
    expect(s.rows).toEqual([first]);
    for (const k of secondKeys) expect(s.stored).not.toContain(k);
  }, 60_000);
});

describe('DI-2 failure behaviour of the branding logo path', () => {
  it('a database failure rolls back the pointer and the branding fields together', async () => {
    const logo = await uploadLogo();
    const keys = (await logoState()).referenced;
    storage.deleteCalls = [];
    await blockBrandingUpdate();
    const failed = await brandingA
      .updateBranding(scopeA, {
        displayName: 'Should roll back',
        primaryColor: '#999999',
        logoMediaId: null,
      })
      .catch((e: unknown) => e);
    await unblockBrandingUpdate();

    const s = await logoState();
    expect(failed).toBeInstanceOf(Error);
    expect(s.pointer).toBe(logo);
    expect(s.rows).toEqual([logo]);
    expect(storage.deleteCalls).toHaveLength(0); // nothing deleted before the commit
    for (const k of keys) expect(await storage.retrieve(k)).not.toBeNull();
    expect((await brandingRow()).displayName).toBe('Alpha');
  }, 60_000);

  it('a failed storage deletion keeps the pointer cleared and records an ORPHANED row', async () => {
    await uploadLogo();
    storage.failDeleteKeys = ['/display/'];
    const res = await brandingA.updateBranding(scopeA, {
      displayName: 'Alpha',
      primaryColor: '#112233',
      logoMediaId: null,
    });

    const s = await logoState();
    expect(res.logoMediaId).toBeNull();
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.orphaned).toHaveLength(1);
    expect(s.orphaned[0]).toContain('/display/');
  }, 60_000);

  it("another tenant's logo id is rejected and neither tenant changes", async () => {
    const aLogo = await uploadLogo();
    await brandingA.updateBranding(scopeB, {
      displayName: 'Beta',
      primaryColor: '#445566',
    });
    const bLogo = (
      await mediaA.uploadLogo(scopeB, { bytes: new Uint8Array(await png(80, 80, 90)) })
    ).body.id;
    const rejected = await brandingA
      .updateBranding(scopeA, {
        displayName: 'Alpha',
        primaryColor: '#112233',
        logoMediaId: bLogo,
      })
      .catch((e: unknown) => e);

    expect(rejected).toBeInstanceOf(BrandingError);
    expect((rejected as BrandingError).code).toBe('VALIDATION');
    expect((await logoState(TENANT_A)).pointer).toBe(aLogo);
    expect((await logoState(TENANT_B)).pointer).toBe(bLogo);
    expect((await logoState(TENANT_B)).rows).toEqual([bLogo]);
  }, 60_000);
});
