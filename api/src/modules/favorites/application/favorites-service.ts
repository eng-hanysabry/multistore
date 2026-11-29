import { randomUUID } from 'node:crypto';
import { TenantTransactionRunner } from '../../../common/tenancy/tenant-transaction-runner';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { FavoritesError } from '../domain/favorites-errors';
import { FavoriteEntry, FavoritesRepository } from '../domain/favorites-repository';
import {
  FAVORITES_DEFAULT_PAGE_SIZE,
  FavoritesCursor,
  assertFavoriteProductId,
  assertFavoritesPageSize,
  decodeFavoritesCursor,
  encodeFavoritesCursor,
} from '../domain/favorites-rules';

export interface CustomerScope {
  readonly tenantId: string;
  readonly userId: string;
}

export interface Page<T> {
  readonly items: T[];
  readonly nextCursor: string | null;
}

/**
 * Favorites use cases (IP-6 Step 3; J4/STM-03, approved D5). Every operation runs under
 * a CUSTOMER tenant context scoped to the verified token's user: RLS makes another
 * customer's rows invisible and unwritable, even inside one tenant. Add/remove are
 * idempotent (unique constraint + ON CONFLICT DO NOTHING; DELETE is naturally
 * idempotent). The tenant comes from the URL, never from the body; the user comes from
 * the verified token, never from input.
 */
export class FavoritesService {
  constructor(
    private readonly runner: TenantTransactionRunner,
    private readonly repo: FavoritesRepository,
  ) {}

  private ctx(scope: CustomerScope): TenantContext {
    return { role: 'CUSTOMER', tenantId: scope.tenantId, userId: scope.userId };
  }

  async list(
    scope: CustomerScope,
    input: { limit?: number; cursor?: string },
  ): Promise<Page<FavoriteEntry>> {
    const limit = input.limit ?? FAVORITES_DEFAULT_PAGE_SIZE;
    assertFavoritesPageSize(limit);
    const cursor: FavoritesCursor | undefined =
      input.cursor !== undefined ? decodeFavoritesCursor(input.cursor) : undefined;
    return this.runner.run(this.ctx(scope), async (tx) => {
      const rows = await this.repo.listOwn(tx, limit + 1, cursor);
      const items = rows.slice(0, limit);
      const last = items[items.length - 1];
      const nextCursor =
        rows.length > limit && last
          ? encodeFavoritesCursor({ createdAt: last.createdAt, productId: last.productId })
          : null;
      return { items, nextCursor };
    });
  }

  /** Idempotent add (J4): 200 whether the row was created or already existed. */
  async add(scope: CustomerScope, productId: string): Promise<{ productId: string }> {
    assertFavoriteProductId(productId);
    return this.runner.run(this.ctx(scope), async (tx) => {
      const product = await this.repo.findPublishedProduct(tx, productId);
      if (!product) throw new FavoritesError('NOT_FOUND');
      await this.repo.addOwn(tx, { id: randomUUID(), userId: scope.userId, productId });
      return { productId };
    });
  }

  /** Idempotent remove (J4): no error when the row does not exist. */
  async remove(scope: CustomerScope, productId: string): Promise<void> {
    assertFavoriteProductId(productId);
    return this.runner.run(this.ctx(scope), async (tx) => {
      await this.repo.removeOwn(tx, productId);
    });
  }
}
