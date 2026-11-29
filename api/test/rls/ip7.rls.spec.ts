import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import request from 'supertest';
import sharp from 'sharp';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * IP-7 backend prerequisites over real HTTP on PostgreSQL with RLS on:
 * B1 merchant session mode, B2 GET /me/merchant/tenants, B4 store logo upload and
 * delete, and the D-9 published-product media matrix (record only, no behavior change).
 * Storage is the local test double. No real Supabase, Drive or Vercel.
 */

const JWT_SECRET = 'ip7-http-spec-secret-0123456789abcdef0123';
const PW = 'pw-12345';
const TENANT_A = seedId(7010);
const TENANT_B = seedId(7011);
const TENANT_C = seedId(7012);
const TENANT_SUSP = seedId(7013);

let app: INestApplication;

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
const bearer = (t: string) => ({ Authorization: `Bearer ${t}` });

const png = (w: number, h: number, r = 10): Promise<Buffer> =>
  sharp({ create: { width: w, height: h, channels: 3, background: { r, g: 90, b: 160 } } })
    .png()
    .toBuffer();

const lastCode = async (): Promise<string> => {
  const body = await su(
    async (c) =>
      (await c.query('SELECT body_text FROM email_outbox ORDER BY created_at DESC LIMIT 1')).rows[0]
        ?.body_text as string,
  );
  return /code is (\d{6})/.exec(body)?.[1] ?? '';
};

/** Registers and verifies a user through the real flow; returns the user id. */
const makeUser = async (email: string): Promise<string> => {
  await http().post('/auth/register').send({ email, password: PW }).expect(201);
  const code = await lastCode();
  await http().post('/auth/verify-email').send({ email, code }).expect(200);
  return su(
    async (c) =>
      (await c.query('SELECT id FROM users WHERE email = $1', [email])).rows[0].id as string,
  );
};

const member = (tenantId: string, userId: string, status = 'ACTIVE', role = 'MERCHANT') =>
  su((c) =>
    c.query(
      'INSERT INTO memberships (id, tenant_id, user_id, role, status) VALUES (gen_random_uuid(),$1,$2,$3,$4)',
      [tenantId, userId, role, status],
    ),
  );

const login = (email: string, mode?: string) =>
  http()
    .post('/auth/login')
    .send(mode ? { email, password: PW, mode } : { email, password: PW });

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261128120000_ip6_branding_and_contact');
  await applyMigration('20261128120001_ip6_favorites');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'ip7-spec-cron-secret-0123456789abcdef01';
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
  await su((c) =>
    c.query(
      "INSERT INTO tenants (id, code, name, status) VALUES ($1,'ip7-alpha','Zeta Shop','ACTIVE'),($2,'ip7-beta','alpha Store','ACTIVE'),($3,'ip7-gamma','Gamma','ACTIVE'),($4,'ip7-susp','Susp','SUSPENDED')",
      [TENANT_A, TENANT_B, TENANT_C, TENANT_SUSP],
    ),
  );
}, 90_000);

afterAll(async () => {
  await app?.close();
});

