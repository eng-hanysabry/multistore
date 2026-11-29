import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { JwtAccessTokenSigner } from '../../src/modules/auth/infrastructure/jwt-access-token-signer';
import {
  applyMigration,
  appDatabaseUrl,
  poolAs,
  seedId,
  setupDatabase,
  superClient,
} from './harness';

/**
 * IP-6 Step 3 over real HTTP against real PostgreSQL with RLS on: customer favorites
 * (J4/STM-03, approved D5). Own-rows-only inside a tenant and across tenants,
 * idempotent add/remove, unpublished/deleted products never shown, guest/merchant
 * rejection, cursor pagination, malformed ids, and a DB-level RLS proof that
 * multistore_app under one customer can never see another customer's rows.
 */

const JWT_SECRET = 'favorites-spec-secret-0123456789abcdef012';

const TENANT_A = seedId(5400);
const TENANT_B = seedId(5401);
const TENANT_SUSP = seedId(5402);
const USER_C1 = seedId(5403);
const USER_C2 = seedId(5404);
const USER_M = seedId(5405);
const P1 = seedId(5406);
const P2 = seedId(5407);
const P3_DRAFT = seedId(5408);
const P_B = seedId(5409);

let app: INestApplication;
let customer1: string;
let customer2: string;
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
const asC1 = () => ({ Authorization: `Bearer ${customer1}` });
const asC2 = () => ({ Authorization: `Bearer ${customer2}` });
const asM = () => ({ Authorization: `Bearer ${merchant}` });

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261128120000_ip6_branding_and_contact');
  await applyMigration('20261128120001_ip6_favorites');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'favorites-spec-cron-secret-0123456789';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();

  const signer = new JwtAccessTokenSigner(JWT_SECRET);
  customer1 = await signer.sign(USER_C1, 'CUSTOMER', seedId(5410));
  customer2 = await signer.sign(USER_C2, 'CUSTOMER', seedId(5411));
  merchant = await signer.sign(USER_M, 'MERCHANT', seedId(5412));

  await su(async (c) => {
    await c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'fav-a','A','ACTIVE'),($2,'fav-b','B','ACTIVE'),($3,'fav-susp','S','SUSPENDED')",
      [TENANT_A, TENANT_B, TENANT_SUSP],
    );
    await c.query(
      "INSERT INTO users (id, email, password_hash, status) VALUES ($1,'c1@example.com','h','ACTIVE'),($2,'c2@example.com','h','ACTIVE'),($3,'fm@example.com','h','ACTIVE')",
      [USER_C1, USER_C2, USER_M],
    );
    await c.query(
      "INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES ($1,$2,$3,'MERCHANT','ACTIVE')",
      [seedId(5413), TENANT_A, USER_M],
    );
    await c.query(
      "INSERT INTO products (id, tenant_id, name, description, price_amount, price_currency, status, created_by) VALUES ($1,$2,'p1','d1',10,'EGP','DRAFT',$4),($5,$2,'p2','d2',20,'EGP','DRAFT',$4),($6,$2,'p3-draft',NULL,NULL,NULL,'DRAFT',$4),($7,$3,'pb',NULL,NULL,NULL,'DRAFT',$4)",
      [P1, TENANT_A, TENANT_B, USER_M, P2, P3_DRAFT, P_B],
    );
    // Publish requires an ACTIVE PRODUCT_IMAGE (DB trigger); seed media, then publish.
    await c.query(
      "INSERT INTO media_assets (id, tenant_id, product_id, kind, status, content_type, uploaded_by) VALUES ($1,$2,$3,'PRODUCT_IMAGE','ACTIVE','image/webp',$4),($5,$2,$6,'PRODUCT_IMAGE','ACTIVE','image/webp',$4),($7,$8,$9,'PRODUCT_IMAGE','ACTIVE','image/webp',$4)",
      [seedId(5414), TENANT_A, P1, USER_M, seedId(5415), P2, seedId(5416), TENANT_B, P_B],
    );
    await c.query(
      "UPDATE products SET status = 'PUBLISHED', published_at = now() WHERE id = ANY($1::uuid[])",
      [[P1, P2, P_B]],
    );
  });
}, 60_000);

afterAll(async () => {
  await app?.close();
});

describe('favorites auth boundary (approved D5: CUSTOMER only)', () => {
  it('guest gets 401 on all three routes', async () => {
    await http().get('/t/fav-a/me/favorites').expect(401);
    await http().put(`/t/fav-a/me/favorites/${P1}`).expect(401);
    await http().delete(`/t/fav-a/me/favorites/${P1}`).expect(401);
  });

  it('merchant gets 403 on all three routes (no merchant visibility, D5)', async () => {
    await http().get('/t/fav-a/me/favorites').set(asM()).expect(403);
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asM()).expect(403);
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asM()).expect(403);
  });

  it('suspended tenant is 404 even for a valid customer', async () => {
    await http().get('/t/fav-susp/me/favorites').set(asC1()).expect(404);
  });
});

