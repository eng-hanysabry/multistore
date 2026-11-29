import { FavoritesService } from '../../src/modules/favorites/application/favorites-service';
import { FavoritesError } from '../../src/modules/favorites/domain/favorites-errors';
import {
  FavoriteEntry,
  FavoritesCursor,
  FavoritesRepository,
} from '../../src/modules/favorites/domain/favorites-repository';
import { TxHandle } from '../../src/common/tenancy/tenant-transaction-runner';
import { TenantContext } from '../../src/common/tenancy/tenant-context';

/** IP-6 Step 3 unit tests: favorites use cases with a fake runner/repository. */

const SCOPE = {
  tenantId: '11111111-1111-4111-8111-111111111111',
  userId: '33333333-3333-4333-8333-333333333333',
};
const PRODUCT = '55555555-5555-4555-8555-555555555555';

class FakeRunner {
  ctxs: TenantContext[] = [];
  async run<T>(ctx: TenantContext, fn: (tx: TxHandle) => Promise<T>): Promise<T> {
    this.ctxs.push(ctx);
    return fn({} as TxHandle);
  }
}

class FakeRepo implements FavoritesRepository {
  rows: FavoriteEntry[] = [];
  published = new Set<string>([PRODUCT]);
  added: { userId: string; productId: string }[] = [];
  removed: string[] = [];
  addResult = true;
  async listOwn(_tx: TxHandle, limit: number): Promise<FavoriteEntry[]> {
    return this.rows.slice(0, limit);
  }
  async findPublishedProduct(_tx: TxHandle, productId: string) {
    return this.published.has(productId) ? { id: productId } : null;
  }
  async addOwn(_tx: TxHandle, input: { id: string; userId: string; productId: string }) {
    this.added.push(input);
    return this.addResult;
  }
  async removeOwn(_tx: TxHandle, productId: string) {
    this.removed.push(productId);
  }
}

const entry = (productId: string, createdAt: string): FavoriteEntry => ({
  productId,
  createdAt,
  name: 'p',
  description: null,
  priceAmount: null,
  priceCurrency: null,
});

const make = () => {
  const runner = new FakeRunner();
  const repo = new FakeRepo();
  const svc = new FavoritesService(runner as never, repo);
  return { runner, repo, svc };
};

describe('favorites service (J4/STM-03, approved D5)', () => {
  it('every use case runs under a CUSTOMER context with token user id', async () => {
    const { runner, svc } = make();
    await svc.list(SCOPE, {});
    await svc.add(SCOPE, PRODUCT);
    await svc.remove(SCOPE, PRODUCT);
    expect(runner.ctxs).toEqual([
      { role: 'CUSTOMER', tenantId: SCOPE.tenantId, userId: SCOPE.userId },
      { role: 'CUSTOMER', tenantId: SCOPE.tenantId, userId: SCOPE.userId },
      { role: 'CUSTOMER', tenantId: SCOPE.tenantId, userId: SCOPE.userId },
    ]);
  });

  it('add is idempotent: existing row is still a 200-shaped result', async () => {
    const { repo, svc } = make();
    repo.addResult = false;
    await expect(svc.add(SCOPE, PRODUCT)).resolves.toEqual({ productId: PRODUCT });
    expect(repo.added).toHaveLength(1);
    expect(repo.added[0]?.userId).toBe(SCOPE.userId);
  });

  it('add rejects an unpublished or unknown product as 404 (no existence leak)', async () => {
    const { svc } = make();
    await expect(svc.add(SCOPE, '66666666-6666-4666-8666-666666666666')).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
  });

  it('add/remove reject a malformed product id as 404', async () => {
    const { svc } = make();
    await expect(svc.add(SCOPE, 'not-a-uuid')).rejects.toMatchObject({ code: 'NOT_FOUND' });
    await expect(svc.remove(SCOPE, '../../etc')).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });

  it('remove is idempotent: no error when the row does not exist', async () => {
    const { repo, svc } = make();
    await expect(svc.remove(SCOPE, PRODUCT)).resolves.toBeUndefined();
    expect(repo.removed).toEqual([PRODUCT]);
  });

  it('list pages with limit+1 and emits a next cursor only when more rows exist', async () => {
    const { repo, svc } = make();
    repo.rows = [
      entry(PRODUCT, '2026-11-28T00:00:00.000Z'),
      entry('66666666-6666-4666-8666-666666666666', '2026-11-28T00:00:01.000Z'),
    ];
    const page = await svc.list(SCOPE, { limit: 1 });
    expect(page.items).toHaveLength(1);
    expect(page.nextCursor).not.toBeNull();
  });

  it('list returns null cursor on the last page', async () => {
    const { repo, svc } = make();
    repo.rows = [entry(PRODUCT, '2026-11-28T00:00:00.000Z')];
    const page = await svc.list(SCOPE, { limit: 5 });
    expect(page.items).toHaveLength(1);
    expect(page.nextCursor).toBeNull();
  });

  it('a malformed cursor is a 400 validation error', async () => {
    const { svc } = make();
    await expect(svc.list(SCOPE, { cursor: '%%%not-base64%%%' })).rejects.toMatchObject({
      code: 'VALIDATION',
    });
    await expect(
      svc.list(SCOPE, { cursor: Buffer.from('{"c":1}').toString('base64url') }),
    ).rejects.toMatchObject({
      code: 'VALIDATION',
    });
  });

  it('an out-of-range limit is a 400 validation error', async () => {
    const { svc } = make();
    await expect(svc.list(SCOPE, { limit: 0 })).rejects.toBeInstanceOf(FavoritesError);
    await expect(svc.list(SCOPE, { limit: 51 })).rejects.toBeInstanceOf(FavoritesError);
  });

  it('a valid cursor round-trips into the repository call', async () => {
    const { repo, svc } = make();
    let seen: FavoritesCursor | undefined;
    const orig = repo.listOwn.bind(repo);
    repo.listOwn = async (tx: TxHandle, limit: number, cursor?: FavoritesCursor) => {
      seen = cursor;
      return orig(tx, limit);
    };
    const cursor = Buffer.from(
      JSON.stringify({ c: '2026-11-28T00:00:00.000Z', i: PRODUCT }),
      'utf8',
    ).toString('base64url');
    await svc.list(SCOPE, { cursor });
    expect(seen).toEqual({ createdAt: '2026-11-28T00:00:00.000Z', productId: PRODUCT });
  });
});
