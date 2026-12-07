import { PrismaClient } from '@prisma/client';
import sharp from 'sharp';
import { PrismaTenantTransactionRunner } from '../../src/infrastructure/prisma/tenant-transaction-runner';
import { MediaService, MerchantScope } from '../../src/modules/media/application/media-service';
import { MediaError } from '../../src/modules/media/domain/media-errors';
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
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * Merchant store logo lifecycle under real PostgreSQL with RLS on (M7-R-01, M7-R-02,
 * M7-R-03, M7-R-06). Every scenario drives two independent Prisma clients, each with its
 * own connection, through the real MediaService, repository, RLS transaction runner and
 * sharp processor; only object storage is a controllable in-memory double, which records
 * every store and delete and can block or fail on demand.
 *
 * Coordination is deterministic: a deferred gate inside the storage double holds one
 * request inside its storage phase, and a third connection holds the store_branding row
 * lock to queue the two write transactions in a chosen order. No sleep is used as the
 * race mechanism, and no scenario is two sequential calls labelled as concurrent.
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

/** Resolves when `count` callers have arrived; used to release two requests together. */
const barrier = (count: number): (() => Promise<void>) => {
  let arrived = 0;
  let release: (() => void) | null = null;
  const done = new Promise<void>((res) => {
    release = res;
  });
  return async () => {
    arrived += 1;
    if (arrived === count && release) release();
    await done;
  };
};

/** A gate the test opens explicitly, to hold one request inside its storage phase. */
const manualGate = (): { gate: () => Promise<void>; open: () => void } => {
  let open: () => void = () => undefined;
  const promise = new Promise<void>((res) => {
    open = res;
  });
  return { gate: () => promise, open: () => open() };
};

const storage = new ControlledStorage();
const clients = [
  new PrismaClient({ datasourceUrl: appDatabaseUrl() }),
  new PrismaClient({ datasourceUrl: appDatabaseUrl() }),
];
const serviceOf = (i: number): MediaService =>
  new MediaService(
    new PrismaTenantTransactionRunner(clients[i] as PrismaClient),
    new PrismaMediaRepository(),
    new PrismaMediaIdempotencyRepository(),
    storage,
    new SharpImageProcessor(),
  );
const svcA = serviceOf(0);
const svcB = serviceOf(1);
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

const resetAll = async (): Promise<void> => {
  await su(async (c) => {
    await c.query('UPDATE store_branding SET logo_media_id = NULL');
    await c.query('DELETE FROM media_assets');
    await c.query('DELETE FROM idempotency_keys');
    await c.query('DROP TRIGGER IF EXISTS logo_db_failure ON store_branding');
    await c.query('DROP FUNCTION IF EXISTS logo_db_failure_fn()');
  });
  storage.reset();
};

/** Fails the next store_branding UPDATE, to inject a database failure after storage. */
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

const seedLogo = async (service = svcA): Promise<string> =>
  (await service.uploadLogo(scopeA, { bytes: new Uint8Array(await png(90, 90, 50)) })).body.id;

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261128120000_ip6_branding_and_contact');
  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'logo-a','A','ACTIVE'),($2,'logo-b','B','ACTIVE')",
      [TENANT_A, TENANT_B],
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'logo-a@example.com','h','ACTIVE'),($2,'logo-b@example.com','h','ACTIVE')",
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