describe('favorites add/list/remove (J4)', () => {
  it('add returns 200 and the row appears in the customer list with product fields', async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);
    const res = await http().get('/t/fav-a/me/favorites').set(asC1()).expect(200);
    expect(res.headers['cache-control']).toMatch(/no-store/);
    expect(res.body.items).toHaveLength(1);
    expect(res.body.items[0].productId).toBe(P1);
    expect(res.body.items[0].name).toBe('p1');
    expect(res.body.items[0].priceAmount).toBe('10.000');
    expect(res.body.nextCursor).toBeNull();
  });

  it('add is idempotent: a repeat PUT is 200 and the row stays single', async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);
    const rows = await su((c) =>
      c.query('SELECT count(*)::int AS n FROM favorites WHERE user_id = $1 AND product_id = $2', [
        USER_C1,
        P1,
      ]),
    );
    expect(rows.rows[0].n).toBe(1);
  });

  it('add of an unpublished product is 404, indistinguishable from unknown', async () => {
    const draft = await http().put(`/t/fav-a/me/favorites/${P3_DRAFT}`).set(asC1()).expect(404);
    const unknown = await http()
      .put('/t/fav-a/me/favorites/99999999-9999-4999-8999-999999999999')
      .set(asC1())
      .expect(404);
    // Identical apart from the per-request id, which differs by design.
    const strip = (b: Record<string, unknown>) => ({ code: b['code'], message: b['message'] });
    expect(strip(draft.body as Record<string, unknown>)).toEqual(
      strip(unknown.body as Record<string, unknown>),
    );
  });

  it("add of another tenant's product is 404", async () => {
    await http().put(`/t/fav-a/me/favorites/${P_B}`).set(asC1()).expect(404);
  });

  it('a non-UUID product id is 404, never a validator message', async () => {
    const res = await http().put('/t/fav-a/me/favorites/not-a-uuid').set(asC1()).expect(404);
    expect(res.body.code).toBe('NOT_FOUND');
  });

  it('remove is idempotent: 204 on an existing row, 204 again when it is gone', async () => {
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
    const res = await http().get('/t/fav-a/me/favorites').set(asC1()).expect(200);
    expect(res.body.items).toHaveLength(0);
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
  });

  it('remove of a never-favorited published product is still 204', async () => {
    await http().delete(`/t/fav-a/me/favorites/${P2}`).set(asC1()).expect(204);
  });
});

describe('per-customer isolation inside one tenant (RLS)', () => {
  it("customer2 never sees customer1's favorite; delete attempts cannot reach it", async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);

    const list2 = await http().get('/t/fav-a/me/favorites').set(asC2()).expect(200);
    expect(list2.body.items).toHaveLength(0);

    // Same-tenant, other customer's row: 204-shaped but nothing happens.
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC2()).expect(204);
    const rows = await su((c) =>
      c.query('SELECT count(*)::int AS n FROM favorites WHERE user_id = $1 AND product_id = $2', [
        USER_C1,
        P1,
      ]),
    );
    expect(rows.rows[0].n).toBe(1);

    // DB-level proof: as multistore_app with customer2's context, the row is invisible.
    const pool = poolAs('multistore_app');
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      await c.query(`SELECT set_config('app.role', 'CUSTOMER', true)`);
      await c.query(`SELECT set_config('app.tenant_id', $1, true)`, [TENANT_A]);
      await c.query(`SELECT set_config('app.user_id', $1, true)`, [USER_C2]);
      const seen = await c.query('SELECT count(*)::int AS n FROM favorites');
      expect(seen.rows[0].n).toBe(0);
      await c.query('ROLLBACK');
    } finally {
      c.release();
      await pool.end();
    }
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
  });
});

describe('cross-tenant isolation', () => {
  it('a favorite in tenant A is invisible and unwritable from tenant B', async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);

    const listB = await http().get('/t/fav-b/me/favorites').set(asC1()).expect(200);
    expect(listB.body.items).toHaveLength(0);

    await http().delete(`/t/fav-b/me/favorites/${P1}`).set(asC1()).expect(204);
    const rows = await su((c) =>
      c.query('SELECT count(*)::int AS n FROM favorites WHERE tenant_id = $1 AND product_id = $2', [
        TENANT_A,
        P1,
      ]),
    );
    expect(rows.rows[0].n).toBe(1);
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
  });
});

describe('published-set semantics and pagination', () => {
  it('a product that leaves PUBLISHED drops out of the list (row kept, never shown)', async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);
    await su((c) =>
      c.query("UPDATE products SET status = 'DRAFT', published_at = NULL WHERE id = $1", [P1]),
    );
    const res = await http().get('/t/fav-a/me/favorites').set(asC1()).expect(200);
    expect(res.body.items).toHaveLength(0);
    await su((c) =>
      c.query("UPDATE products SET status = 'PUBLISHED', published_at = now() WHERE id = $1", [P1]),
    );
    const back = await http().get('/t/fav-a/me/favorites').set(asC1()).expect(200);
    expect(back.body.items).toHaveLength(1);
    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
  });

  it('limit + cursor walk both pages without overlap', async () => {
    await http().put(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(200);
    await new Promise((r) => setTimeout(r, 5));
    await http().put(`/t/fav-a/me/favorites/${P2}`).set(asC1()).expect(200);

    const p1 = await http().get('/t/fav-a/me/favorites?limit=1').set(asC1()).expect(200);
    expect(p1.body.items).toHaveLength(1);
    expect(p1.body.nextCursor).not.toBeNull();
    const p2 = await http()
      .get(`/t/fav-a/me/favorites?limit=1&cursor=${encodeURIComponent(p1.body.nextCursor)}`)
      .set(asC1())
      .expect(200);
    expect(p2.body.items).toHaveLength(1);
    expect(p2.body.nextCursor).toBeNull();
    const ids = [p1.body.items[0].productId, p2.body.items[0].productId].sort();
    expect(ids).toEqual([P1, P2].sort());

    await http().get('/t/fav-a/me/favorites?limit=0').set(asC1()).expect(400);
    await http().get('/t/fav-a/me/favorites?limit=51').set(asC1()).expect(400);
    await http().get('/t/fav-a/me/favorites?cursor=%%%bad%%%').set(asC1()).expect(400);

    await http().delete(`/t/fav-a/me/favorites/${P1}`).set(asC1()).expect(204);
    await http().delete(`/t/fav-a/me/favorites/${P2}`).set(asC1()).expect(204);
  });
});
