import { INestApplication } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import argon2 from 'argon2';
import request from 'supertest';
import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/common/http/configure-app';
import { applyMigration, appDatabaseUrl, seedId, setupDatabase, superClient } from './harness';

/**
 * Review MEDIUM-1, part 3 (docs/ip8/IP8_security_review.md): tenant-cache consistency after S3.
 *
 * Spec 6.7 allows a short server-side cache on tenant resolution, which means a suspension is
 * not instant on read paths: a tenant that was ACTIVE a moment ago keeps serving until the
 * 60-second entry expires, and stops serving after it. The reviewer measured exactly that
 * (200 immediately, 404 after 61 s). This test asserts the window instead of describing it, so a
 * change to the TTL or to the resolution policy cannot pass silently.
 *
 * Slow by nature: it waits out the real TTL. Tagged slow; the rest of the suite is not.
 */

const JWT_SECRET = 'ip8-cache-window-secret-0123456789abcdef';
const ADMIN_PW = 'admin-pw-123456';
const ADMIN_EMAIL = 'super@example.com';
const ADMIN_ID = seedId(960);
const CODE = 'cache-window-store';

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

beforeAll(async () => {
  await setupDatabase();
  await applyMigration('20261125000001_ip3_mail_and_health');
  await applyMigration('20261126160002_ip4_identity_tenancy');
  await applyMigration('20261127221500_ip5_catalog_and_media');
  await applyMigration('20261129150000_ip7_merchant_session_mode');
  await applyMigration('20261209170000_ip8_admin_foundation');
  const hash = await argon2.hash(ADMIN_PW);
  await su((c) =>
    c.query(
      'INSERT INTO users (id, email, password_hash, status, is_super_admin, email_verified_at) VALUES ($1,$2,$3,$4,$5, now())',
      [ADMIN_ID, ADMIN_EMAIL, hash, 'ACTIVE', true],
    ),
  );
  process.env['NODE_ENV'] = 'test';
  process.env['DATABASE_URL'] = appDatabaseUrl();
  process.env['ADMIN_DATABASE_URL'] =
    `postgresql://multistore_admin:rls-harness-test-only@localhost:${process.env['PGPORT'] ?? 5432}/${process.env['PGDATABASE'] ?? 'postgres'}?host=${encodeURIComponent(process.env['PGHOST'] ?? '/tmp/pgdata')}&connection_limit=2`;
  process.env['JWT_SECRET'] = JWT_SECRET;
  process.env['OUTBOX_MODE'] = 'sweep';
  process.env['CRON_SECRET'] = 'ip8-cache-cron-secret-0123456789abcdef';
  delete process.env['GMAIL_CLIENT_ID'];
  app = await NestFactory.create(AppModule, { logger: false });
  configureApp(app);
  await app.init();
}, 60_000);

afterAll(async () => {
  await app?.close();
});

describe('tenant cache consistency after S3 (review MEDIUM-1)', () => {
  it('serves a suspended tenant until the 60 s entry expires, then stops', async () => {
    const login = await http()
      .post('/auth/login')
      .send({ email: ADMIN_EMAIL, password: ADMIN_PW })
      .expect(200);
    const token = login.body.accessToken as string;

    const tenant = await http()
      .post('/admin/tenants')
      .set('Authorization', `Bearer ${token}`)
      .send({ code: CODE, name: 'Cache Window Store' })
      .expect(201);
    expect(tenant.body.status).toBe('ACTIVE');

    // Warm the cache the way a shopper would: one public read of the resolved tenant.
    await http().get(`/t/${CODE}/products`).expect(200);

    await http()
      .post('/admin/step-up')
      .set('Authorization', `Bearer ${token}`)
      .send({ password: ADMIN_PW })
      .expect(200);
    await http()
      .patch(`/admin/tenants/${tenant.body.id as string}`)
      .set('Authorization', `Bearer ${token}`)
      .send({ status: 'SUSPENDED' })
      .expect(200);

    // Inside the window: the cached resolution still answers.
    await http().get(`/t/${CODE}/products`).expect(200);

    // Past the window: the next resolution reads the suspended tenant and answers 404.
    await new Promise((resolve) => setTimeout(resolve, 61_000));
    await http().get(`/t/${CODE}/products`).expect(404);
  }, 120_000);
});