describe('B1: merchant session mode', () => {
  it('default login stays CUSTOMER, even for a user with an active merchant membership', async () => {
    const id = await makeUser('b1-default@example.com');
    await member(TENANT_A, id);
    const res = await login('b1-default@example.com').expect(200);
    expect(res.body.role).toBe('CUSTOMER');
    const row = await su(
      async (c) =>
        (
          await c.query(
            'SELECT mode FROM sessions WHERE user_id = $1 ORDER BY created_at DESC LIMIT 1',
            [id],
          )
        ).rows[0].mode as string,
    );
    expect(row).toBe('CUSTOMER');
    await http().get('/me/merchant/tenants').set(bearer(res.body.accessToken)).expect(403);
  });

  it('explicit CUSTOMER mode behaves like the default', async () => {
    const res = await login('b1-default@example.com', 'CUSTOMER').expect(200);
    expect(res.body.role).toBe('CUSTOMER');
  });

  it('MERCHANT mode with an active membership issues a MERCHANT session and token', async () => {
    const res = await login('b1-default@example.com', 'MERCHANT').expect(200);
    expect(res.body.role).toBe('MERCHANT');
    const list = await http()
      .get('/me/merchant/tenants')
      .set(bearer(res.body.accessToken))
      .expect(200);
    expect(list.body).toHaveLength(1);
  });

  it('MERCHANT mode without a membership is the generic INVALID_CREDENTIALS 401', async () => {
    await makeUser('b1-plain@example.com');
    const noMember = await login('b1-plain@example.com', 'MERCHANT').expect(401);
    const wrongPw = await http()
      .post('/auth/login')
      .send({ email: 'b1-plain@example.com', password: 'wrong-pw-1', mode: 'MERCHANT' })
      .expect(401);
    const unknown = await login('nobody-b1@example.com', 'MERCHANT').expect(401);
    const strip = (b: Record<string, unknown>) => ({ code: b['code'], message: b['message'] });
    expect(strip(noMember.body)).toEqual(strip(wrongPw.body));
    expect(strip(noMember.body)).toEqual(strip(unknown.body));
    expect(noMember.body.code).toBe('INVALID_CREDENTIALS');
    const n = await su(
      async (c) =>
        (
          await c.query(
            "SELECT count(*)::int AS n FROM sessions s JOIN users u ON u.id=s.user_id WHERE u.email='b1-plain@example.com' AND s.mode='MERCHANT'",
          )
        ).rows[0].n as number,
    );
    expect(n).toBe(0);
  });

  it('MERCHANT mode with only REVOKED memberships is refused', async () => {
    const a = await makeUser('b1-inactive@example.com');
    await member(TENANT_A, a, 'REVOKED');
    await login('b1-inactive@example.com', 'MERCHANT').expect(401);
  });

  it('unknown mode values are rejected with 400', async () => {
    await login('b1-default@example.com', 'ADMIN').expect(400);
    await login('b1-default@example.com', 'merchant').expect(400);
  });

  it('refresh keeps the MERCHANT role and rotates the token', async () => {
    const l = await login('b1-default@example.com', 'MERCHANT').expect(200);
    const r = await http()
      .post('/auth/refresh')
      .send({ refreshToken: l.body.refreshToken })
      .expect(200);
    expect(r.body.role).toBe('MERCHANT');
    expect(r.body.refreshToken).not.toEqual(l.body.refreshToken);
    await http().get('/me/merchant/tenants').set(bearer(r.body.accessToken)).expect(200);
  });

  it('refresh of a CUSTOMER session stays CUSTOMER', async () => {
    const l = await login('b1-default@example.com').expect(200);
    const r = await http()
      .post('/auth/refresh')
      .send({ refreshToken: l.body.refreshToken })
      .expect(200);
    expect(r.body.role).toBe('CUSTOMER');
  });

  it('refresh fails with TOKEN_INVALID after the membership is revoked, without revoking the session', async () => {
    const id = await makeUser('b1-revoke@example.com');
    await member(TENANT_A, id);
    const l = await login('b1-revoke@example.com', 'MERCHANT').expect(200);
    await su((c) => c.query("UPDATE memberships SET status='REVOKED' WHERE user_id=$1", [id]));
    const r = await http()
      .post('/auth/refresh')
      .send({ refreshToken: l.body.refreshToken })
      .expect(401);
    expect(r.body.code).toBe('TOKEN_INVALID');
    const s = await su(
      async (c) =>
        (
          await c.query(
            'SELECT revoked_at, revoked_reason FROM sessions WHERE user_id=$1 AND mode=$2',
            [id, 'MERCHANT'],
          )
        ).rows[0],
    );
    expect(s.revoked_at).toBeNull();
    expect(s.revoked_reason).toBeNull();
    // restoring the membership makes the same refresh token usable again
    await su((c) => c.query("UPDATE memberships SET status='ACTIVE' WHERE user_id=$1", [id]));
    await http().post('/auth/refresh').send({ refreshToken: l.body.refreshToken }).expect(200);
  });

  it('a legacy session row (default mode) refreshes as CUSTOMER', async () => {
    const id = await makeUser('b1-legacy@example.com');
    const l = await login('b1-legacy@example.com').expect(200);
    await su((c) => c.query('UPDATE sessions SET mode = DEFAULT WHERE user_id=$1', [id]));
    const r = await http()
      .post('/auth/refresh')
      .send({ refreshToken: l.body.refreshToken })
      .expect(200);
    expect(r.body.role).toBe('CUSTOMER');
  });

  it('reuse detection still revokes a MERCHANT session', async () => {
    const l = await login('b1-default@example.com', 'MERCHANT').expect(200);
    await http().post('/auth/refresh').send({ refreshToken: l.body.refreshToken }).expect(200);
    await http().post('/auth/refresh').send({ refreshToken: l.body.refreshToken }).expect(401);
  });

  it('the DB constraint rejects a session mode outside CUSTOMER/MERCHANT', async () => {
    await expect(
      su((c) =>
        c.query(
          "INSERT INTO sessions (id, user_id, mode) SELECT gen_random_uuid(), id, 'ADMIN' FROM users LIMIT 1",
        ),
      ),
    ).rejects.toThrow();
  });
});

