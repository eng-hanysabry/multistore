import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import { sharedLocalStorageDouble } from '../../src/modules/media/infrastructure/local-storage-double';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * STM-22 response-surface evidence (Phase 2, 2026-12-12), over real HTTP against real
 * PostgreSQL with RLS on.
 *
 * What these tests establish:
 * - every route that returns merchant-controlled text answers with `application/json` and
 *   `X-Content-Type-Options: nosniff`, and the logo route answers with its image media type;
 * - merchant plain text (display name, product name, product description) round-trips as
 *   JSON data unchanged, including script-shaped and HTML-like payloads;
 * - the documented plain-text data contract holds at the API boundary (no sanitization, no
 *   transformation, no HTML rendering).
 *
 * What these tests do NOT establish, and must not be read as establishing:
 * - that reflected payloads are rejected or encoded (section 8.6.6). There is no HTML output
 *   context in Phase 1 to reflect into, and no assertion here encodes anything;
 * - that JSON serialisation is equivalent to HTML output encoding. It is not;
 * - that the section 8.6.6 reflected-payload requirement is satisfied. It remains uncovered,
 *   as the section 23 STM-22 Evidence cell records, and section 8.9 requires a re-review if
 *   rich HTML is ever introduced.
 */

const JWT_SECRET = 'stm22-surface-spec-secret-0123456789ab';
const TENANT = seedId(5400);
const USER_M = seedId(5401);
const MEMBERSHIP = seedId(5402);
const LOGO_MEDIA = seedId(5403);
const LOGO_KEY = 'logos/surf-a/logo';
const CODE = 'surf-a';

const SCRIPT = '<script>alert(1)</script>';
const SVG = '"><svg onload=alert(1)></svg>';
const ARABIC = 'شاي أخضر';
const NAME_200 = 'x'.repeat(200);
const NAME_201 = 'x'.repeat(201);

let app: INestApplication;
let merchant: string;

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
const asMerchant = () => ({ Authorization: `Bearer ${merchant}` });

/** Every merchant-text response must be JSON and must not be sniffable as HTML. */
const expectJsonNoSniff = (res: request.Response): void => {
  expect(res.headers['content-type']).toMatch(/application\/json/);
  expect(res.headers['x-content-type-options']).toBe('nosniff');
};

const brandingPatch = (body: unknown) =>
  http()
    .patch(`/t/${CODE}/merchant/branding`)
    .set(asMerchant())
    .send(body as object);

const storedBranding = async (): Promise<Record<string, unknown>> =>
  (
    await su(async (c) =>
      c.query(
        'SELECT display_name, primary_color, secondary_color FROM store_branding WHERE tenant_id = $1',
        [TENANT],
      ),
    )
  ).rows[0] as Record<string, unknown>;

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
  process.env['CRON_SECRET'] = 'stm22-surface-spec-cron-secret-0123456';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();

  merchant = await new JwtAccessTokenSigner(JWT_SECRET).sign(USER_M, 'MERCHANT', seedId(5410));

  await su(async (c) => {
    await c.query("INSERT INTO tenants (id, code, name, status) VALUES ($1,$2,'Surf','ACTIVE')", [
      TENANT,
      CODE,
    ]);
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'surf@example.com','h','ACTIVE')",
      [USER_M],
    );
    await c.query(
      "INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES ($1,$2,$3,'MERCHANT','ACTIVE')",
      [MEMBERSHIP, TENANT, USER_M],
    );
    // A STORE_LOGO fixture with stored bytes, so the image route can be exercised for its
    // intended media type rather than only for its 404 path.
    await c.query(
      "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, drive_file_key, content_type, uploaded_by) VALUES ($1,$2,NULL,'STORE_LOGO','ACTIVE',$3,'image/webp',$4)",
      [LOGO_MEDIA, TENANT, LOGO_KEY, USER_M],
    );
  });

  await sharedLocalStorageDouble().store({
    key: LOGO_KEY,
    bytes: new Uint8Array([82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80]),
    contentType: 'image/webp',
  });
}, 60_000);

afterAll(async () => {
  await app?.close();
});

