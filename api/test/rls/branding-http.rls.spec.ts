import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import sharp from 'sharp';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import { sharedLocalStorageDouble } from '../../src/modules/media/infrastructure/local-storage-double';
import {
  applyMigration,
  appDatabaseUrl,
  poolAs,
  seedId,
  setupDatabase,
  superClient,
} from './harness';

/**
 * IP-6 Step 2 over real HTTP against real PostgreSQL with RLS on: public store-profile
 * (D4) and logo (D2) reads, merchant branding/contact writes (D1, D3), tenant
 * isolation, ACTIVE/DRAFT/SUSPENDED visibility, STM-22 inert storage, column-scoped
 * contact updates (a merchant can never touch another tenants column).
 */

const JWT_SECRET = 'branding-spec-secret-0123456789abcdef01234';

const TENANT_A = seedId(5300);
const TENANT_B = seedId(5301);
const TENANT_DRAFT = seedId(5302);
const USER_M_A = seedId(5303);
const USER_M_B = seedId(5304);
const USER_C = seedId(5305);
const LOGO_MEDIA = seedId(5306);
const PRODUCT_MEDIA = seedId(5307);
const PRODUCT = seedId(5308);

let app: INestApplication;
let merchantA: string;
let merchantB: string;
let customer: string;

const su = async <T>(fn: (c: ReturnType<typeof superClient>) => Promise<T>): Promise<T> => {
  const c = superClient();
  await c.connect();
  try {
    return await fn(c);
  } finally {
    await c.end();
  }
};

const http = () => request(app.getHttpServer() as never);

/**
 * DI-2: the seeded logo fixture row, created on demand. An explicit null now removes the
 * logo media row itself (the coordinated lifecycle), so a test that needs the fixture after
 * a removal has to re-create it instead of relying on it surviving a cleared pointer.
 */
const ensureLogoMediaRow = async (): Promise<void> => {
  await su(async (c) =>
    c.query(
      "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, content_type, uploaded_by) VALUES ($1,$2,NULL,'STORE_LOGO','ACTIVE','image/webp',$3) ON CONFLICT (id) DO NOTHING",
      [LOGO_MEDIA, TENANT_A, USER_M_A],
    ),
  );
};
const asA = () => ({ Authorization: `Bearer ${merchantA}` });
const asB = () => ({ Authorization: `Bearer ${merchantB}` });
const asC = () => ({ Authorization: `Bearer ${customer}` });

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261128120000_ip6_branding_and_contact');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'branding-spec-cron-secret-0123456789ab';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();

  const signer = new JwtAccessTokenSigner(JWT_SECRET);
  merchantA = await signer.sign(USER_M_A, 'MERCHANT', seedId(5310));
  merchantB = await signer.sign(USER_M_B, 'MERCHANT', seedId(5311));
  customer = await signer.sign(USER_C, 'CUSTOMER', seedId(5312));

  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'brand-a','A','ACTIVE'),($2,'brand-b','B','ACTIVE'),($3,'brand-susp','S','SUSPENDED')",
      [TENANT_A, TENANT_B, TENANT_DRAFT],
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'bma@example.com','h','ACTIVE'),($2,'bmb@example.com','h','ACTIVE'),($3,'bc@example.com','h','ACTIVE')",
      [USER_M_A, USER_M_B, USER_C],
    );
    await c.query(
      "INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES ($1,$2,$3,'MERCHANT','ACTIVE'),($4,$5,$6,'MERCHANT','ACTIVE')",
      [seedId(5313), TENANT_A, USER_M_A, seedId(5314), TENANT_B, USER_M_B],
    );
    // Logo-kind and product-kind media rows for ownership/kind validation (D8).
    // PRODUCT_IMAGE requires a product (media_assets kind/product CHECK).
    await c.query(
      "INSERT INTO products (id, tenant_id, name, status, created_by) VALUES ($1,$2,'p','DRAFT',$3)",
      [PRODUCT, TENANT_A, USER_M_A],
    );
    await c.query(
      "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, content_type, uploaded_by) VALUES ($1,$2,NULL,'STORE_LOGO','ACTIVE','image/webp',$3),($4,$2,$5,'PRODUCT_IMAGE','ACTIVE','image/webp',$3)",
      [LOGO_MEDIA, TENANT_A, USER_M_A, PRODUCT_MEDIA, PRODUCT],
    );
  });
}, 60_000);

afterAll(async () => {
  await app?.close();
});

