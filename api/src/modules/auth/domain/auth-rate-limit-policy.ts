/**
 * G-12: the rate-limit policy for the auth endpoints (section 9). Pure policy: the values,
 * the identity normalization rule, the endpoint table and the route-coverage audit, with no
 * framework import, so the guard wiring and the tests share one source of truth.
 *
 * Two INDEPENDENT buckets are enforced on every protected endpoint:
 * - identity: one normalized identity may make `identity` requests per window, counted
 *   globally for that identity (no client IP in the key). This is the bucket that stops
 *   password and code guessing against one account, including guessing spread across many
 *   origins: moving to another IP does not buy a fresh identity budget.
 * - ip: one client IP may make `ip` requests per window, counted independently of identity.
 *   This is the bucket that stops credential stuffing (many identities, one origin) and
 *   bounds how many distinct identity counters a single origin can create.
 * Neither key contains the other: the identity key is the hashed identity alone, and the ip
 * key is the client IP alone. Both are evaluated on every request, the ip bucket first, so a
 * request the identity bucket rejects has already been counted by the ip bucket (see
 * "IP counter semantics" below).
 *
 * IP counter semantics: the ip bucket counts every request that reaches the guard, including
 * requests that the identity bucket then rejects, because the ip bucket is evaluated first.
 * The identity bucket, by contrast, is not incremented for a request the ip bucket already
 * rejected. So the ip counter is a true per-origin request ceiling, and the identity counter
 * is a per-account attempt ceiling.
 *
 * Account-level throttling limitation (documented, not solved): because the identity bucket
 * is global per identity, a third party who deliberately burns one account's identity budget
 * can make that account's next requests fail for the duration of the block. Each block is
 * bounded (AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS, 60 s by default) and the library does not extend
 * an active block on further requests, so volume inside one block window cannot push its expiry
 * out. That bound holds per block, not per attacker: when the block expires the counter is reset
 * and the next rejected request sets a fresh 60 s block, so an attacker who keeps sending at a
 * rate above the identity limit re-arms blocking window after window and can hold a targeted
 * account blocked for as long as the attempts continue. Sustained periodic attempts are
 * therefore a denial of service against one account, not a bounded one-minute inconvenience.
 * This is a deliberate trade for closing the cross-IP bypass; it is NOT protection against
 * account-lockout DoS, and no such protection is claimed here.
 */

/**
 * Where a route's identity bucket key comes from. This is a per-route policy decision, never a
 * property of the request: the global JwtAuthGuard populates `req.auth` on @Public() routes too
 * whenever a Bearer token verifies, so "the token if it is there, otherwise the body email"
 * would let any token holder move a public credential request off the body identity and onto
 * their own account's bucket (the N-1 bypass).
 * - 'email': the normalized `email` field of the request body. Every public credential and code
 *   route declares this, so a token in the header cannot redirect the attempt.
 * - 'token': the verified `req.auth.userId`. Authenticated routes only, and never a body field.
 * A route with no identity dimension at all (refresh, logout) declares neither.
 */
export type AuthIdentitySource = 'email' | 'token';

export interface AuthEndpointPolicy {
  /** Requests per window for one normalized identity, counted across all client IPs. */
  readonly identity?: number;
  /**
   * The identity source for this route's identity bucket. Required when `identity` is set and
   * absent when it is not; `auditAuthIdentitySources` fails the audit otherwise.
   */
  readonly identityFrom?: AuthIdentitySource;
  /** Requests per window for one client IP, across every identity that IP presents. */
  readonly ip: number;
}

/** Default window: one minute, matching the public catalog limiter's default. */
export const AUTH_RATE_LIMIT_WINDOW_MS = 60_000;
/**
 * Default block after the identity bucket is exceeded. One minute: long enough that online
 * guessing at 10 attempts per minute is hopeless, short enough that a legitimate account hit
 * by someone else's traffic recovers quickly.
 */
export const AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS = 60_000;
/** Default block after the ip bucket is exceeded: short, because it is shared by a whole origin. */
export const AUTH_RATE_LIMIT_IP_BLOCK_MS = 60_000;
/** RFC 5321 caps an address at 320 characters; longer values are truncated before hashing. */
export const AUTH_RATE_LIMIT_MAX_IDENTITY_LENGTH = 320;