describe('M7-R-01 upload + upload', () => {
  it('two concurrent uploads with different bytes leave one ACTIVE logo, one pointer and only its objects', async () => {
    storage.gate = barrier(2);
    const a = png(100, 100, 10);
    const b = png(120, 90, 200);
    const [ra, rb] = await Promise.all([
      svcA.uploadLogo(scopeA, { bytes: new Uint8Array(await a) }),
      svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await b) }),
    ]);
    const s = await logoState();
    expect(ra.status).toBe(201);
    expect(rb.status).toBe(201);
    expect(s.rows).toHaveLength(1); // the loser's row is not left behind
    expect(s.pointer).toBe(s.rows[0]); // the pointer names the surviving row
    expect(s.stored).toHaveLength(3); // exactly one logo's three objects
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
    expect(s.orphaned).toHaveLength(0);
    // The losing request stored its three objects too and compensated all of them.
    expect(storage.storeCalls).toHaveLength(6);
    expect(storage.deleteCalls).toHaveLength(3);
    expect(ra.body.id === rb.body.id).toBe(false);
  }, 60_000);

  it('two concurrent uploads with the same key and bytes create one logo and replay the same result', async () => {
    const bytes = new Uint8Array(await png(140, 140, 70));
    storage.gate = barrier(2);
    const [ra, rb] = await Promise.all([
      svcA.uploadLogo(scopeA, { bytes }, 'dup-key'),
      svcB.uploadLogo(scopeA, { bytes }, 'dup-key'),
    ]);
    const s = await logoState();
    expect(ra.status).toBe(201);
    expect(rb.status).toBe(201);
    expect(rb.body).toEqual(ra.body);
    expect(s.rows).toHaveLength(1);
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
  }, 60_000);

  it('two concurrent uploads with different keys end in one logo with no leaked objects', async () => {
    storage.gate = barrier(2);
    const a = png(110, 110, 20);
    const b = png(130, 130, 220);
    await Promise.all([
      svcA.uploadLogo(scopeA, { bytes: new Uint8Array(await a) }, 'key-a'),
      svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await b) }, 'key-b'),
    ]);
    const s = await logoState();
    expect(s.rows).toHaveLength(1);
    expect(s.pointer).toBe(s.rows[0]);
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
  }, 60_000);

  it('a stale upload cannot commit an outdated pointer after a newer upload committed', async () => {
    // Hold the branding row so both write transactions queue behind the same lock.
    const blocker = superClient();
    await blocker.connect();
    await blocker.query('BEGIN');
    await blocker.query('SELECT 1 FROM store_branding WHERE tenant_id=$1 FOR UPDATE', [TENANT_A]);

    const first = svcA.uploadLogo(scopeA, { bytes: new Uint8Array(await png(100, 60, 30)) });
    await new Promise((r) => setTimeout(r, 150));
    const second = svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(60, 100, 200)) });
    await new Promise((r) => setTimeout(r, 150));
    await blocker.query('COMMIT');
    await blocker.end();

    const [r1, r2] = await Promise.all([first, second]);
    const s = await logoState();
    expect(s.rows).toHaveLength(1);
    expect(s.pointer).toBe(s.rows[0]);
    expect(s.stored).toHaveLength(3);
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
    // The later lock holder is the current logo, exactly as a sequential replace would be.
    expect(s.pointer).toBe(r2.body.id);
    expect(r1.body.id).not.toBe(r2.body.id);
  }, 60_000);

  it('storage succeeds but the database fails: the previous logo survives and the new objects are removed', async () => {
    const old = await seedLogo();
    storage.storeCalls = [];
    await blockBrandingUpdate();
    const failed = await svcB
      .uploadLogo(scopeA, { bytes: new Uint8Array(await png(150, 150, 90)) })
      .catch((e: unknown) => e);
    await unblockBrandingUpdate();
    const s = await logoState();
    expect(failed).toBeInstanceOf(Error);
    expect(s.pointer).toBe(old);
    expect(s.rows).toEqual([old]);
    expect(s.stored).toHaveLength(3); // only the previous logo's objects
    expect([...s.stored].sort()).toEqual([...s.referenced].sort());
  }, 60_000);

  it('a retry after storage succeeded and the database failed creates the logo once', async () => {
    storage.storeCalls = [];
    await blockBrandingUpdate();
    await svcB
      .uploadLogo(scopeA, { bytes: new Uint8Array(await png(150, 150, 90)) }, 'retry-key')
      .catch(() => undefined);
    await unblockBrandingUpdate();
    const retried = await svcA.uploadLogo(
      scopeA,
      { bytes: new Uint8Array(await png(150, 150, 90)) },
      'retry-key',
    );
    const s = await logoState();
    expect(retried.status).toBe(201);
    expect(s.rows).toEqual([retried.body.id]);
    expect(s.pointer).toBe(retried.body.id);
    expect(s.stored).toHaveLength(3);
  }, 60_000);
});