describe('public store-profile (D4)', () => {
  it('404s when the tenant has no branding and no contact details', async () => {
    const res = await http().get('/t/brand-a/store-profile').expect(404);
    expect(res.body.code).toBe('NOT_FOUND');
  });

  it('returns published branding after a merchant write, script name stored inert', async () => {
    const name = '<script>alert(1)</script>';
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: name, primaryColor: '#A1b2C3', secondaryColor: null })
      .expect(200);

    const stored = await su(async (c) =>
      c.query('SELECT display_name, primary_color FROM store_branding WHERE tenant_id = $1', [
        TENANT_A,
      ]),
    );
    expect(stored.rows[0]['display_name']).toBe(name);
    expect(stored.rows[0]['primary_color']).toBe('#A1b2C3');

    const pub = await http().get('/t/brand-a/store-profile').expect(200);
    expect(pub.headers['content-type']).toMatch(/application\/json/);
    expect(pub.body.displayName).toBe(name);
    expect(pub.body.primaryColor).toBe('#A1b2C3');
    expect(pub.body.secondaryColor).toBeNull();
    expect(pub.body.logoUrl).toBeNull();
    expect(pub.body.contactDetails).toEqual({});
  });

  it('is visible to a customer token identically (no widening)', async () => {
    const pub = await http().get('/t/brand-a/store-profile').set(asC()).expect(200);
    expect(pub.body.primaryColor).toBe('#A1b2C3');
  });

  it('404s for SUSPENDED tenants (guests see nothing of a non-ACTIVE store)', async () => {
    await http().get('/t/brand-susp/store-profile').expect(404);
  });

  it('404s for unknown tenant codes', async () => {
    await http().get('/t/no-such-store/store-profile').expect(404);
  });
});

describe('merchant branding write (D1)', () => {
  it('rejects a bad color, unknown fields and URL payloads in the logo field', async () => {
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'X', primaryColor: 'red' })
      .expect(400);
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'X', primaryColor: '#a1B2c3', tenant_id: TENANT_B })
      .expect(400);
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'X', primaryColor: '#a1B2c3', logoMediaId: 'javascript:alert(1)' })
      .expect(400);
  });

  it('rejects a PRODUCT_IMAGE as the logo (kind validation, D8)', async () => {
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'X', primaryColor: '#a1B2c3', logoMediaId: PRODUCT_MEDIA })
      .expect(400);
  });

  it('accepts an ACTIVE STORE_LOGO of the same tenant and exposes logoUrl', async () => {
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'Alpha', primaryColor: '#a1B2c3', logoMediaId: LOGO_MEDIA })
      .expect(200);
    const pub = await http().get('/t/brand-a/store-profile').expect(200);
    expect(pub.body.logoUrl).toBe('/t/brand-a/branding/logo');
  });

  it('rejects a logo media id from another tenant (RLS makes it invisible)', async () => {
    await http()
      .patch('/t/brand-b/merchant/branding')
      .set(asB())
      .send({ displayName: 'Beta', primaryColor: '#000000', logoMediaId: LOGO_MEDIA })
      .expect(400);
  });

  it('is naturally idempotent: replaying the same PATCH yields the same record', async () => {
    const body = {
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      secondaryColor: '#112233',
      logoMediaId: null,
    };
    const first = await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send(body)
      .expect(200);
    const second = await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send(body)
      .expect(200);
    expect(second.body.displayName).toBe(first.body.displayName);
    expect(second.body.secondaryColor).toBe('#112233');
  });

  it('forbids customers and guests from writing', async () => {
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asC())
      .send({ displayName: 'X', primaryColor: '#a1B2c3' })
      .expect(403);
    await http()
      .patch('/t/brand-a/merchant/branding')
      .send({ displayName: 'X', primaryColor: '#a1B2c3' })
      .expect(401);
  });

  it('forbids merchant B from writing tenant A branding', async () => {
    const res = await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asB())
      .send({ displayName: 'Hijack', primaryColor: '#000000' });
    expect([403, 404]).toContain(res.status);
    const stored = await su(async (c) =>
      c.query('SELECT display_name FROM store_branding WHERE tenant_id = $1', [TENANT_A]),
    );
    expect(stored.rows[0]['display_name']).toBe('Alpha');
  });
});