describe('B2: GET /me/merchant/tenants', () => {
  let tokenMulti: string;
  let tokenSingle: string;
  let tokenNone: string;

  beforeAll(async () => {
    const multi = await makeUser('b2-multi@example.com');
    await member(TENANT_A, multi);
    await member(TENANT_B, multi);
    await member(TENANT_C, multi, 'REVOKED');
    await member(TENANT_SUSP, multi);
    const single = await makeUser('b2-single@example.com');
    await member(TENANT_C, single);
    tokenMulti = (await login('b2-multi@example.com', 'MERCHANT').expect(200)).body.accessToken;
    tokenSingle = (await login('b2-single@example.com', 'MERCHANT').expect(200)).body.accessToken;
    await makeUser('b2-none@example.com');
    tokenNone = (await login('b2-none@example.com').expect(200)).body.accessToken;
  }, 60_000);

  it('returns only own ACTIVE memberships on ACTIVE tenants, ordered by name', async () => {
    const res = await http().get('/me/merchant/tenants').set(bearer(tokenMulti)).expect(200);
    expect(res.body).toEqual([
      { tenantCode: 'ip7-beta', name: 'alpha Store', status: 'ACTIVE' },
      { tenantCode: 'ip7-alpha', name: 'Zeta Shop', status: 'ACTIVE' },
    ]);
    expect(res.headers['cache-control']).toMatch(/no-store/);
  });

  it('does not leak another merchant tenants, ids, roles or members', async () => {
    const res = await http().get('/me/merchant/tenants').set(bearer(tokenSingle)).expect(200);
    expect(res.body).toEqual([{ tenantCode: 'ip7-gamma', name: 'Gamma', status: 'ACTIVE' }]);
    const text = JSON.stringify(res.body);
    for (const banned of [TENANT_A, TENANT_C, 'userId', 'user_id', 'role', 'email', 'membership']) {
      expect(text).not.toContain(banned);
    }
  });

  it('is 401 without a token and 403 for a customer token', async () => {
    await http().get('/me/merchant/tenants').expect(401);
    await http().get('/me/merchant/tenants').set(bearer(tokenNone)).expect(403);
    await http().get('/me/merchant/tenants').set(bearer('garbage')).expect(401);
  });

  it('rejects write methods on the route', async () => {
    for (const m of ['post', 'patch', 'delete', 'put'] as const) {
      const res = await http()[m]('/me/merchant/tenants').set(bearer(tokenMulti));
      expect([404, 405]).toContain(res.status);
    }
  });

  it('ignores a tenant header or query and still lists only own tenants', async () => {
    const res = await http()
      .get('/me/merchant/tenants?tenantCode=ip7-alpha')
      .set({ ...bearer(tokenSingle), 'X-Tenant-Code': 'ip7-alpha' })
      .expect(200);
    expect(res.body).toHaveLength(1);
    expect(res.body[0].tenantCode).toBe('ip7-gamma');
  });

  it('direct RLS: a merchant-role connection sees only its own tenants and no memberships of others', async () => {
    const rows = await su(async (c) => {
      const multi = (await c.query("SELECT id FROM users WHERE email='b2-multi@example.com'"))
        .rows[0].id;
      await c.query('BEGIN');
      await c.query('SET LOCAL ROLE multistore_app');
      await c.query(
        "SELECT set_config('app.role','MERCHANT',true), set_config('app.user_id',$1,true), set_config('app.tenant_id','',true)",
        [multi],
      );
      const t = (await c.query('SELECT code FROM tenants ORDER BY code')).rows.map((r) => r.code);
      const m = (await c.query('SELECT count(*)::int AS n FROM memberships')).rows[0].n;
      await c.query('ROLLBACK');
      return { t, m };
    });
    expect(rows.t).toEqual(['ip7-alpha', 'ip7-beta']);
    expect(rows.m).toBe(4);
  });

  it('direct RLS: with no user or an anonymous role, no tenants are visible through the new policy', async () => {
    const t = await su(async (c) => {
      await c.query('BEGIN');
      await c.query('SET LOCAL ROLE multistore_app');
      await c.query(
        "SELECT set_config('app.role','CUSTOMER',true), set_config('app.user_id','',true), set_config('app.tenant_id','',true)",
      );
      const n = (await c.query('SELECT count(*)::int AS n FROM tenants')).rows[0].n;
      await c.query('ROLLBACK');
      return n;
    });
    expect(t).toBe(0);
  });
});