describe('response surface: merchant-text routes answer JSON with nosniff', () => {
  it('public catalog list routes: JSON media type and nosniff', async () => {
    expectJsonNoSniff(await http().get(`/t/${CODE}/categories`).expect(200));
    expectJsonNoSniff(await http().get(`/t/${CODE}/products`).expect(200));
  });

  it('public store profile: JSON media type and nosniff', async () => {
    await brandingPatch({ displayName: 'Surf Store', primaryColor: '#A1B2C3' }).expect(200);
    const res = await http().get(`/t/${CODE}/store-profile`).expect(200);
    expectJsonNoSniff(res);
    expect(res.body.displayName).toBe('Surf Store');
  });

  it('merchant read routes: JSON media type and nosniff', async () => {
    await brandingPatch({ displayName: 'Surf Store', primaryColor: '#A1B2C3' }).expect(200);
    expectJsonNoSniff(
      await http().get(`/t/${CODE}/merchant/categories`).set(asMerchant()).expect(200),
    );
    expectJsonNoSniff(
      await http().get(`/t/${CODE}/merchant/products`).set(asMerchant()).expect(200),
    );
    expectJsonNoSniff(
      await http().get(`/t/${CODE}/merchant/branding`).set(asMerchant()).expect(200),
    );
    expectJsonNoSniff(
      await http().get(`/t/${CODE}/merchant/store/contact`).set(asMerchant()).expect(200),
    );
  });

  it('merchant detail reads: JSON media type and nosniff, payload preserved', async () => {
    const created = await http()
      .post(`/t/${CODE}/merchant/categories`)
      .set(asMerchant())
      .send({ name: SCRIPT })
      .expect(201);
    const category = await http()
      .get(`/t/${CODE}/merchant/categories/${created.body.id as string}`)
      .set(asMerchant())
      .expect(200);
    expectJsonNoSniff(category);
    expect(category.body.name).toBe(SCRIPT);

    const product = await http()
      .post(`/t/${CODE}/merchant/products`)
      .set(asMerchant())
      .send({ name: SCRIPT, description: SVG })
      .expect(201);
    const read = await http()
      .get(`/t/${CODE}/merchant/products/${product.body.id as string}`)
      .set(asMerchant())
      .expect(200);
    expectJsonNoSniff(read);
    expect(read.body.name).toBe(SCRIPT);
    expect(read.body.description).toBe(SVG);
  });

  it('public product detail after publish: JSON media type and nosniff, payload preserved', async () => {
    const product = await http()
      .post(`/t/${CODE}/merchant/products`)
      .set(asMerchant())
      .send({ name: SVG, description: SCRIPT })
      .expect(201);
    const productId = product.body.id as string;
    // The publish gate requires one ACTIVE image (8.7), seeded directly so this test stays
    // about the response surface rather than the upload pipeline.
    await su(async (c) =>
      c.query(
        "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, content_type, uploaded_by) VALUES ($1,$2,$3,'PRODUCT_IMAGE','ACTIVE','image/webp',$4)",
        [seedId(5420), TENANT, productId, USER_M],
      ),
    );
    await http()
      .post(`/t/${CODE}/merchant/products/${productId}/publish`)
      .set(asMerchant())
      .expect(200);

    const pub = await http().get(`/t/${CODE}/products/${productId}`).expect(200);
    expectJsonNoSniff(pub);
    expect(pub.body.name).toBe(SVG);
    expect(pub.body.description).toBe(SCRIPT);
  });

  it('error envelopes are JSON with nosniff, never HTML', async () => {
    expectJsonNoSniff(
      await http().get(`/t/${CODE}/merchant/categories/not-a-uuid`).set(asMerchant()).expect(404),
    );
    expectJsonNoSniff(await brandingPatch({ displayName: 'X', primaryColor: 'red' }).expect(400));
  });

  it('logo route answers with its image media type and nosniff, never HTML', async () => {
    await brandingPatch({
      displayName: 'Surf Store',
      primaryColor: '#A1B2C3',
      logoMediaId: LOGO_MEDIA,
    }).expect(200);
    const res = await http().get(`/t/${CODE}/branding/logo`).expect(200);
    expect(res.headers['content-type']).toMatch(/^image\//);
    expect(res.headers['x-content-type-options']).toBe('nosniff');
  });
});

describe('branding display_name: plain-text JSON data contract (not HTML encoding)', () => {
  it('normal value round-trips on write, merchant read and public read', async () => {
    const written = await brandingPatch({
      displayName: 'Green Tea & Herbs',
      primaryColor: '#A1B2C3',
    }).expect(200);
    expect(written.body.displayName).toBe('Green Tea & Herbs');
    const merchantRead = await http()
      .get(`/t/${CODE}/merchant/branding`)
      .set(asMerchant())
      .expect(200);
    expect(merchantRead.body.displayName).toBe('Green Tea & Herbs');
    const pub = await http().get(`/t/${CODE}/store-profile`).expect(200);
    expect(pub.body.displayName).toBe('Green Tea & Herbs');
    expect((await storedBranding())['display_name']).toBe('Green Tea & Herbs');
  });

  it('boundary: 200 characters accepted, 201 and the empty string rejected', async () => {
    const atLimit = await brandingPatch({
      displayName: NAME_200,
      primaryColor: '#A1B2C3',
    }).expect(200);
    expect(atLimit.body.displayName).toBe(NAME_200);
    await brandingPatch({ displayName: NAME_201, primaryColor: '#A1B2C3' }).expect(400);
    await brandingPatch({ displayName: '', primaryColor: '#A1B2C3' }).expect(400);
    // The rejected writes left the accepted value in place.
    expect((await storedBranding())['display_name']).toBe(NAME_200);
  });

  it('script-shaped payload is stored and returned unchanged as data', async () => {
    const written = await brandingPatch({ displayName: SCRIPT, primaryColor: '#A1B2C3' }).expect(
      200,
    );
    expect(written.body.displayName).toBe(SCRIPT);
    expect((await storedBranding())['display_name']).toBe(SCRIPT);
    const merchantRead = await http()
      .get(`/t/${CODE}/merchant/branding`)
      .set(asMerchant())
      .expect(200);
    expect(merchantRead.body.displayName).toBe(SCRIPT);
    const pub = await http().get(`/t/${CODE}/store-profile`).expect(200);
    expect(pub.body.displayName).toBe(SCRIPT);
    // The response is JSON: the payload arrives as data inside a JSON string, and nothing in
    // this path encodes it for an HTML context. This assertion is about the data contract.
    expect(pub.headers['content-type']).toMatch(/application\/json/);
  });

  it('HTML-like payload with attribute break-out is stored and returned unchanged', async () => {
    const payload = `"><svg onload=alert(1)></svg> ${ARABIC}`;
    await brandingPatch({ displayName: payload, primaryColor: '#A1B2C3' }).expect(200);
    expect((await storedBranding())['display_name']).toBe(payload);
    const pub = await http().get(`/t/${CODE}/store-profile`).expect(200);
    expect(pub.body.displayName).toBe(payload);
  });

  it('a non-string display name is rejected and the stored value is unchanged', async () => {
    const before = (await storedBranding())['display_name'];
    await brandingPatch({ displayName: 42, primaryColor: '#A1B2C3' }).expect(400);
    await brandingPatch({ displayName: ['<script>'], primaryColor: '#A1B2C3' }).expect(400);
    expect((await storedBranding())['display_name']).toBe(before);
  });

  it('colour fields keep their format policy, so no scheme payload reaches storage', async () => {
    for (const bad of ['red', '#abc', '#A1B2C', 'javascript:alert(1)', 'rgb(1,2,3)'])
      await brandingPatch({ displayName: 'X', primaryColor: bad }).expect(400);
    const ok = await brandingPatch({ displayName: 'X', primaryColor: '#a1B2c3' }).expect(200);
    expect(ok.body.primaryColor).toBe('#a1B2c3');
  });

  it('contact channels round-trip as data and URL payloads are rejected', async () => {
    await http()
      .patch(`/t/${CODE}/merchant/store/contact`)
      .set(asMerchant())
      .send({ phone: '+201098055971', email: 'store@example.com' })
      .expect(200);
    const pub = await http().get(`/t/${CODE}/store-profile`).expect(200);
    expectJsonNoSniff(pub);
    expect(pub.body.contactDetails).toEqual({
      phone: '+201098055971',
      email: 'store@example.com',
    });
    for (const payload of ['javascript:alert(1)', 'data:text/html,<script>', 'tel:+201098055971'])
      await http()
        .patch(`/t/${CODE}/merchant/store/contact`)
        .set(asMerchant())
        .send({ phone: payload })
        .expect(400);
  });
});