describe('contact details (J7, approved D3)', () => {
  it('stores approved channels and publishes them on the profile', async () => {
    await http()
      .patch('/t/brand-a/merchant/store/contact')
      .set(asA())
      .send({ phone: '+201098055971', whatsapp: '201098055971', email: 'store@example.com' })
      .expect(200);
    const stored = await su(async (c) =>
      c.query('SELECT contact_details FROM tenants WHERE id = $1', [TENANT_A]),
    );
    expect(stored.rows[0]['contact_details']).toEqual({
      phone: '+201098055971',
      whatsapp: '201098055971',
      email: 'store@example.com',
    });
    const pub = await http().get('/t/brand-a/store-profile').expect(200);
    expect(pub.body.contactDetails).toEqual({
      phone: '+201098055971',
      whatsapp: '201098055971',
      email: 'store@example.com',
    });
  });

  it('rejects unknown channels and URL payloads in any channel', async () => {
    await http()
      .patch('/t/brand-a/merchant/store/contact')
      .set(asA())
      .send({ website: 'https://x.co' })
      .expect(400);
    for (const payload of [
      'javascript:alert(1)',
      'JaVaScRiPt:alert(1)',
      'java\tscript:alert(1)',
      'data:text/html,<script>',
      'tel:+201098055971',
    ]) {
      await http()
        .patch('/t/brand-a/merchant/store/contact')
        .set(asA())
        .send({ phone: payload })
        .expect(400);
      await http()
        .patch('/t/brand-a/merchant/store/contact')
        .set(asA())
        .send({ email: payload })
        .expect(400);
    }
  });

  it('never widens into other tenant fields: column grant proof at the database level', async () => {
    // Positive path first (own connection): the column-scoped update succeeds.
    const pool = poolAs('multistore_app');
    try {
      await pool.query(
        "SELECT set_config('app.role','MERCHANT',false), set_config('app.tenant_id',$1,false)",
        [TENANT_A],
      );
      const upd = await pool.query(
        'UPDATE tenants SET contact_details = \'{"phone":"01098055971"}\'::jsonb WHERE id = $1',
        [TENANT_A],
      );
      expect(upd.rowCount).toBe(1);
    } finally {
      await pool.end();
    }
    // Negative path on a FRESH connection: node-pg destroys a client whose query
    // errored, which would silently drop the session GUCs for the next query.
    const pool2 = poolAs('multistore_app');
    try {
      await pool2.query(
        "SELECT set_config('app.role','MERCHANT',false), set_config('app.tenant_id',$1,false)",
        [TENANT_A],
      );
      await expect(
        pool2.query("UPDATE tenants SET name = 'hijacked' WHERE id = $1", [TENANT_A]),
      ).rejects.toThrow(/permission denied/i);
    } finally {
      await pool2.end();
    }
    const check = await su(async (c) =>
      c.query('SELECT name, contact_details FROM tenants WHERE id = $1', [TENANT_A]),
    );
    expect(check.rows[0]['name']).toBe('A');
    expect(check.rows[0]['contact_details']).toEqual({ phone: '01098055971' });
  });
});

