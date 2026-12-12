import {
  PrismaTenantResolver,
  TENANT_CACHE_LIMITS,
} from '../../src/infrastructure/prisma/prisma-tenant-resolver';

/**
 * ADM-06 at the resolver level, where the cache actually lives, plus the capacity, cleanup and
 * stale-write rules of the bounded cache.
 *
 * Deterministic by construction: the clock is mocked through Date.now and concurrency is driven by
 * a controllable promise, so nothing here sleeps.
 */

const TENANT_ID = '11111111-1111-1111-1111-111111111111';

interface Gate {
  promise: Promise<void>;
  release: () => void;
}

const makeGate = (): Gate => {
  let release!: () => void;
  const promise = new Promise<void>((resolve) => {
    release = resolve;
  });
  return { promise, release };
};

interface FakeDb {
  calls: number;
  fail: boolean;
  active: Set<string>;
  gate: Gate | null;
  $transaction<T>(fn: (tx: unknown) => Promise<T>): Promise<T>;
}

const makeDb = (): FakeDb => {
  const db: FakeDb = {
    calls: 0,
    fail: false,
    active: new Set<string>(),
    gate: null,
    async $transaction<T>(fn: (tx: unknown) => Promise<T>): Promise<T> {
      if (db.fail) throw new Error('database unavailable');
      db.calls += 1;
      const tx = {
        $executeRaw: (): Promise<number> => Promise.resolve(1),
        $queryRaw: async (
          _strings: TemplateStringsArray,
          ...values: unknown[]
        ): Promise<{ id: string }[]> => {
          if (db.gate) await db.gate.promise;
          const code = String(values[0]);
          return db.active.has(code) ? [{ id: TENANT_ID }] : [];
        },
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
    db.active.add('acme');
    const first = await resolver.resolve('acme');
    expect(first).toEqual({ tenantId: TENANT_ID, tenantCode: 'acme' });
    now += 29_000;
    const second = await resolver.resolve('acme');
    expect(second).toEqual(first);
    expect(db.calls).toBe(1);
  });

  it('re-resolves once the 30-second TTL has passed', async () => {
    db.active.add('acme');
    await resolver.resolve('acme');
    now += 30_001;
    await resolver.resolve('acme');
    expect(db.calls).toBe(2);
  });

  it('never serves an expired entry as a fallback when the authoritative read fails', async () => {
    db.active.add('acme');
    await resolver.resolve('acme');
    now += 30_001;
    db.fail = true;
    await expect(resolver.resolve('acme')).rejects.toThrow('database unavailable');
    expect(db.calls).toBe(1);
  });

  it('drops the entry on invalidate(), so the next resolve reads the database again', async () => {
    db.active.add('acme');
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

describe('tenant cache capacity and cleanup', () => {
  let db: FakeDb;
  let resolver: PrismaTenantResolver;
  let now: number;

  const positive = (code: string): string => {
    db.active.add(code);
    return code;
  };

  beforeEach(() => {
    db = makeDb();
    resolver = new PrismaTenantResolver(db as never);
    now = 1_000_000;
    jest.spyOn(Date, 'now').mockImplementation(() => now);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('keeps the documented limits and an unchanged 30-second TTL', () => {
    expect(TENANT_CACHE_LIMITS).toEqual({
      ttlMs: 30_000,
      maxEntries: 10_000,
      maxPositiveEntries: 7_500,
      maxNegativeEntries: 2_500,
    });
  });

  it('never holds more than 7,500 positive entries', async () => {
    for (let i = 0; i <= TENANT_CACHE_LIMITS.maxPositiveEntries; i++) {
      await resolver.resolve(positive(`p-${i}`));
    }
    expect(resolver.stats().positiveEntries).toBe(7_500);
    expect(resolver.stats().negativeEntries).toBe(0);
  });

  it('never holds more than 2,500 negative entries', async () => {
    for (let i = 0; i <= TENANT_CACHE_LIMITS.maxNegativeEntries; i++) {
      await resolver.resolve(`unknown-${i}`);
    }
    expect(resolver.stats().negativeEntries).toBe(2_500);
    expect(resolver.stats().positiveEntries).toBe(0);
  });

  it('never holds more than 10,000 entries in total', async () => {
    for (let i = 0; i < 7_500; i++) await resolver.resolve(positive(`p-${i}`));
    for (let i = 0; i < 2_500; i++) await resolver.resolve(`unknown-${i}`);
    expect(resolver.stats().totalEntries).toBe(10_000);
    await resolver.resolve(positive('p-7500'));
    expect(resolver.stats()).toEqual({
      positiveEntries: 7_500,
      negativeEntries: 2_500,
      totalEntries: 10_000,
    });
  });

  it('evicts the oldest positive first when the positive quota is full', async () => {
    for (let i = 0; i < 7_500; i++) await resolver.resolve(positive(`p-${i}`));
    await resolver.resolve(positive('p-7500'));
    expect(resolver.stats().positiveEntries).toBe(7_500);
    const before = db.calls;
    // p-1 was the second oldest and survived; p-0 was the oldest and was evicted.
    await resolver.resolve('p-1');
    expect(db.calls).toBe(before);
    await resolver.resolve('p-0');
    expect(db.calls).toBe(before + 1);
  });

  it('evicts the oldest negative first when the negative quota is full', async () => {
    for (let i = 0; i < 2_500; i++) await resolver.resolve(`unknown-${i}`);
    await resolver.resolve('unknown-2500');
    const before = db.calls;
    await resolver.resolve('unknown-1');
    expect(db.calls).toBe(before);
    await resolver.resolve('unknown-0');
    expect(db.calls).toBe(before + 1);
  });

  it('keeps every positive entry when a negative flood exceeds the negative quota', async () => {
    for (let i = 0; i < 100; i++) await resolver.resolve(positive(`p-${i}`));
    for (let i = 0; i < 5_000; i++) await resolver.resolve(`flood-${i}`);
    expect(resolver.stats()).toEqual({
      positiveEntries: 100,
      negativeEntries: 2_500,
      totalEntries: 2_600,
    });
    const before = db.calls;
    for (let i = 0; i < 100; i++) await resolver.resolve(`p-${i}`);
    expect(db.calls).toBe(before);
  });

  it('does not increase the count when an existing key is replaced', async () => {
    await resolver.resolve(positive('acme'));
    now += 30_001;
    await resolver.resolve('acme');
    expect(resolver.stats().positiveEntries).toBe(1);
    expect(db.calls).toBe(2);
  });

  it('treats exactly expiresAt as expired and one millisecond earlier as live', async () => {
    await resolver.resolve(positive('acme'));
    now += 29_999;
    await resolver.resolve('acme');
    expect(db.calls).toBe(1);
    now += 1;
    await resolver.resolve('acme');
    expect(db.calls).toBe(2);
  });

  it('sweeps expired entries in bulk and leaves live ones and their timestamps alone', async () => {
    await resolver.resolve(positive('expired-positive'));
    await resolver.resolve('expired-negative');
    now += 30_001;
    for (let i = 0; i < 300; i++) await resolver.resolve(positive(`live-${i}`));
    expect(resolver.stats().negativeEntries).toBe(0);
    expect(resolver.stats().positiveEntries).toBe(300);
    const before = db.calls;
    await resolver.resolve('live-0');
    expect(db.calls).toBe(before);
  });

  it('never returns an expired value even when no sweep has run', async () => {
    await resolver.resolve(positive('acme'));
    now += 30_001;
    const value = await resolver.resolve('acme');
    expect(value).toEqual({ tenantId: TENANT_ID, tenantCode: 'acme' });
    expect(db.calls).toBe(2);
  });

  it('cleans up without exceeding the quota', async () => {
    for (let i = 0; i < 7_500; i++) await resolver.resolve(positive(`p-${i}`));
    now += 30_001;
    for (let i = 0; i < 300; i++) await resolver.resolve(positive(`fresh-${i}`));
    expect(resolver.stats().positiveEntries).toBe(300);
  });
});

describe('tenant cache stale-write protection and failures', () => {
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

  it('does not repopulate a result that raced an invalidation', async () => {
    db.active.add('acme');
    db.gate = makeGate();
    const inFlight = resolver.resolve('acme');
    resolver.invalidate('acme');
    db.gate.release();
    const value = await inFlight;

    expect(value).toEqual({ tenantId: TENANT_ID, tenantCode: 'acme' });
    expect(resolver.stats().positiveEntries).toBe(0);
    expect(db.calls).toBe(1);

    db.gate = null;
    await resolver.resolve('acme');
    expect(resolver.stats().positiveEntries).toBe(1);
    expect(db.calls).toBe(2);
  });

  it('lets a later resolution populate normally after an invalidation', async () => {
    db.active.add('acme');
    await resolver.resolve('acme');
    resolver.invalidate('acme');
    await resolver.resolve('acme');
    await resolver.resolve('acme');
    expect(db.calls).toBe(2);
    expect(resolver.stats().positiveEntries).toBe(1);
  });

  it('suppresses a concurrent write for a different key (documented cost)', async () => {
    db.active.add('alpha');
    db.active.add('beta');
    db.gate = makeGate();
    const alpha = resolver.resolve('alpha');
    resolver.invalidate('beta');
    db.gate.release();
    await alpha;
    expect(resolver.stats().positiveEntries).toBe(0);
  });

  it('caches concurrent resolutions for different codes', async () => {
    db.active.add('aaa');
    db.active.add('bbb');
    db.active.add('ccc');
    db.gate = makeGate();
    const all = Promise.all([
      resolver.resolve('aaa'),
      resolver.resolve('bbb'),
      resolver.resolve('ccc'),
    ]);
    db.gate.release();
    await all;
    expect(resolver.stats().positiveEntries).toBe(3);
    expect(db.calls).toBe(3);
  });

  it('never writes an entry when the authoritative read fails, even with a full cache', async () => {
    for (let i = 0; i < 7_500; i++) {
      db.active.add(`p-${i}`);
      await resolver.resolve(`p-${i}`);
    }
    db.fail = true;
    await expect(resolver.resolve('new-code')).rejects.toThrow('database unavailable');
    expect(resolver.stats().positiveEntries).toBe(7_500);
  });

  it('keeps serving cached entries while the database is down', async () => {
    db.active.add('acme');
    await resolver.resolve('acme');
    db.fail = true;
    expect(await resolver.resolve('acme')).toEqual({
      tenantId: TENANT_ID,
      tenantCode: 'acme',
    });
    expect(db.calls).toBe(1);
  });

  it('keeps every cached value on its own key', async () => {
    const codes = ['aaa', 'bbb', 'ccc', 'ddd', 'eee'];
    for (const code of codes) {
      db.active.add(code);
      const value = await resolver.resolve(code);
      expect(value?.tenantCode).toBe(code);
    }
    for (const code of codes) {
      const value = await resolver.resolve(code);
      expect(value?.tenantCode).toBe(code);
    }
    expect(db.calls).toBe(codes.length);
  });
});
