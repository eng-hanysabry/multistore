import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';

/** A favorite list entry: the favorite plus the public product fields, or null product
 * fields when the product left the published set (unpublished or deleted products are
 * never shown, J4 requirements). */
export interface FavoriteEntry {
  readonly productId: string;
  readonly createdAt: string;
  readonly name: string;
  readonly description: string | null;
  readonly priceAmount: string | null;
  readonly priceCurrency: string | null;
}

export interface FavoritesCursor {
  readonly createdAt: string;
  readonly productId: string;
}

export interface FavoritesRepository {
  /** Own rows only (RLS), joined to currently published products, cursor-ordered. */
  listOwn(tx: TxHandle, limit: number, cursor?: FavoritesCursor): Promise<FavoriteEntry[]>;
  /** The product must exist and be PUBLISHED in the resolved tenant (public read policy). */
  findPublishedProduct(tx: TxHandle, productId: string): Promise<{ id: string } | null>;
  /** Idempotent add: ON CONFLICT DO NOTHING; returns false when the row already existed. */
  addOwn(tx: TxHandle, input: { id: string; userId: string; productId: string }): Promise<boolean>;
  /** Idempotent remove: no error when the row does not exist. */
  removeOwn(tx: TxHandle, productId: string): Promise<void>;
}