describe('merchant contact GET and full replacement (IP-7 M6)', () => {
  const stored = async () =>
    (
      await su(async (c) =>
        c.query('SELECT contact_details FROM tenants WHERE id = $1', [TENANT_A]),
      )
    ).rows[0]['contact_details'] as unknown;
  const patch = (body: unknown, who = asA()) =>
    http()
      .patch('/t/brand-a/merchant/store/contact')
      .set(who)
      .send(body as object);
  const all = { phone: '+201098055971', whatsapp: '201098055971', email: 'store@example.com' };

  it('GET returns {} when nothing is stored, then the stored data', async () => {
    await su(async (c) =>
      c.query("UPDATE tenants SET contact_details = '{}'::jsonb WHERE id = $1", [TENANT_A]),
    );
    const empty = await http().get('/t/brand-a/merchant/store/contact').set(asA()).expect(200);
    expect(empty.body).toEqual({});
    await patch(all).expect(200);
    const full = await http().get('/t/brand-a/merchant/store/contact').set(asA()).expect(200);
    expect(full.body).toEqual(all);
  });

  it('PATCH with three fields saves them all', async () => {
    const res = await patch(all).expect(200);
    expect(res.body).toEqual(all);
    expect(await stored()).toEqual(all);
  });

  it('PATCH with one field replaces the object and clears the unsent fields', async () => {
    await patch(all).expect(200);
    await patch({ phone: '+201000000001' }).expect(200);
    expect(await stored()).toEqual({ phone: '+201000000001' });
  });

  it('PATCH with a key omitted deletes that field and keeps the ones that were sent', async () => {
    await patch(all).expect(200);
    await patch({ whatsapp: all.whatsapp, email: all.email }).expect(200);
    expect(await stored()).toEqual({ whatsapp: all.whatsapp, email: all.email });
  });

  it('PATCH {} clears all', async () => {
    await patch(all).expect(200);
    await patch({}).expect(200);
    expect(await stored()).toEqual({});
  });

  it('rejects null and empty strings and leaves the stored data unchanged', async () => {
    await patch(all).expect(200);
    for (const bad of [
      { phone: null },
      { whatsapp: null },
      { email: null },
      { phone: '' },
      { whatsapp: '' },
      { email: '' },
    ])
      await patch(bad).expect(400);
    expect(await stored()).toEqual(all);
  });

  it('rejects short or long phones, bad or over-long emails and unknown keys', async () => {
    for (const bad of [
      { phone: '1234567' },
      { phone: '1'.repeat(16) },
      { whatsapp: '010 980 55971' },
      { email: 'not-an-email' },
      { email: 'a'.repeat(250) + '@x.co' },
      { fax: '12345678' },
    ])
      await patch(bad).expect(400);
  });

  it('accepts a valid phone with or without a leading +', async () => {
    await patch({ phone: '+201098055971' }).expect(200);
    await patch({ phone: '201098055971' }).expect(200);
  });

  it('forbids customers and guests on the contact routes', async () => {
    await http().get('/t/brand-a/merchant/store/contact').set(asC()).expect(403);
    await http().get('/t/brand-a/merchant/store/contact').expect(401);
    await patch(all, asC()).expect(403);
    await http().patch('/t/brand-a/merchant/store/contact').send(all).expect(401);
  });

  it("another tenant's merchant cannot read or write this store's contact", async () => {
    await patch(all).expect(200);
    const read = await http().get('/t/brand-a/merchant/store/contact').set(asB());
    expect([403, 404]).toContain(read.status);
    const write = await patch({ phone: '+201999999999' }, asB());
    expect([403, 404]).toContain(write.status);
    expect(await stored()).toEqual(all);
  });

  it('the saved contact shows in the public store profile, and a cleared field leaves it', async () => {
    await patch(all).expect(200);
    const pub = await http().get('/t/brand-a/store-profile').expect(200);
    expect(pub.body.contactDetails).toEqual(all);
    await patch({ email: all.email }).expect(200);
    const after = await http().get('/t/brand-a/store-profile').expect(200);
    expect(after.body.contactDetails).toEqual({ email: all.email });
  });
});

describe('public logo (D2)', () => {
  it('404s when no logo is set, and never leaks storage keys', async () => {
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'Alpha', primaryColor: '#a1B2c3', logoMediaId: null })
      .expect(200);
    const res = await http().get('/t/brand-a/branding/logo').expect(404);
    expect(JSON.stringify(res.body)).not.toMatch(/drive|key|storage/i);
  });

  it('404s for logo bytes not present in storage (no silent fallback)', async () => {
    await ensureLogoMediaRow();
    await http()
      .patch('/t/brand-a/merchant/branding')
      .set(asA())
      .send({ displayName: 'Alpha', primaryColor: '#a1B2c3', logoMediaId: LOGO_MEDIA })
      .expect(200);
    await http().get('/t/brand-a/branding/logo').expect(404);
  });

  it('404s for SUSPENDED tenants even with a logo configured', async () => {
    await su(async (c) =>
      c.query(
        "INSERT INTO store_branding (tenant_id, display_name, primary_color, logo_media_id) VALUES ($1,'D','#000000',NULL)",
        [TENANT_DRAFT],
      ),
    );
    await http().get('/t/brand-susp/branding/logo').expect(404);
  });
});

/**
 * DI-2 over real HTTP and real PostgreSQL: the branding PATCH must keep the three logo
 * states apart and must change the logo only through the merchant logo lifecycle. The
 * storage provider here is the real shared in-memory double the running app uses, so the
 * object side effects are observable: a removed logo's keys must stop resolving.
 */
