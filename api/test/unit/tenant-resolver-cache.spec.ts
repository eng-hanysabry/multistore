import { PrismaTenantResolver } from '../../src/infrastructure/prisma/prisma-tenant-resolver';

/**
 * ADM-06 at the resolver level, where the cache actually lives.
 *
 * These cases pin three properties the requirement depends on and that an HTTP test cannot see
 * directly: the entry expires on the TTL, an expired entry is never served as a fallback when the
 * authoritative read fails, and `invalidate()` drops the entry so the next resolve reads the
 * database. The TTL is 30 seconds by design (baseline ADM-06: a maximum 30-second cache TTL).
 */

const TENANT_ID = '11111111-1111-1111-1111-111111111111';

interface FakeDb {
  calls: number;
  fail: boolean;
  $transaction<T>(fn: (tx: unknown) => Promise<T>): Promise<T>;
}

const makeDb = (): FakeDb => {
  const db: FakeDb = {
    calls: 0,
    fail: false,
    async $transaction<T>(fn: (tx: unknown) => Promise<T>): Promise<T> {
      if (db.fail) throw new Error('database unavailable');
      db.calls += 1;
      const tx = {
        $executeRaw: (): Promise<number> => Promise.resolve(1),
        $queryRaw: (): Promise<{ id: string }[]> => Promise.resolve([{ id: TENANT_ID }]),
      };
      return fn(tx);
    },
  };
  return db;
};

describe('tenant resolution cache (ADM-06)', () => {
  let db: FakeDb;
  let resolver: PrismaTenantResolver;
  let now: number;

  beforeEach(() => {
    db = makeDb();
    resolver = new PrismaTenantResolver(db as never);
    now = 1_000_000;
    jest.spyOn(Date, 'now').mockImplementation(() => now);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('serves the cached entry inside the TTL without a second read', async () => {
    const first = await resolver.resolve('acme');
    expect(first).toEqual({ tenantId: TENANT_ID, tenantCode: 'acme' });
    now += 29_000;
    const second = await resolver.resolve('acme');
    expect(second).toEqual(first);
    expect(db.calls).toBe(1);
  });

  it('re-resolves once the 30-second TTL has passed', async () => {
    await resolver.resolve('acme');
    now += 30_001;
    await resolver.resolve('acme');
    expect(db.calls).toBe(2);
  });

  it('never serves an expired entry as a fallback when the authoritative read fails', async () => {
    await resolver.resolve('acme');
    now += 30_001;
    db.fail = true;
    await expect(resolver.resolve('acme')).rejects.toThrow('database unavailable');
    expect(db.calls).toBe(1);
  });

  it('drops the entry on invalidate(), so the next resolve reads the database again', async () => {
    await resolver.resolve('acme');
    resolver.invalidate('acme');
    await resolver.resolve('acme');
    expect(db.calls).toBe(2);
  });

  it('ignores an invalidate() for a code that is not cached', () => {
    expect(() => {
      resolver.invalidate('never-resolved');
    }).not.toThrow();
  });
});
