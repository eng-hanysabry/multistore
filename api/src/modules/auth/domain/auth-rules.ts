/** Section 9 + approval of 26 Nov: fixed values for the authentication flows. */
export const CODE_TTL_MINUTES = 10;
export const MAX_CODE_ATTEMPTS = 5;
export const RESEND_COOLDOWN_SECONDS = 60;
/** The spec names a daily cap per address without a number; 10 keeps the 500/day Gmail quota safe. */
export const DAILY_CODE_CAP = 10;
export const SESSION_LIFETIME_DAYS = 30;
export const ACCESS_TOKEN_SECONDS = 15 * 60;
/** JWT contract (spec 9 + STM-11): pinned HS256 with fixed issuer and audience. */
export const JWT_ISSUER = 'multistore-api';
export const JWT_AUDIENCE = 'multistore-app';
/** Design doc section 8: a refresh token lives at most 14 days and never outlives its session. */
export const REFRESH_TOKEN_DAYS = 14;

export type CodePurpose = 'VERIFY_EMAIL' | 'RESET_PASSWORD';

export function codeExpiry(from: Date): Date {
  return new Date(from.getTime() + CODE_TTL_MINUTES * 60_000);
}

export function sessionExpiry(from: Date): Date {
  return new Date(from.getTime() + SESSION_LIFETIME_DAYS * 24 * 60 * 60_000);
}

export function refreshExpiry(from: Date): Date {
  return new Date(from.getTime() + REFRESH_TOKEN_DAYS * 24 * 60 * 60_000);
}

export function startOfUtcDay(of: Date): Date {
  return new Date(Date.UTC(of.getUTCFullYear(), of.getUTCMonth(), of.getUTCDate()));
}

/**
 * IP-7 B1: the two session modes a CLIENT may ask for. A session is created in exactly one
 * mode, the mode is stored with the session (never taken from a refresh request), and it
 * decides the role claim of every access token issued for that session.
 *
 * IP-8 adds the third stored role: SUPER_ADMIN. It is deliberately NOT in SESSION_MODES, so no
 * login input can select it (spec 6.6 point 3: "the role is never read from a body, header or
 * query"). The server assigns it from users.is_super_admin, and only for an ACTIVE account
 * (auth-service login). The approved product decision stands: a Super Admin who also owns a
 * store uses a separate Merchant account, so an admin session is never a Customer or Merchant
 * session (spec 19.1).
 */
export const SESSION_MODES = ['CUSTOMER', 'MERCHANT'] as const;
export type SessionMode = (typeof SESSION_MODES)[number];
export const DEFAULT_SESSION_MODE: SessionMode = 'CUSTOMER';

/** The roles a stored session can carry: the requestable modes plus the server-assigned admin. */
export const SESSION_ROLES = ['CUSTOMER', 'MERCHANT', 'SUPER_ADMIN'] as const;
export type SessionRole = (typeof SESSION_ROLES)[number];