describe('DI-2 three-state logo semantics on PATCH /merchant/branding', () => {
  const storage = sharedLocalStorageDouble();

  const png = (): Promise<Buffer> =>
    sharp({ create: { width: 64, height: 64, channels: 3, background: { r: 20, g: 90, b: 160 } } })
      .png()
      .toBuffer();

  const brandingPatch = (body: unknown, who = asA(), code = 'brand-a') =>
    http()
      .patch(`/t/${code}/merchant/branding`)
      .set(who)
      .send(body as object);

  /** One PNG for the whole suite, so uploadLogo stays synchronous for supertest's chain. */
  let pngBytes: Buffer = Buffer.alloc(0);

  const uploadLogo = (who = asA(), code = 'brand-a') =>
    http()
      .post(`/t/${code}/merchant/branding/logo`)
      .set(who)
      .attach('file', pngBytes, { filename: 'logo.png', contentType: 'image/png' });

  const pointer = async (tenant = TENANT_A): Promise<string | null> =>
    (
      (
        await su(async (c) =>
          c.query('SELECT logo_media_id::text AS p FROM store_branding WHERE tenant_id = $1', [
            tenant,
          ]),
        )
      ).rows[0] as { p: string | null } | undefined
    )?.p ?? null;

  const logoRows = async (tenant = TENANT_A): Promise<Record<string, unknown>[]> =>
    (
      await su(async (c) =>
        c.query(
          "SELECT id::text, status, drive_file_key, variants FROM media_assets WHERE tenant_id = $1 AND kind = 'STORE_LOGO'",
          [tenant],
        ),
      )
    ).rows as Record<string, unknown>[];

  const keysOfRow = (row: Record<string, unknown>): string[] => {
    const keys: string[] = [];
    if (typeof row['drive_file_key'] === 'string') keys.push(row['drive_file_key']);
    const variants = row['variants'] as Record<string, { key?: string }> | null;
    if (variants) for (const v of Object.values(variants)) if (v?.key) keys.push(v.key);
    return keys;
  };

  const storedKeys = async (tenant = TENANT_A): Promise<string[]> => [
    ...new Set((await logoRows(tenant)).flatMap(keysOfRow)),
  ];

  /** Clears every logo this suite created, in an order the foreign key allows. */
  const resetLogos = async (): Promise<void> => {
    const keys = [
      ...(await storedKeys(TENANT_A)),
      ...(await storedKeys(TENANT_B)),
      ...(await storedKeys(TENANT_DRAFT)),
    ];
    for (const k of keys) await storage.delete(k).catch(() => undefined);
    await su(async (c) => {
      await c.query('UPDATE store_branding SET logo_media_id = NULL');
      await c.query("DELETE FROM media_assets WHERE kind = 'STORE_LOGO'");
    });
  };

  const insertLogoRow = async (id: string, status = 'ACTIVE', tenant = TENANT_A): Promise<void> => {
    await su(async (c) =>
      c.query(
        "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, content_type, uploaded_by) VALUES ($1,$2,NULL,'STORE_LOGO',$3,'image/webp',$4)",
        [id, tenant, status, USER_M_A],
      ),
    );
  };

  beforeAll(async () => {
    pngBytes = await png();
    await resetLogos();
  });

  beforeEach(async () => {
    await resetLogos();
  });

  it('omitting logoMediaId preserves the uploaded logo, its media row and its objects', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const uploaded = await uploadLogo().expect(201);
    const logoId = uploaded.body.id as string;
    const keys = await storedKeys();
    expect(keys).toHaveLength(3);

    const res = await brandingPatch({
      displayName: 'Alpha renamed',
      primaryColor: '#0f0f0f',
    }).expect(200);
    expect(res.body.logoMediaId).toBe(logoId);
    expect(await pointer()).toBe(logoId);
    expect((await logoRows()).map((r) => r['id'])).toEqual([logoId]);
    for (const k of keys) expect(await storage.retrieve(k)).not.toBeNull();
  });

  it('explicit null removes the logo through the lifecycle: pointer, media row and objects', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const uploaded = await uploadLogo().expect(201);
    const keys = await storedKeys();

    const res = await brandingPatch({
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      logoMediaId: null,
    }).expect(200);
    expect(res.body.logoMediaId).toBeNull();
    expect(await pointer()).toBeNull();
    expect(await logoRows()).toHaveLength(0); // the media row is deleted, not orphaned
    for (const k of keys) expect(await storage.retrieve(k)).toBeNull();
    expect(uploaded.body.id).toBeTruthy();
    await http().get('/t/brand-a/branding/logo').expect(404);
  });

  it('a valid id of this store is assigned and the previous logo row and objects are deleted', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const first = await uploadLogo().expect(201);
    const firstKeys = await storedKeys();
    const secondId = seedId(5390);
    await insertLogoRow(secondId);

    const res = await brandingPatch({
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      logoMediaId: secondId,
    }).expect(200);
    expect(res.body.logoMediaId).toBe(secondId);
    expect(await pointer()).toBe(secondId);
    expect((await logoRows()).map((r) => r['id'])).toEqual([secondId]);
    for (const k of firstKeys) expect(await storage.retrieve(k)).toBeNull();
    expect(first.body.id).not.toBe(secondId);
  });

  it('the id that is already current is a no-op: the row and its objects stay', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const uploaded = await uploadLogo().expect(201);
    const logoId = uploaded.body.id as string;
    const keys = await storedKeys();

    const res = await brandingPatch({
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      logoMediaId: logoId,
    }).expect(200);
    expect(res.body.logoMediaId).toBe(logoId);
    expect(await pointer()).toBe(logoId);
    expect((await logoRows()).map((r) => r['id'])).toEqual([logoId]);
    for (const k of keys) expect(await storage.retrieve(k)).not.toBeNull();
  });

  it('rejects a malformed id with 400 and leaves the current logo untouched', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const uploaded = await uploadLogo().expect(201);
    const logoId = uploaded.body.id as string;
    const keys = await storedKeys();
    for (const bad of ['not-a-uuid', '1111', 'null', '00000000-0000-0000-0000-00000000000z']) {
      const res = await brandingPatch({
        displayName: 'Alpha',
        primaryColor: '#a1B2c3',
        logoMediaId: bad,
      }).expect(400);
      expect(res.body.code).toBe('VALIDATION');
    }
    expect(await pointer()).toBe(logoId);
    expect((await logoRows()).map((r) => r['id'])).toEqual([logoId]);
    for (const k of keys) expect(await storage.retrieve(k)).not.toBeNull();
  });

  it('rejects an unknown, wrong-kind or inactive id and keeps the current logo', async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const uploaded = await uploadLogo().expect(201);
    const logoId = uploaded.body.id as string;
    const inactive = seedId(5391);
    await insertLogoRow(inactive, 'FAILED');
    const cases = [seedId(5392), PRODUCT_MEDIA, inactive]; // unknown, wrong kind, inactive
    for (const id of cases) {
      const res = await brandingPatch({
        displayName: 'Alpha',
        primaryColor: '#a1B2c3',
        logoMediaId: id,
      }).expect(400);
      expect(res.body.code).toBe('VALIDATION');
    }
    expect(await pointer()).toBe(logoId);
    expect((await logoRows()).map((r) => r['id']).sort()).toEqual([inactive, logoId].sort());
  });

  it("rejects another tenant's logo id without changing either tenant", async () => {
    await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    const aLogo = await uploadLogo().expect(201);
    await brandingPatch({ displayName: 'Beta', primaryColor: '#445566' }, asB(), 'brand-b').expect(
      200,
    );
    const bLogo = await uploadLogo(asB(), 'brand-b').expect(201);

    const res = await brandingPatch({
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      logoMediaId: bLogo.body.id,
    }).expect(400);
    expect(res.body.code).toBe('VALIDATION');
    // No media metadata from the other tenant is echoed back.
    expect(JSON.stringify(res.body)).not.toContain(bLogo.body.id as string);
    expect(await pointer(TENANT_A)).toBe(aLogo.body.id);
    expect(await pointer(TENANT_B)).toBe(bLogo.body.id);
    expect((await logoRows(TENANT_A)).map((r) => r['id'])).toEqual([aLogo.body.id]);
    expect((await logoRows(TENANT_B)).map((r) => r['id'])).toEqual([bLogo.body.id]);
  });

  it('a rejected id does not partially apply the other branding fields', async () => {
    await brandingPatch({ displayName: 'Original', primaryColor: '#a1B2c3' }).expect(200);
    await brandingPatch({
      displayName: 'Should not persist',
      primaryColor: '#123456',
      logoMediaId: seedId(5393),
    }).expect(400);
    const row = (
      await su(async (c) =>
        c.query('SELECT display_name, primary_color FROM store_branding WHERE tenant_id = $1', [
          TENANT_A,
        ]),
      )
    ).rows[0] as { display_name: string; primary_color: string };
    expect(row.display_name).toBe('Original');
    expect(row.primary_color).toBe('#a1B2c3');
  });

  it('keeps the branding response shape', async () => {
    const res = await brandingPatch({ displayName: 'Alpha', primaryColor: '#a1B2c3' }).expect(200);
    expect(Object.keys(res.body as object).sort()).toEqual(
      ['displayName', 'logoMediaId', 'primaryColor', 'secondaryColor', 'updatedAt'].sort(),
    );
  });
});