describe('B4: store logo upload and delete', () => {
  let tokenA: string;
  let tokenB: string;
  let tokenCust: string;
  const logoUrl = '/t/ip7-alpha/merchant/branding/logo';
  const setBranding = () =>
    http()
      .patch('/t/ip7-alpha/merchant/branding')
      .set(bearer(tokenA))
      .send({ displayName: 'Zeta', primaryColor: '#A1B2C3', secondaryColor: null })
      .expect(200);
  const pointer = () =>
    su(
      async (c) =>
        (await c.query('SELECT logo_media_id FROM store_branding WHERE tenant_id=$1', [TENANT_A]))
          .rows[0]?.logo_media_id as string | null,
    );
  const logoRows = (tenant = TENANT_A) =>
    su(
      async (c) =>
        (
          await c.query(
            "SELECT count(*)::int AS n FROM media_assets WHERE tenant_id=$1 AND kind='STORE_LOGO'",
            [tenant],
          )
        ).rows[0].n as number,
    );

  beforeAll(async () => {
    tokenA = (await login('b2-multi@example.com', 'MERCHANT').expect(200)).body.accessToken;
    tokenB = (await login('b2-single@example.com', 'MERCHANT').expect(200)).body.accessToken;
    tokenCust = (await login('b2-none@example.com').expect(200)).body.accessToken;
  });

  it('is BRANDING_REQUIRED (409) while no branding row exists, and creates nothing', async () => {
    const res = await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', await png(400, 400), 'logo.png')
      .expect(409);
    expect(res.body.code).toBe('BRANDING_REQUIRED');
    expect(await logoRows()).toBe(0);
  });

  it('uploads a logo: 201, safe body, row + pointer, public GET serves it', async () => {
    await setBranding();
    const res = await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', await png(400, 400), 'secret-name.png')
      .expect(201);
    expect(res.body.logoUrl).toBe('/t/ip7-alpha/branding/logo');
    const body = JSON.stringify(res.body);
    for (const banned of [
      'secret-name',
      'drive',
      'variants',
      '/original/',
      'storage',
      '.webp',
      TENANT_A,
    ]) {
      expect(body).not.toContain(banned);
    }
    expect(await logoRows()).toBe(1);
    expect(await pointer()).not.toBeNull();
    const pub = await http().get('/t/ip7-alpha/branding/logo').expect(200);
    expect(pub.headers['content-type']).toMatch(/image\/webp/);
    expect(pub.headers['cache-control']).toMatch(/public/);
  });

  it('replace swaps the pointer, keeps one row, and the public URL serves the new bytes', async () => {
    const before = await http().get('/t/ip7-alpha/branding/logo').expect(200);
    const oldPointer = await pointer();
    await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', await png(300, 200, 200), 'b.png')
      .expect(201);
    const newPointer = await pointer();
    expect(newPointer).not.toBe(oldPointer);
    expect(await logoRows()).toBe(1);
    const after = await http().get('/t/ip7-alpha/branding/logo').expect(200);
    expect(Buffer.compare(before.body as Buffer, after.body as Buffer)).not.toBe(0);
  });

  it('rejects customers (403), anonymous (401) and merchants of another tenant (403/404)', async () => {
    const img = await png(100, 100);
    await http().post(logoUrl).attach('file', img, 'x.png').expect(401);
    await http().post(logoUrl).set(bearer(tokenCust)).attach('file', img, 'x.png').expect(403);
    const cross = await http().post(logoUrl).set(bearer(tokenB)).attach('file', img, 'x.png');
    expect([403, 404]).toContain(cross.status);
    await http().delete(logoUrl).set(bearer(tokenB)).expect(cross.status);
    expect(await logoRows(TENANT_C)).toBe(0);
    expect(await logoRows()).toBe(1);
  });

  it('rejects forged fields, wrong parts, bad MIME, corrupt files and oversize', async () => {
    const img = await png(100, 100);
    await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .field('tenant_id', TENANT_B)
      .attach('file', img, 'x.png')
      .expect(400);
    await http().post(logoUrl).set(bearer(tokenA)).attach('image', img, 'x.png').expect(400);
    await http().post(logoUrl).set(bearer(tokenA)).expect(400);
    await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', Buffer.from('not an image at all'), 'x.png')
      .expect(400);
    await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"/>'), 'x.svg')
      .expect(400);
    const big = await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', Buffer.alloc(5 * 1024 * 1024 + 1024, 1), 'big.png');
    expect([400, 413]).toContain(big.status);
    expect(await logoRows()).toBe(1);
  });

  it('rejects over-dimension images', async () => {
    const huge = await sharp({
      create: { width: 9000, height: 9000, channels: 3, background: '#fff' },
    })
      .png({ compressionLevel: 9 })
      .toBuffer();
    const res = await http().post(logoUrl).set(bearer(tokenA)).attach('file', huge, 'h.png');
    expect([400, 413]).toContain(res.status);
    expect(await logoRows()).toBe(1);
  });

  it('the same Idempotency-Key replays; a different body with the same key conflicts', async () => {
    const img = await png(120, 120, 40);
    const a = await http()
      .post(logoUrl)
      .set({ ...bearer(tokenA), 'Idempotency-Key': 'ip7-logo-key-1' })
      .attach('file', img, 'a.png')
      .expect(201);
    const p1 = await pointer();
    const b = await http()
      .post(logoUrl)
      .set({ ...bearer(tokenA), 'Idempotency-Key': 'ip7-logo-key-1' })
      .attach('file', img, 'a.png')
      .expect(201);
    expect(b.body).toEqual(a.body);
    expect(await pointer()).toBe(p1);
    expect(await logoRows()).toBe(1);
    await http()
      .post(logoUrl)
      .set({ ...bearer(tokenA), 'Idempotency-Key': 'ip7-logo-key-1' })
      .attach('file', await png(121, 121, 41), 'a.png')
      .expect(409);
  });

  it('DB failure after storage (pointer update blocked) leaves the old logo and no extra rows', async () => {
    const before = await pointer();
    await su((c) =>
      c.query(
        "CREATE OR REPLACE FUNCTION ip7_block_logo() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'blocked'; END $$; CREATE TRIGGER ip7_block BEFORE UPDATE ON store_branding FOR EACH ROW EXECUTE FUNCTION ip7_block_logo();",
      ),
    );
    const res = await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', await png(150, 150, 90), 'f.png');
    await su((c) =>
      c.query('DROP TRIGGER ip7_block ON store_branding; DROP FUNCTION ip7_block_logo();'),
    );
    expect(res.status).toBeGreaterThanOrEqual(500);
    expect(JSON.stringify(res.body)).not.toMatch(/blocked|trigger|store_branding/);
    expect(await pointer()).toBe(before);
    expect(await logoRows()).toBe(1);
    await http().get('/t/ip7-alpha/branding/logo').expect(200);
  });

  it('delete clears the pointer and row, is idempotent, and public GET becomes 404', async () => {
    await http().delete(logoUrl).set(bearer(tokenA)).expect(204);
    expect(await pointer()).toBeNull();
    expect(await logoRows()).toBe(0);
    await http().get('/t/ip7-alpha/branding/logo').expect(404);
    await http().delete(logoUrl).set(bearer(tokenA)).expect(204);
    await http().delete(logoUrl).set(bearer(tokenCust)).expect(403);
    await http().delete(logoUrl).expect(401);
  });

  it('logo delete does not touch product media', async () => {
    const prod = await http()
      .post('/t/ip7-alpha/merchant/products')
      .set(bearer(tokenA))
      .send({ name: 'Chair', priceAmount: 10, priceCurrency: 'EGP' })
      .expect(201);
    await http()
      .post(`/t/ip7-alpha/merchant/products/${prod.body.id as string}/media`)
      .set(bearer(tokenA))
      .attach('file', await png(300, 300), 'p.png')
      .expect(201);
    await http()
      .post(logoUrl)
      .set(bearer(tokenA))
      .attach('file', await png(100, 100), 'l.png')
      .expect(201);
    await http().delete(logoUrl).set(bearer(tokenA)).expect(204);
    const n = await su(
      async (c) =>
        (
          await c.query(
            "SELECT count(*)::int AS n FROM media_assets WHERE kind='PRODUCT_IMAGE' AND status='ACTIVE' AND tenant_id=$1",
            [TENANT_A],
          )
        ).rows[0].n as number,
    );
    expect(n).toBe(1);
  });
});