describe('M7-R-02 upload + remove', () => {
  it('remove that runs first leaves the upload current, with no stale deletion', async () => {
    const old = await seedLogo();
    const oldKey = await su(
      async (c) =>
        (await c.query('SELECT drive_file_key FROM media_assets WHERE id=$1', [old])).rows[0]
          ?.drive_file_key as string,
    );
    const gate = manualGate();
    storage.gate = gate.gate;
    const upload = svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(130, 70, 240)) });
    while (storage.storeCalls.length === 0) await new Promise((r) => setTimeout(r, 2));
    const removed = await svcA.removeLogo(scopeA);
    gate.open();
    const up = await upload;
    const s = await logoState();
    expect(removed.status).toBe(204);
    expect(s.rows).toEqual([up.body.id]);
    expect(s.pointer).toBe(up.body.id);
    expect(s.stored).toHaveLength(3);
    // The removal deleted the seeded logo's own object, never the upload's objects.
    expect(storage.deleteCalls).toContain(oldKey);
    for (const key of storage.deleteCalls) expect(key).not.toContain(up.body.id);
  }, 60_000);

  it('upload that commits first is removed by the later remove, and no newer object is deleted', async () => {
    const old = await seedLogo();
    const blocker = superClient();
    await blocker.connect();
    await blocker.query('BEGIN');
    await blocker.query('SELECT 1 FROM store_branding WHERE tenant_id=$1 FOR UPDATE', [TENANT_A]);
    const upload = svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(120, 120, 60)) });
    await new Promise((r) => setTimeout(r, 150));
    const remove = svcA.removeLogo(scopeA);
    await new Promise((r) => setTimeout(r, 150));
    await blocker.query('COMMIT');
    await blocker.end();
    const [up, rm] = await Promise.all([upload, remove]);
    const s = await logoState();
    expect(up.status).toBe(201);
    expect(rm.status).toBe(204);
    // Sequential equivalent: upload then remove => no logo, no rows, no objects.
    expect(s.rows).toHaveLength(0);
    expect(s.pointer).toBeNull();
    expect(s.stored).toHaveLength(0);
    expect(s.orphaned).toHaveLength(0);
    expect(s.pointer).not.toBe(old);
  }, 60_000);

  it('a removal never deletes the objects of a logo uploaded after it', async () => {
    await seedLogo();
    await svcA.removeLogo(scopeA);
    storage.deleteCalls = [];
    const newer = await svcB.uploadLogo(scopeA, {
      bytes: new Uint8Array(await png(100, 100, 111)),
    });
    const s = await logoState();
    expect(s.pointer).toBe(newer.body.id);
    expect(s.stored).toHaveLength(3);
    for (const key of storage.deleteCalls) expect(s.referenced).not.toContain(key);
  }, 60_000);

  it('a storage deletion failure keeps the pointer cleared and records an ORPHANED row', async () => {
    await seedLogo();
    storage.failDeleteKeys = ['/display/'];
    const res = await svcA.removeLogo(scopeA);
    const s = await logoState();
    expect(res.status).toBe(204);
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.orphaned).toHaveLength(1);
    expect(s.orphaned[0]).toContain('/display/');
    expect(s.stored).toHaveLength(1); // the object that could not be deleted
  }, 60_000);

  it('a database failure during removal leaves the pointer and the row intact', async () => {
    const old = await seedLogo();
    storage.deleteCalls = [];
    await blockBrandingUpdate();
    const failed = await svcA.removeLogo(scopeA).catch((e: unknown) => e);
    await unblockBrandingUpdate();
    const s = await logoState();
    expect(failed).toBeInstanceOf(Error);
    expect(s.pointer).toBe(old);
    expect(s.rows).toEqual([old]);
    expect(s.stored).toHaveLength(3);
    expect(storage.deleteCalls).toHaveLength(0); // nothing deleted before the commit
  }, 60_000);
});

