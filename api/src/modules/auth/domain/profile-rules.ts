/**
 * C8 profile and settings rules (baseline 18.2 C8, 20.1 "profile, settings").
 *
 * The supported field set is deliberately small and is fixed by the schema: a display name and
 * the app language. Nothing here invents an account, notification, password or security field.
 */

export const PROFILE_LOCALES = ['ar', 'en'] as const;
export type ProfileLocale = (typeof PROFILE_LOCALES)[number];

export const PROFILE_DISPLAY_NAME_MAX = 80;

/** A profile input that fails validation. Mapped to 400 VALIDATION by the controller filter. */
export class ProfileError extends Error {
  constructor(readonly reason: string) {
    super(`profile invalid: ${reason}`);
    this.name = 'ProfileError';
  }
}

export interface ProfilePatch {
  /** `null` clears the name; `undefined` leaves it untouched. */
  readonly displayName?: string | null;
  readonly locale?: ProfileLocale;
}

/**
 * Trims, bounds and rejects control characters. An empty or whitespace-only value is a validation
 * error rather than a silent clear: clearing is expressed by sending `null`, so a stray empty
 * string cannot wipe a name by accident.
 */
export function parseDisplayName(value: unknown): string | null {
  if (value === null) return null;
  if (typeof value !== 'string') throw new ProfileError('display_name_type');
  const trimmed = value.trim();
  if (trimmed.length === 0) throw new ProfileError('display_name_empty');
  if (trimmed.length > PROFILE_DISPLAY_NAME_MAX) throw new ProfileError('display_name_length');
  if (/[\u0000-\u001f\u007f]/.test(trimmed)) throw new ProfileError('display_name_control');
  return trimmed;
}

export function parseLocale(value: unknown): ProfileLocale {
  if (typeof value !== 'string') throw new ProfileError('locale_type');
  if (!(PROFILE_LOCALES as readonly string[]).includes(value))
    throw new ProfileError('locale_value');
  return value as ProfileLocale;
}

/** Applies the same rules to a whole patch, so the service never sees an unvalidated field. */
export function parseProfilePatch(input: {
  displayName?: unknown;
  locale?: unknown;
}): ProfilePatch {
  const patch: { displayName?: string | null; locale?: ProfileLocale } = {};
  if (input.displayName !== undefined) patch.displayName = parseDisplayName(input.displayName);
  if (input.locale !== undefined) patch.locale = parseLocale(input.locale);
  return patch;
}
