import { FavoritesError } from './favorites-errors';

/**
 * Favorites input rules (IP-6 Step 3; J4/STM-03). Self-contained per 5.3: modules do
 * not import each other. The cursor codec mirrors the public catalog's (same wire
 * format: base64url JSON {c: createdAt, i: id}); any malformed input is a safe 400,
 * never a query with garbage values (STM-21).
 */

export const FAVORITES_DEFAULT_PAGE_SIZE = 20;
export const FAVORITES_MAX_PAGE_SIZE = 50;
export const FAVORITES_MAX_CURSOR_LENGTH = 400;

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A malformed product id is a plain 404, never a validator detail leak (8.3). */
export function assertFavoriteProductId(id: string): void {
  if (!UUID_RE.test(id)) throw new FavoritesError('NOT_FOUND');
}

export function assertFavoritesPageSize(limit: number): void {
  if (!Number.isInteger(limit) || limit < 1 || limit > FAVORITES_MAX_PAGE_SIZE)
    throw new FavoritesError('VALIDATION');
}

export interface FavoritesCursor {
  readonly createdAt: string;
  readonly productId: string;
}

export function encodeFavoritesCursor(cursor: FavoritesCursor): string {
  return Buffer.from(JSON.stringify({ c: cursor.createdAt, i: cursor.productId }), 'utf8').toString(
    'base64url',
  );
}

export function decodeFavoritesCursor(raw: string): FavoritesCursor {
  if (raw.length < 1 || raw.length > FAVORITES_MAX_CURSOR_LENGTH)
    throw new FavoritesError('VALIDATION');
  let parsed: unknown;
  try {
    parsed = JSON.parse(Buffer.from(raw, 'base64url').toString('utf8'));
  } catch {
    throw new FavoritesError('VALIDATION');
  }
  if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed))
    throw new FavoritesError('VALIDATION');
  const o = parsed as Record<string, unknown>;
  if (typeof o['c'] !== 'string' || typeof o['i'] !== 'string' || !UUID_RE.test(o['i']))
    throw new FavoritesError('VALIDATION');
  if (Number.isNaN(Date.parse(o['c']))) throw new FavoritesError('VALIDATION');
  return { createdAt: o['c'], productId: o['i'] };
}