describe('M7-R-03 remove + remove', () => {
  it('two concurrent removes delete each object once and both report success', async () => {
    await seedLogo();
    storage.deleteCalls = [];
    const [r1, r2] = await Promise.all([svcA.removeLogo(scopeA), svcB.removeLogo(scopeA)]);
    const s = await logoState();
    expect(r1.status).toBe(204);
    expect(r2.status).toBe(204);
    expect(s.pointer).toBeNull();
    expect(s.rows).toHaveLength(0);
    expect(s.stored).toHaveLength(0);
    expect(storage.deleteCalls).toHaveLength(3); // no duplicate provider deletion
    expect(new Set(storage.deleteCalls).size).toBe(3);
  }, 60_000);

  it('a remove retry after a completed remove is a no-op', async () => {
    await seedLogo();
    await svcA.removeLogo(scopeA);
    storage.deleteCalls = [];
    const again = await svcB.removeLogo(scopeA);
    expect(again.status).toBe(204);
    expect(storage.deleteCalls).toHaveLength(0);
  }, 60_000);
});

describe('M7-R-06 idempotency', () => {
  it('a sequential retry with the same key and bytes replays without storage work', async () => {
    const bytes = new Uint8Array(await png(160, 160, 15));
    const first = await svcA.uploadLogo(scopeA, { bytes }, 'seq-key');
    const storesAfterFirst = storage.storeCalls.length;
    const replay = await svcB.uploadLogo(scopeA, { bytes }, 'seq-key');
    const s = await logoState();
    expect(replay.replayed).toBe(true);
    expect(replay.body).toEqual(first.body);
    expect(storage.storeCalls.length).toBe(storesAfterFirst); // no repeated storage write
    expect(s.rows).toHaveLength(1);
    expect(s.stored).toHaveLength(3);
  }, 60_000);

  it('a replay answers 201 even when storage would now fail', async () => {
    const bytes = new Uint8Array(await png(160, 160, 16));
    const first = await svcA.uploadLogo(scopeA, { bytes }, 'fail-key');
    storage.failStore = true;
    const replay = await svcB.uploadLogo(scopeA, { bytes }, 'fail-key');
    expect(replay.replayed).toBe(true);
    expect(replay.status).toBe(201);
    expect(replay.body).toEqual(first.body);
  }, 60_000);

  it('the same key with different bytes is a conflict and changes nothing', async () => {
    await svcA.uploadLogo(
      scopeA,
      { bytes: new Uint8Array(await png(100, 100, 17)) },
      'conflict-key',
    );
    const before = await logoState();
    storage.storeCalls = [];
    const err = await svcB
      .uploadLogo(scopeA, { bytes: new Uint8Array(await png(101, 101, 18)) }, 'conflict-key')
      .catch((e: unknown) => e);
    const after = await logoState();
    expect(err).toBeInstanceOf(MediaError);
    expect((err as MediaError).code).toBe('IDEMPOTENCY_CONFLICT');
    expect(storage.storeCalls).toHaveLength(0); // rejected before any storage write
    expect(after.pointer).toBe(before.pointer);
    expect(after.rows).toEqual(before.rows);
  }, 60_000);

  it('the same key in another tenant is a separate request and cannot replay across tenants', async () => {
    const bytes = new Uint8Array(await png(120, 120, 19));
    const a = await svcA.uploadLogo(scopeA, { bytes }, 'shared-key');
    const b = await svcB.uploadLogo(scopeB, { bytes }, 'shared-key');
    const sa = await logoState(TENANT_A);
    const sb = await logoState(TENANT_B);
    expect(b.replayed).toBe(false); // not a replay of tenant A's result
    expect(b.body.id).not.toBe(a.body.id);
    expect(sa.pointer).toBe(a.body.id);
    expect(sb.pointer).toBe(b.body.id);
    expect(sa.rows).toHaveLength(1);
    expect(sb.rows).toHaveLength(1);
  }, 60_000);

  it('a delete retry replays and does not remove a logo uploaded later', async () => {
    await seedLogo();
    const del = await svcA.removeLogo(scopeA, 'del-key');
    const newer = await svcB.uploadLogo(scopeA, { bytes: new Uint8Array(await png(90, 90, 21)) });
    storage.deleteCalls = [];
    const retry = await svcA.removeLogo(scopeA, 'del-key');
    const s = await logoState();
    expect(del.status).toBe(204);
    expect(retry.replayed).toBe(true);
    expect(storage.deleteCalls).toHaveLength(0);
    expect(s.pointer).toBe(newer.body.id); // the newer logo survived the stale retry
    expect(s.rows).toEqual([newer.body.id]);
  }, 60_000);
});