describe('D-9: media on Draft vs Published products (approved: block upload and replace when PUBLISHED)', () => {
  let token: string;
  let other: string;
  const base = '/t/ip7-alpha/merchant/products';

  beforeAll(async () => {
    token = (await login('b2-multi@example.com', 'MERCHANT').expect(200)).body.accessToken;
    other = (await login('b2-single@example.com', 'MERCHANT').expect(200)).body.accessToken;
  });

  const mk = async (publish: boolean) => {
    const p = await http()
      .post(base)
      .set(bearer(token))
      .send({ name: publish ? 'Pub' : 'Draft', priceAmount: 10, priceCurrency: 'EGP' })
      .expect(201);
    const pid = p.body.id as string;
    const up = await http()
      .post(`${base}/${pid}/media`)
      .set(bearer(token))
      .attach('file', await png(300, 300), 'a.png')
      .expect(201);
    if (publish) await http().post(`${base}/${pid}/publish`).set(bearer(token)).expect(200);
    return { pid, mid: up.body.id as string };
  };
  const snapshot = (pid: string) =>
    su(async (c) => {
      const media = (
        await c.query(
          'SELECT id, status, drive_file_key, variants::text AS variants, width_px, height_px, updated_at FROM media_assets WHERE product_id=$1 ORDER BY id',
          [pid],
        )
      ).rows;
      const product = (await c.query('SELECT status FROM products WHERE id=$1', [pid])).rows[0]
        .status as string;
      return JSON.stringify({ product, media });
    });
  const imageBytes = async (pid: string, mid: string) =>
    (await http().get(`/t/ip7-alpha/products/${pid}/media/${mid}/image?size=thumb`).expect(200))
      .body as Buffer;

  it('Draft upload 201, Draft replace 200, Draft delete 204', async () => {
    const { pid, mid } = await mk(false);
    await http()
      .post(`${base}/${pid}/media`)
      .set(bearer(token))
      .attach('file', await png(200, 200, 77), 'b.png')
      .expect(201);
    await http()
      .post(`${base}/${pid}/media/${mid}/replace`)
      .set(bearer(token))
      .attach('file', await png(200, 200, 99), 'c.png')
      .expect(200);
    await http().delete(`${base}/${pid}/media/${mid}`).set(bearer(token)).expect(204);
  });

  it('Published upload is 409 MEDIA_ON_PUBLISHED_PRODUCT and changes no row, object or public image', async () => {
    const { pid, mid } = await mk(true);
    const before = await snapshot(pid);
    const bytes = await imageBytes(pid, mid);
    const res = await http()
      .post(`${base}/${pid}/media`)
      .set(bearer(token))
      .attach('file', await png(200, 200, 77), 'b.png')
      .expect(409);
    expect(res.body.code).toBe('MEDIA_ON_PUBLISHED_PRODUCT');
    expect(await snapshot(pid)).toBe(before);
    expect(Buffer.compare(await imageBytes(pid, mid), bytes)).toBe(0);
  });

  it('Published replace is 409 MEDIA_ON_PUBLISHED_PRODUCT and the live image is unchanged', async () => {
    const { pid, mid } = await mk(true);
    const before = await snapshot(pid);
    const bytes = await imageBytes(pid, mid);
    const res = await http()
      .post(`${base}/${pid}/media/${mid}/replace`)
      .set(bearer(token))
      .attach('file', await png(200, 200, 99), 'c.png')
      .expect(409);
    expect(res.body.code).toBe('MEDIA_ON_PUBLISHED_PRODUCT');
    expect(await snapshot(pid)).toBe(before);
    expect(Buffer.compare(await imageBytes(pid, mid), bytes)).toBe(0);
  });

  it('Published delete is 409 MEDIA_ON_PUBLISHED_PRODUCT', async () => {
    const { pid, mid } = await mk(true);
    const before = await snapshot(pid);
    const res = await http().delete(`${base}/${pid}/media/${mid}`).set(bearer(token)).expect(409);
    expect(res.body.code).toBe('MEDIA_ON_PUBLISHED_PRODUCT');
    expect(await snapshot(pid)).toBe(before);
  });

  it('the approved path works: unpublish, replace, publish again', async () => {
    const { pid, mid } = await mk(true);
    await http().post(`${base}/${pid}/unpublish`).set(bearer(token)).expect(200);
    await http()
      .post(`${base}/${pid}/media/${mid}/replace`)
      .set(bearer(token))
      .attach('file', await png(250, 250, 5), 'd.png')
      .expect(200);
    await http().post(`${base}/${pid}/publish`).set(bearer(token)).expect(200);
  });

  it('a retried or differently routed request cannot bypass the block', async () => {
    const { pid, mid } = await mk(true);
    const img = await png(200, 200, 33);
    for (let i = 0; i < 2; i++) {
      await http()
        .post(`${base}/${pid}/media`)
        .set({ ...bearer(token), 'Idempotency-Key': 'ip7-d9-key' })
        .attach('file', img, 'e.png')
        .expect(409);
    }
    await http()
      .post(`${base}/${pid}/media/${mid}/replace?x=1`)
      .set(bearer(token))
      .attach('file', img, 'e.png')
      .expect(409);
  });

  it('race: publish and replace fired together never leave a replaced image on a published product', async () => {
    for (let i = 0; i < 4; i++) {
      const { pid, mid } = await mk(false);
      const before = await imageBytesAny(token, pid, mid);
      const [rep, pub] = await Promise.all([
        http()
          .post(`${base}/${pid}/media/${mid}/replace`)
          .set(bearer(token))
          .attach('file', await png(260, 260, 150 + i), 'r.png'),
        http().post(`${base}/${pid}/publish`).set(bearer(token)),
      ]);
      const state = await snapshot(pid);
      if (rep.status === 200) {
        // replace won: it committed before the product became PUBLISHED
        expect(pub.status).toBe(200);
      } else {
        expect(rep.status).toBe(409);
        expect(rep.body.code).toBe('MEDIA_ON_PUBLISHED_PRODUCT');
        expect(Buffer.compare(await imageBytesAny(token, pid, mid), before)).toBe(0);
      }
      expect(JSON.parse(state).product).toBe('PUBLISHED');
    }
  });

  it('another merchant cannot reach these media endpoints (no cross-tenant effect)', async () => {
    const { pid, mid } = await mk(true);
    const before = await snapshot(pid);
    const img = await png(100, 100);
    for (const r of [
      http().post(`${base}/${pid}/media`).set(bearer(other)).attach('file', img, 'x.png'),
      http()
        .post(`${base}/${pid}/media/${mid}/replace`)
        .set(bearer(other))
        .attach('file', img, 'x.png'),
    ]) {
      const res = await r;
      expect([403, 404]).toContain(res.status);
      expect(res.body.code).not.toBe('MEDIA_ON_PUBLISHED_PRODUCT');
    }
    expect(await snapshot(pid)).toBe(before);
  });
});

async function imageBytesAny(token: string, pid: string, mid: string): Promise<Buffer> {
  return (
    await http()
      .get(`/t/ip7-alpha/products/${pid}/media/${mid}/image?size=thumb`)
      .set(bearer(token))
  ).body as Buffer;
}
