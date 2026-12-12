import { Injectable } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';
import {
  ResolvedTenant,
  TenantCacheInvalidator,
  TenantResolver,
} from '../../common/tenancy/tenant-resolver';
import { TxHandle } from '../../common/tenancy/tenant-transaction-runner';
import { PrismaService } from './prisma.service';
import { PrismaTenantTransactionRunner } from './tenant-transaction-runner';

// ADM-06: the TTL is the bound that holds on every instance, not only the one that served the
// suspension. 30 s leaves room under the 60 s requirement for request latency and clock skew.
const CACHE_TTL_MS = 30_000;

/**
 * Capacity is fixed and split in two on purpose: a negative entry (value === null) costs nothing
 * to create and anyone can create one by requesting a well-formed but unknown code, so the
 * negative region can never grow into the space real tenants need. The trade-off is that unused
 * capacity in one region is not lent to the other: a flood of unknown codes can fill the 2,500
 * negative slots while the positive region stays under its own quota, and a tenant list larger
 * than 7,500 would start evicting its own oldest entries rather than using the negative slots.
 */
const MAX_POSITIVE_ENTRIES = 7_500;
const MAX_NEGATIVE_ENTRIES = 2_500;
const MAX_ENTRIES = MAX_POSITIVE_ENTRIES + MAX_NEGATIVE_ENTRIES;

/**
 * Expired entries are also dropped in bulk every this many inserts, so a burst of one-off codes
 * cannot leave a trail of expired entries behind until the next restart.
 */
const SWEEP_EVERY_INSERTS = 256;

interface CacheEntry {
  readonly value: ResolvedTenant | null;
  readonly expiresAt: number;
}

export interface TenantCacheStats {
  readonly positiveEntries: number;
  readonly negativeEntries: number;
  readonly totalEntries: number;
}

/**
 * Resolves the URL tenant code through the tenant_resolve RLS policy as multistore_app
 * (GUEST context): only ACTIVE tenants match, so suspended tenants resolve to null like
 * unknown ones. Lookups (positive and negative) are cached for 30 seconds (6.7, ADM-06).
 *
 * The cache is bounded in memory and safe against a write that races an invalidation:
 * - two insertion-ordered maps (positives and negatives) with fixed quotas, oldest-first (FIFO)
 *   eviction inside each category;
 * - expired entries are never served, are dropped when they are found, and are swept in bulk
 *   every SWEEP_EVERY_INSERTS inserts;
 * - a monotonic epoch guards the write: a resolution that started before an invalidate() may not
 *   write its pre-invalidation result. That is a temporary hit-rate cost only: invalidating one
 *   key can suppress a concurrent write for a different key, which then simply reads again.
 *   It is not a general concurrency or multi-instance consistency mechanism, and the cross-instance
 *   bound stays the TTL.
 */
@Injectable()
export class PrismaTenantResolver implements TenantResolver, TenantCacheInvalidator {
  private readonly runner: PrismaTenantTransactionRunner;
  private readonly positives = new Map<string, CacheEntry>();
  private readonly negatives = new Map<string, CacheEntry>();
  /** Advanced by every invalidate(); a write whose captured epoch is stale is dropped. */
  private epoch = 0;
  private insertsSinceSweep = 0;

  constructor(db: PrismaService) {
    this.runner = new PrismaTenantTransactionRunner(db);
  }

  /**
   * Drops one entry. Called only after a tenant-status change has committed, never before, so a
   * rolled-back change cannot leave the cache pointing at a state the database does not have.
   * A failure here is not recoverable state: the TTL still bounds the staleness, so the caller
   * logs it and continues rather than reversing a committed change.
   */
  invalidate(tenantCode: string): void {
    // Advance first: a resolution already in flight captured the old epoch and must not write.
    this.epoch += 1;
    const found = this.locate(tenantCode);
    if (found) found.map.delete(tenantCode);
  }

  /** Entry counts, for tests and operational checks. Read-only. */
  stats(): TenantCacheStats {
    return {
      positiveEntries: this.positives.size,
      negativeEntries: this.negatives.size,
      totalEntries: this.positives.size + this.negatives.size,
    };
  }

  async resolve(tenantCode: string): Promise<ResolvedTenant | null> {
    const now = Date.now();
    const found = this.locate(tenantCode);
    if (found) {
      if (found.entry.expiresAt > now) return found.entry.value;
      // Expired: drop it and read again. An expired value is never returned, even unswept.
      found.map.delete(tenantCode);
    }

    const epoch = this.epoch;
    const value = await this.runner.run({ role: 'GUEST', tenantCode }, async (tx: TxHandle) => {
      const rows = await (tx as PrismaClient).$queryRaw<{ id: string }[]>`
        SELECT id::text AS id FROM tenants WHERE code = ${tenantCode}`;
      const id = rows[0]?.id;
      return id ? { tenantId: id, tenantCode } : null;
    });
    this.store(tenantCode, value, Date.now(), epoch);
    return value;
  }

  private locate(
    tenantCode: string,
  ): { map: Map<string, CacheEntry>; entry: CacheEntry } | undefined {
    const positive = this.positives.get(tenantCode);
    if (positive) return { map: this.positives, entry: positive };
    const negative = this.negatives.get(tenantCode);
    if (negative) return { map: this.negatives, entry: negative };
    return undefined;
  }

  private store(
    tenantCode: string,
    value: ResolvedTenant | null,
    now: number,
    epoch: number,
  ): void {
    // A resolution that raced an invalidation must not repopulate its pre-invalidation result.
    if (epoch !== this.epoch) return;

    this.sweepIfDue(now);

    const map = value === null ? this.negatives : this.positives;
    const quota = value === null ? MAX_NEGATIVE_ENTRIES : MAX_POSITIVE_ENTRIES;
    // Replacing a key never increases the count, and an entry that changed category (for example
    // a tenant that is now suspended) leaves the other map.
    const existing = this.locate(tenantCode);
    if (existing) existing.map.delete(tenantCode);
    // FIFO inside the category: the oldest live entry goes only when the quota is full.
    while (map.size >= quota) {
      const oldest = map.keys().next();
      if (oldest.done === true) break;
      map.delete(oldest.value);
    }
    map.set(tenantCode, { value, expiresAt: now + CACHE_TTL_MS });
    this.insertsSinceSweep += 1;
  }

  private sweepIfDue(now: number): void {
    if (this.insertsSinceSweep < SWEEP_EVERY_INSERTS) return;
    this.insertsSinceSweep = 0;
    this.sweep(now, this.positives);
    this.sweep(now, this.negatives);
  }

  /** Removes only entries whose expiresAt is at or before [now]; live entries keep their expiry. */
  private sweep(now: number, map: Map<string, CacheEntry>): void {
    for (const [code, entry] of map) {
      if (entry.expiresAt <= now) map.delete(code);
    }
  }
}

/** The documented capacity limits, for tests and operational checks. */
export const TENANT_CACHE_LIMITS = {
  ttlMs: CACHE_TTL_MS,
  maxEntries: MAX_ENTRIES,
  maxPositiveEntries: MAX_POSITIVE_ENTRIES,
  maxNegativeEntries: MAX_NEGATIVE_ENTRIES,
} as const;
