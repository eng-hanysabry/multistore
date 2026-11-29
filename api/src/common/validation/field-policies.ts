/**
 * STM-22 field validation policies (approved D3/D7 of the Backend Mini-Batch
 * authorization): one policy per field, shaped by the field's function. No shared
 * allowlist across fields, and no free-URL field exists anywhere in the design, so
 * every `javascript:`/`data:`/`vbscript:` payload fails a field's own format policy.
 *
 * Plain-text fields (names, descriptions) are stored byte-identical as inert text
 * (D6: plain text only; the API speaks JSON, never HTML). URL-bearing schemes are
 * rejected by the typed policies below: a phone field takes digits, an email field
 * takes an address, a color takes `#RRGGBB`; nothing takes a URL.
 *
 * Pure functions: no framework, no database (5.3).
 */

export class FieldValidationError extends Error {
  constructor(
    readonly field: string,
    readonly reason: string,
  ) {
    super(`${field}: ${reason}`);
    this.name = 'FieldValidationError';
  }
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const HEX_COLOR_RE = /^#[0-9A-Fa-f]{6}$/;
const PHONE_RE = /^\+?[0-9]{8,15}$/;
const EMAIL_RE =
  /^[A-Za-z0-9._%+-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$/;
const EMAIL_MAX = 254;

export function assertUuidValue(value: unknown, field: string): string {
  if (typeof value !== 'string' || !UUID_RE.test(value))
    throw new FieldValidationError(field, 'must be a UUID');
  return value;
}

/**
 * Plain text policy for names and descriptions: a string within the field's length
 * cap, returned unchanged. Script payloads are stored inert (D6); no sanitization,
 * because the value is never rendered as HTML anywhere in Phase 1.
 */
export function assertPlainText(value: unknown, field: string, maxLength: number): string {
  if (typeof value !== 'string') throw new FieldValidationError(field, 'must be a string');
  if (value.length < 1 || value.length > maxLength)
    throw new FieldValidationError(field, `length must be 1..${maxLength}`);
  return value;
}

/** Branding color policy: exactly `#RRGGBB`. No names, no functions, no whitespace. */
export function assertHexColor(value: unknown, field: string): string {
  if (typeof value !== 'string' || !HEX_COLOR_RE.test(value))
    throw new FieldValidationError(field, 'must be a #RRGGBB hex color');
  return value;
}

/** Phone/WhatsApp policy: digits with an optional leading `+`, 8-15 digits (E.164-ish). */
export function assertPhoneNumber(value: unknown, field: string): string {
  if (typeof value !== 'string' || !PHONE_RE.test(value))
    throw new FieldValidationError(field, 'must be a phone number (8-15 digits, optional +)');
  return value;
}

/** Email policy: a single address, no display name, no scheme prefix, max 254 chars. */
export function assertEmailAddress(value: unknown, field: string): string {
  if (typeof value !== 'string' || value.length > EMAIL_MAX || !EMAIL_RE.test(value))
    throw new FieldValidationError(field, 'must be an email address');
  return value;
}

export interface ContactDetails {
  readonly phone?: string;
  readonly whatsapp?: string;
  readonly email?: string;
}

const CONTACT_KEYS = ['phone', 'whatsapp', 'email'] as const;

/**
 * J7 contact_details policy (approved D3): a plain object with only the approved
 * optional channels; unknown properties rejected. No channel accepts a URL — the app
 * builds tel:/mailto:/wa.me links client-side — so any URL string, including
 * obfuscated `javascript:` variants, fails the channel's own format policy.
 */
export function assertContactDetails(value: unknown): ContactDetails {
  if (typeof value !== 'object' || value === null || Array.isArray(value))
    throw new FieldValidationError('contact_details', 'must be an object');
  const input = value as Record<string, unknown>;
  for (const key of Object.keys(input))
    if (!(CONTACT_KEYS as readonly string[]).includes(key))
      throw new FieldValidationError(`contact_details.${key}`, 'unknown channel');
  const out: { phone?: string; whatsapp?: string; email?: string } = {};
  if (input['phone'] !== undefined)
    out.phone = assertPhoneNumber(input['phone'], 'contact_details.phone');
  if (input['whatsapp'] !== undefined)
    out.whatsapp = assertPhoneNumber(input['whatsapp'], 'contact_details.whatsapp');
  if (input['email'] !== undefined)
    out.email = assertEmailAddress(input['email'], 'contact_details.email');
  return out;
}
