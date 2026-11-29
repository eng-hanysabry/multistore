import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * STM-22 API tests over real HTTP against real PostgreSQL with RLS on: script payloads
 * in merchant-editable text fields are stored byte-identical as inert plain text and
 * returned as JSON data (never executable HTML); malformed ids never reach SQL;
 * unknown body fields and over-length values are rejected (5.4, 8.6, 8.8 STM-22; D6).
 */

const JWT_SECRET = 'stm22-spec-secret-0123456789abcdef0123456789';

const TENANT = seedId(5200);
const USER_M = seedId(5201);
const MEMBERSHIP = seedId(5202);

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

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'stm22-spec-cron-secret-0123456789abcdef';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();

  merchant = await new JwtAccessTokenSigner(JWT_SECRET).sign(USER_M, 'MERCHANT', seedId(5203));
  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'stm22-store','S','ACTIVE')",
      [TENANT],
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'stm22m@example.com','h','ACTIVE')",
      [USER_M],
    );
    await c.query(
      "INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES ($1,$2,$3,'MERCHANT','ACTIVE')",
      [MEMBERSHIP, TENANT, USER_M],
    );
  });
}, 60_000);

afterAll(async () => {
  await app?.close();
});

describe('STM-22: script payloads are stored inert and returned as JSON data', () => {
  it('category name with <script> is stored byte-identical and returned verbatim', async () => {
    const name = '<script>alert(1)</script>';
    const created = await http()
      .post('/t/stm22-store/merchant/categories')
      .set(asMerchant())
      .send({ name })
      .expect(201);
    expect(created.headers['content-type']).toMatch(/application\/json/);
    expect(created.body.name).toBe(name);
    const id = created.body.id as string;

    const stored = await su(async (c) =>
      c.query('SELECT name FROM categories WHERE id = $1', [id]),
    );
    expect(stored.rows[0]['name']).toBe(name);

    const read = await http()
      .get(`/t/stm22-store/merchant/categories/${id}`)
      .set(asMerchant())
      .expect(200);
    expect(read.headers['content-type']).toMatch(/application\/json/);
    expect(read.body.name).toBe(name);
  });

  it('product name and description with XSS payloads are stored byte-identical', async () => {
    const name = '<img src=x onerror=alert(1)>';
    const description =
      '"><svg onload=alert(1)></svg> and the text javascript:alert(1) stays inert';
    const created = await http()
      .post('/t/stm22-store/merchant/products')
      .set(asMerchant())
      .send({ name, description })
      .expect(201);
    expect(created.body.name).toBe(name);
    expect(created.body.description).toBe(description);

    const stored = await su(async (c) =>
      c.query('SELECT name, description FROM products WHERE id = $1', [created.body.id]),
    );
    expect(stored.rows[0]['name']).toBe(name);
    expect(stored.rows[0]['description']).toBe(description);
  });

  it('public read returns the stored payload as JSON data, not HTML', async () => {
    const name = '<script>alert("pub")</script>';
    const created = await http()
      .post('/t/stm22-store/merchant/categories')
      .set(asMerchant())
      .send({ name })
      .expect(201);
    await http()
      .post(`/t/stm22-store/merchant/categories/${created.body.id}/publish`)
      .set(asMerchant())
      .expect(200);

    const pub = await http().get('/t/stm22-store/categories').expect(200);
    expect(pub.headers['content-type']).toMatch(/application\/json/);
    const found = (pub.body.items as { id: string; name: string }[]).find(
      (c) => c.id === created.body.id,
    );
    expect(found?.name).toBe(name);
  });

  it('rejects unknown body fields (5.4 whitelist)', async () => {
    const res = await http()
      .post('/t/stm22-store/merchant/categories')
      .set(asMerchant())
      .send({ name: 'ok', tenant_id: TENANT, evil: '<script>' })
      .expect(400);
    expect(res.headers['content-type']).toMatch(/application\/json/);
    expect(JSON.stringify(res.body)).not.toContain('<script>');
  });

  it('rejects over-length names with a validation error, no SQL reached', async () => {
    const res = await http()
      .post('/t/stm22-store/merchant/categories')
      .set(asMerchant())
      .send({ name: 'x'.repeat(121) })
      .expect(400);
    // Domain VALIDATION envelope or the class-validator 400 shape; JSON either way.
    const body = JSON.stringify(res.body);
    expect(body).toMatch(/VALIDATION|must be shorter|Bad Request|name/i);
  });

  it('non-UUID path ids get 404, never a SQL cast error', async () => {
    const res = await http()
      .get("/t/stm22-store/merchant/products/1'; DROP TABLE products;--")
      .set(asMerchant())
      .expect(404);
    expect(JSON.stringify(res.body)).not.toMatch(/syntax|SQL|postgres/i);
    const tables = await su(async (c) =>
      c.query(
        "SELECT count(*)::int AS n FROM information_schema.tables WHERE table_name = 'products'",
      ),
    );
    expect(tables.rows[0]['n']).toBe(1);
  });
});
