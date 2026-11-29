import { PrismaClient } from '@prisma/client';
import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';
import {
  FavoriteEntry,
  FavoritesCursor,
  FavoritesRepository,
} from '../domain/favorites-repository';

const txOf = (tx: TxHandle): PrismaClient => tx as PrismaClient;

interface Row {
  product_id: string;
  created_at: string;
  name: string;
  description: string | null;
  price_amount: string | null;
  price_currency: string | null;
}

const map = (r: Row): FavoriteEntry => ({
  productId: r.product_id,
  createdAt: r.created_at,
  name: r.name,
  description: r.description,
  priceAmount: r.price_amount,
  priceCurrency: r.price_currency,
});

/**
 * Favorites persistence (IP-6 Step 3). RLS (favorites_customer_* policies) is the
 * ownership + tenant boundary: every statement here runs as multistore_app under a
 * CUSTOMER context, so another customer's rows — same tenant or not — are invisible
 * and unwritable. Unpublished/deleted products drop out via the inner join on
 * p.status = 'PUBLISHED' (which the products public read policy enforces again).
 * All values are bound parameters (STM-21).
 */
export class PrismaFavoritesRepository implements FavoritesRepository {
  async listOwn(tx: TxHandle, limit: number, cursor?: FavoritesCursor): Promise<FavoriteEntry[]> {
    const rows = cursor
      ? await txOf(tx).$queryRaw<Row[]>`
          SELECT f.product_id::text, f.created_at::text, p.name, p.description,
                 p.price_amount::text, p.price_currency
          FROM favorites f JOIN products p
            ON p.tenant_id = f.tenant_id AND p.id = f.product_id AND p.status = 'PUBLISHED'
          WHERE (f.created_at, f.product_id) > (${cursor.createdAt}::timestamptz, ${cursor.productId}::uuid)
          ORDER BY f.created_at, f.product_id LIMIT ${limit}`
      : await txOf(tx).$queryRaw<Row[]>`
          SELECT f.product_id::text, f.created_at::text, p.name, p.description,
                 p.price_amount::text, p.price_currency
          FROM favorites f JOIN products p
            ON p.tenant_id = f.tenant_id AND p.id = f.product_id AND p.status = 'PUBLISHED'
          ORDER BY f.created_at, f.product_id LIMIT ${limit}`;
    return rows.map(map);
  }

  async findPublishedProduct(tx: TxHandle, productId: string): Promise<{ id: string } | null> {
    const rows = await txOf(tx).$queryRaw<{ id: string }[]>`
      SELECT id::text FROM products WHERE id = ${productId}::uuid AND status = 'PUBLISHED'`;
    return rows[0] ?? null;
  }

  async addOwn(
    tx: TxHandle,
    input: { id: string; userId: string; productId: string },
  ): Promise<boolean> {
    const n = await txOf(tx).$executeRaw`
      INSERT INTO favorites (id, tenant_id, user_id, product_id)
      VALUES (${input.id}::uuid,
              NULLIF(current_setting('app.tenant_id', true), '')::uuid,
              ${input.userId}::uuid, ${input.productId}::uuid)
      ON CONFLICT (tenant_id, user_id, product_id) DO NOTHING`;
    return n > 0;
  }

  async removeOwn(tx: TxHandle, productId: string): Promise<void> {
    await txOf(tx).$executeRaw`
      DELETE FROM favorites WHERE product_id = ${productId}::uuid`;
  }
}