/**
 * Per-endpoint limits (requests per window). Handler names are the controller method names,
 * which is what the throttler resolves per request.
 *
 * Rationale:
 * - login 10/60: a person mistyping a password needs a handful of tries, and a client that
 *   signs in and out repeatedly must not lock itself out, so the identity limit is 10 per
 *   minute counted across every IP; 60 per minute per IP is sized for a shared NAT (an office
 *   or a test run) while still capping credential stuffing across accounts. The 60 s identity
 *   block is what makes guessing pointless: 10 attempts per minute per account, from anywhere.
 * - verify-email 10/60 and password/reset-confirm 10/60: the code space is 10^6 and the
 *   service's own MAX_CODE_ATTEMPTS and single-use codes bound guessing far below anything a
 *   limiter could add, so these limits are sized to tolerate a person retrying a mistyped code
 *   while still capping a script.
 * - resend-verification 3/10 and password/reset-request 3/10: every allowed request queues a
 *   real email, so these are the tightest identity limits; RESEND_COOLDOWN_SECONDS and
 *   DAILY_CODE_CAP remain the account-level backstop.
 * - register 5/30: account creation plus one email each. 5 per identity absorbs a retry loop
 *   on one address; 30 per IP stops scripted bulk signup without throttling a shared office
 *   NAT or a test suite that exercises the whole auth surface from one origin. Every account
 *   still has to pass email verification before it can sign in.
 * - refresh 60 and logout 60, ip only: the body carries a refresh token, which must never
 *   enter a tracking key, so these have NO identity dimension even when the body also carries
 *   an email field (a client may post one; it is ignored).
 * - password/change 5/60: authenticated, keyed by the verified token's user id (never the
 *   token, and never a body field), because each attempt costs an argon2 verification.
 *
 * `identityFrom` states the source for each entry instead of leaving it to request inspection:
 * every public credential/code route is 'email', and only the authenticated route is 'token'.
 */
export const AUTH_RATE_LIMIT_POLICY: Readonly<Record<string, AuthEndpointPolicy>> = Object.freeze({
  register: { identity: 5, identityFrom: 'email', ip: 30 },
  verifyEmail: { identity: 10, identityFrom: 'email', ip: 60 },
  resendVerification: { identity: 3, identityFrom: 'email', ip: 10 },
  login: { identity: 10, identityFrom: 'email', ip: 60 },
  refresh: { ip: 60 },
  logout: { ip: 60 },
  resetRequest: { identity: 3, identityFrom: 'email', ip: 10 },
  resetConfirm: { identity: 10, identityFrom: 'email', ip: 60 },
  changePassword: { identity: 5, identityFrom: 'token', ip: 60 },
});

/**
 * Routes in the auth module that are deliberately NOT throttled, as `Controller.method`. The
 * merchant tenants read is the caller's own store list: authenticated, no credential, no code,
 * no mail, already behind the JWT and role guards. Listing it explicitly keeps the route audit
 * honest: anything not in the policy table and not in this list fails the audit.
 */
export const AUTH_RATE_LIMIT_EXEMPT_ROUTES: readonly string[] = Object.freeze([
  'MerchantTenantsController.list',
]);

/**
 * A handler with no explicit entry is limited by this instead of being left unlimited: a new
 * auth route is protected the moment it exists, and the route audit fails until its real policy
 * is added. The fallback is not a substitute for registering a route.
 *
 * Its identity source is 'email' on purpose. An unregistered route is treated as a public
 * credential route, the source a caller cannot choose by attaching a token; a route that really
 * needs the token identity has to declare it, which is exactly the decision the audit demands.
 */
export const AUTH_RATE_LIMIT_FALLBACK: AuthEndpointPolicy = Object.freeze({
  identity: 3,
  identityFrom: 'email',
  ip: 10,
});

/** The policy for a handler; unknown handlers get the fail-closed fallback. */
export function authPolicyFor(handlerName: string): AuthEndpointPolicy {
  return AUTH_RATE_LIMIT_POLICY[handlerName] ?? AUTH_RATE_LIMIT_FALLBACK;
}

/** One audited route: the controller class name and the handler method name. */
export interface AuthRouteRef {
  readonly controller: string;
  readonly method: string;
}

/**
 * The routes that have neither an explicit policy entry nor a documented exemption. An empty
 * result means every route in the module is accounted for. A new route shows up here, which is
 * what makes the coverage test fail until someone decides its policy.
 */
export function auditAuthRoutes(routes: readonly AuthRouteRef[]): AuthRouteRef[] {
  return routes.filter(
    (route) =>
      AUTH_RATE_LIMIT_POLICY[route.method] === undefined &&
      !AUTH_RATE_LIMIT_EXEMPT_ROUTES.includes(`${route.controller}.${route.method}`),
  );
}

/**
 * Policy entries whose identity dimension and identity source disagree. An identity limit with
 * no source would charge every request to nobody, and a source with no identity limit would
 * never be used, so both are defects rather than choices. An empty result means every entry
 * states both or neither.
 */
export function auditAuthIdentitySources(): string[] {
  return Object.entries(AUTH_RATE_LIMIT_POLICY)
    .filter(([, policy]) => (policy.identity === undefined) !== (policy.identityFrom === undefined))
    .map(([endpoint]) => endpoint);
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
