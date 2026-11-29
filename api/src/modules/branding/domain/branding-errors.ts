export type BrandingErrorCode = 'NOT_FOUND' | 'VALIDATION' | 'INVALID_STATE';

/**
 * Branding domain errors, mapped to safe HTTP bodies by BrandingErrorFilter (5.4, 6.8).
 * NOT_FOUND is deliberately identical for "no such row in your tenant" and "no such row
 * at all": the existence of other tenants' content is never revealed (8.3).
 */
export class BrandingError extends Error {
  constructor(readonly code: BrandingErrorCode) {
    super(code);
    this.name = 'BrandingError';
  }
}
