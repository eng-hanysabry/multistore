export type FavoritesErrorCode = 'NOT_FOUND' | 'VALIDATION';

/**
 * Favorites domain errors, mapped to safe HTTP bodies by FavoritesErrorFilter (5.4,
 * 6.8). NOT_FOUND is identical for "no such product in your tenant" and "no such
 * product at all" (8.3).
 */
export class FavoritesError extends Error {
  constructor(readonly code: FavoritesErrorCode) {
    super(code);
    this.name = 'FavoritesError';
  }
}
