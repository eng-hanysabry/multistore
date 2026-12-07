import {
  ContactDetails,
  FieldValidationError,
  assertContactDetails,
  assertHexColor,
  assertPlainText,
  assertUuidValue,
} from '../../../common/validation/field-policies';
import { BrandingError } from './branding-errors';

/**
 * Branding and contact-details rules (IP-6 Backend Mini-Batch Step 2; approved D1-D4).
 * Every field is validated by its own STM-22 policy (common/validation/field-policies):
 * display name is inert plain text, colors are exactly #RRGGBB, the logo is a UUID
 * (never a URL), and contact channels accept no URLs at all.
 */

export const DISPLAY_NAME_MAX = 200;

export interface BrandingInput {
  readonly displayName: string;
  readonly primaryColor: string;
  readonly secondaryColor?: string | null;
  readonly logoMediaId?: string | null;
}

const validation = (err: unknown): never => {
  if (err instanceof FieldValidationError) throw new BrandingError('VALIDATION');
  throw err;
};

export function assertBrandingInput(input: BrandingInput): void {
  try {
    assertPlainText(input.displayName, 'display_name', DISPLAY_NAME_MAX);
    assertHexColor(input.primaryColor, 'primary_color');
    if (input.secondaryColor !== undefined && input.secondaryColor !== null)
      assertHexColor(input.secondaryColor, 'secondary_color');
    if (input.logoMediaId !== undefined && input.logoMediaId !== null)
      assertUuidValue(input.logoMediaId, 'logo_media_id');
  } catch (err) {
    return validation(err);
  }
}

export function assertContactDetailsInput(value: unknown): ContactDetails {
  try {
    return assertContactDetails(value);
  } catch (err) {
    return validation(err);
  }
}

/** Logo rendition names, mirroring the media pipeline's variant set (D2/D8). */
export type ImageVariant = 'original' | 'thumb' | 'display';
export const IMAGE_VARIANTS: readonly ImageVariant[] = ['original', 'thumb', 'display'];

/** Read-only storage port for logo bytes; the media module's providers satisfy it
 * structurally (5.3: no cross-module imports). */
export interface RetrievedLogo {
  readonly bytes: Uint8Array;
}
export interface LogoStorage {
  retrieve(key: string): Promise<RetrievedLogo | null>;
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A malformed logo media id is a validation error, never a database round-trip (STM-21). */
export function assertLogoMediaId(id: string): void {
  if (!UUID_RE.test(id)) throw new BrandingError('VALIDATION');
}

/**
 * DI-2: the three distinct states a branding PATCH can express for the logo.
 * `preserve` (field absent), `remove` (explicit null) and `assign` (a candidate id).
 */
export type LogoUpdate =
  | { readonly kind: 'preserve' }
  | { readonly kind: 'remove' }
  | { readonly kind: 'assign'; readonly mediaId: string };

/**
 * DI-2: maps the DTO value to exactly one of the three states. This is the only place the
 * logo field is interpreted: `undefined` means the field was absent, `null` is the explicit
 * removal instruction, and a string is an assignment candidate that is validated later.
 * No `??` fallback may collapse the first two states into one.
 */
export function resolveLogoUpdate(value: string | null | undefined): LogoUpdate {
  if (value === undefined) return { kind: 'preserve' };
  if (value === null) return { kind: 'remove' };
  return { kind: 'assign', mediaId: value };
}
