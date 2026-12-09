/**
 * G-12: the rate-limit policy for the auth endpoints (section 9). Pure policy: the values,
 * the identity normalization rule and the endpoint table, with no framework import, so the
 * guard wiring and the tests share one source of truth.
 *
 * Two independent buckets are enforced on every protected endpoint:
 * - identity: one normalized identity (client IP + the identity it presents) may make
 *   `identity` requests per window. This is the bucket that stops password guessing and
 *   6-digit code guessing against one account.
 * - ip: one client IP may make `ip` requests per window across every identity it presents.
 *   This is the bucket that stops credential stuffing (many identities, one origin) and
 *   bounds how many identity counters a single origin can create.
 * Both buckets are needed: identity alone lets one origin spray many accounts, and ip alone
 * lets a distributed attacker keep guessing one account.
 *
 * Windows are fixed (not sliding) and the block duration that follows an exceeded bucket is
 * configured separately (AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS / AUTH_RATE_LIMIT_IP_BLOCK_MS).
 */

export interface AuthEndpointPolicy {
  /** Requests per window for one normalized identity. Omitted means the bucket is skipped. */
  readonly identity?: number;
  /** Requests per window for one client IP, across every identity that IP presents. */
  readonly ip: number;
}

/** Default window: one minute, matching the public catalog limiter's default. */
export const AUTH_RATE_LIMIT_WINDOW_MS = 60_000;
/** Default block after the identity bucket is exceeded: long enough to make guessing pointless. */
export const AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS = 300_000;
/** Default block after the ip bucket is exceeded: short, because it is shared by a whole origin. */
export const AUTH_RATE_LIMIT_IP_BLOCK_MS = 60_000;
/** RFC 5321 caps an address at 320 characters; longer values are truncated before hashing. */
export const AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH = 320;

/**
 * Per-endpoint limits (requests per window). Handler names are the AuthController method
 * names, which is what the throttler resolves per request.
 *
 * Rationale:
 * - login 10/60: a person mistyping a password needs a handful of tries, and a client that
 *   signs in and out repeatedly must not lock itself out, so the identity limit is 10 per
 *   minute; 60 per minute per IP is sized for a shared NAT (an office or a test run) while
 *   still capping credential stuffing across accounts. The 300 s identity block after the
 *   limit is what makes guessing pointless: 10 attempts per five minutes per account.
 * - verify-email 10/60 and password/reset-confirm 10/60: the code space is 10^6 and the
 *   service's own MAX_CODE_ATTEMPTS and single-use codes bound guessing far below anything a
 *   limiter could add, so these limits are sized to tolerate a person retrying a mistyped code
 *   while still capping a script. 10 per minute per identity is ~1,700 years to cover the
 *   code space, and 60 per IP keeps a shared NAT usable.
 * - resend-verification 3/10 and password/reset-request 3/10: every allowed request queues a
 *   real email, so these are the tightest identity limits; RESEND_COOLDOWN_SECONDS and
 *   DAILY_CODE_CAP remain the account-level backstop.
 * - register 5/30: account creation plus one email each. 5 per identity absorbs a retry loop
 *   on one address; 30 per IP stops scripted bulk signup without throttling a shared office
 *   NAT or a test suite that exercises the whole auth surface from one origin. Every account
 *   still has to pass email verification before it can sign in.
 * - refresh 60 and logout 60, ip only: the body carries a refresh token, which must never
 *   enter a tracking key, so these have no identity dimension. The token is 36 opaque
 *   characters (not guessable), so the bucket only has to stop free request floods.
 * - password/change 5/60: authenticated, keyed by the verified user id (never the token),
 *   because each attempt costs an argon2 verification; the ip bucket only has to stop floods.
 */
export const AUTH_RATE_LIMIT_POLICY: Readonly<Record<string, AuthEndpointPolicy>> = Object.freeze({
  register: { identity: 5, ip: 30 },
  verifyEmail: { identity: 10, ip: 60 },
  resendVerification: { identity: 3, ip: 10 },
  login: { identity: 10, ip: 60 },
  refresh: { ip: 60 },
  logout: { ip: 60 },
  resetRequest: { identity: 3, ip: 10 },
  resetConfirm: { identity: 10, ip: 60 },
  changePassword: { identity: 5, ip: 60 },
});

/**
 * A handler with no explicit entry is limited by this instead of being left unlimited: a new
 * auth route is protected the moment it exists, and a unit test fails until its real policy
 * is added. The values are the tightest identity-bearing entry in the table.
 */
export const AUTH_RATE_LIMIT_FALLBACK: AuthEndpointPolicy = Object.freeze({ identity: 3, ip: 10 });

/** The policy for a handler; unknown handlers get the fail-closed fallback. */
export function authPolicyFor(handlerName: string): AuthEndpointPolicy {
  return AUTH_RATE_LIMIT_POLICY[handlerName] ?? AUTH_RATE_LIMIT_FALLBACK;
}

/**
 * The identity a request is charged to, normalized so trivial format changes cannot buy a
 * fresh bucket. The service itself lowercases the address before lookup (AuthService), so
 * trim+lowercase here charges exactly the identity the flow will act on.
 *
 * - Strings are trimmed and lowercased; an empty result is "no identity".
 * - A non-string JSON value (number, object, array) is coerced rather than dropped, so a
 *   malformed body shares one bucket instead of skipping the identity dimension. The DTO
 *   whitelist rejects it afterwards anyway.
 * - Values longer than 320 characters are truncated; the tracker hashes what it gets, so the
 *   only effect is that two absurdly long values with the same prefix share a bucket.
 *
 * Never pass a password, code or token here: this value is hashed into a tracking key.
 */
export function normalizeAuthIdentity(value: unknown): string | undefined {
  if (value === undefined || value === null) return undefined;
  const raw = typeof value === 'string' ? value : String(value);
  const normalized = raw.trim().toLowerCase();
  if (normalized === '') return undefined;
  return normalized.slice(0, AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH);
}
