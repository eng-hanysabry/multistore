# G-12 auth rate limiting — implementation notes

Authorization: Telegram 83367323 / 83367330 / 83367332 / 83367333 and "نفذ" 83367675
(9 Dec 2026), plus 83919967 (9 Dec 2026) for the two findings below: the policy key and the
identity-source audit. Scope: G-12 only. DI-1, IP-8, IP-9, M9 and D7 are untouched, no Gate,
Debt or STM status is changed here, and this document does not claim any status change.

## What was missing

`@nestjs/throttler` 6.8.0 was already installed and wired, but only for public browsing:
`PublicCatalogThrottlerGuard` is applied with `@UseGuards` on `PublicCatalogController` and
`PublicBrandingController`. `docs/ip5/IP5_step9_notes.md` records that the auth endpoints were
deliberately left unaffected by that work. The account-level controls that existed before G-12
(`MAX_CODE_ATTEMPTS` per code, `RESEND_COOLDOWN_SECONDS`, `DAILY_CODE_CAP`) are per-account and
do not limit login at all, so an origin could guess passwords or codes at full speed.

## Protected endpoints

Every route on `AuthController` is covered by `@UseGuards(AuthThrottlerGuard)` on the
controller. Two **independent** buckets run per request and neither key contains the other:

- the identity bucket: the normalized identity alone, with **no client IP in the key**, so one
  account has one budget across every origin it is tried from;
- the ip bucket: the client IP alone, across every identity that origin presents.

Both are enforced on every request and either one alone produces the 429. They are not collapsed
into a composite key: a composite would give each (identity, origin) pair its own budget, which
is exactly the cross-origin bypass the review found. The ip bucket is evaluated first, so a
request the identity bucket then rejects has already been counted against its origin; the
identity bucket is not incremented for a request the ip bucket already rejected. Limits are the
policy table in `src/modules/auth/domain/auth-rate-limit-policy.ts`; the window is 60 s by
default.

| Endpoint | Identity / window | Identity source | IP / window | Why |
| --- | --- | --- | --- | --- |
| `POST /auth/login` | 10 | body `email` | 60 | password guessing per account; credential stuffing per origin |
| `POST /auth/register` | 5 | body `email` | 30 | mass account creation, one email each; email verification still gates sign-in |
| `POST /auth/verify-email` | 10 | body `email` | 60 | 6-digit code guessing (10^6 space, plus MAX_CODE_ATTEMPTS and single-use codes) |
| `POST /auth/resend-verification` | 3 | body `email` | 10 | every allowed request queues a real email |
| `POST /auth/password/reset-request` | 3 | body `email` | 10 | email bombing and enumeration amplification |
| `POST /auth/password/reset-confirm` | 10 | body `email` | 60 | code guessing plus a password change |
| `POST /auth/password/change` | 5 | verified token user id | 60 | argon2 cost, authenticated credential change |
| `POST /auth/refresh` | — | none | 60 | body carries a refresh token, so no identity dimension |
| `POST /auth/logout` | — | none | 60 | idempotent and cheap; flood guard only |

`GET /me/merchant/tenants` (`MerchantTenantsController`, same module) is **not** throttled: it
is an authenticated read of the caller's own stores with no credential, no code and no mail,
and it is already behind the global JWT and role guards. It is listed explicitly in
`AUTH_RATE_LIMIT_EXEMPT_ROUTES`.

The route audit does not use a hand-written controller list. The coverage test reads the
controllers from `AuthModule`'s own module metadata
(`Reflect.getMetadata(MODULE_METADATA.CONTROLLERS, AuthModule)`) and the routes from the route
metadata (`PATH_METADATA`) on each controller's prototype methods, then requires every
discovered route to be either in the policy table or in the exempt list. A controller added to
the module, or a route added to one of its controllers, is therefore audited without editing
the test, and the test fails until someone decides its policy. At runtime a route with no
entry is still limited by `AUTH_RATE_LIMIT_FALLBACK` (3 identity / 10 ip), so it cannot serve
unlimited in the meantime.

The policy table is keyed by `Controller.method`, not by the handler name alone, and every
resolution path in the guard (the ip limit, the identity limit, both trackers, the skip rule and
the header values those produce) resolves through one function, `authPolicyForContext`, which
reads the controller and the handler Nest selected for the request. A handler name is not a
route: with a handler-name-only key, a second controller that defined `changePassword` inherited
`password/change`'s authenticated entry, declared `identityFrom: 'token'`, found no verified user
on a public request, and skipped the identity bucket entirely, leaving only the ip bucket. Now a
route with no entry of its own gets the fail-closed fallback, and the coverage audit compares the
same `Controller.method` pair against the routes the module actually serves.

The audit also checks the declared identity source against the route's own authentication
requirement. It reads Nest's `IS_PUBLIC_KEY` metadata on each handler, then on its controller, the
order `JwtAuthGuard` uses, and requires a protected route with an identity bucket to declare
`identityFrom: 'token'` and a public route with an identity bucket to declare `'email'`. A route
with no identity dimension is valid either way, and an exempt route is not throttled at all so it
is not checked. An unregistered protected route is reported by both audits, because the fallback
it receives is `'email'`. The shipped table satisfies the rule: `password/change` is the only
protected route with an identity bucket and it declares `'token'`; the six public credential and
code routes declare `'email'`; refresh and logout have no identity dimension.

Unchanged: every non-auth route. There is no global `APP_GUARD` for throttling, and
`/health/live` and `/health/ready` carry no limiter headers (asserted in the integration test).

## Tracking keys

- Identity bucket tracker: `sha256(normalized identity)`. No client IP, no other field.
- IP bucket tracker: `clientIp`.
- The library then hashes `AuthController-<handler>-<throttler>-<tracker>` into the counter key.

The identity source is a per-route policy field, `identityFrom` in the policy table, not a
property of the request:

- `'email'`: the normalized `email` field of the request body. Every public credential and code
  route declares it: register, verify-email, resend-verification, login,
  password/reset-request, password/reset-confirm.
- `'token'`: the verified `req.auth.userId`, prefixed `user:` so it can never collide with an
  address. `password/change` is the only route that declares it.
- neither: no identity dimension (refresh, logout).

The source is never inferred from the presence of `req.auth`. That is the N-1 fix. The global
`JwtAuthGuard` populates `req.auth` on `@Public()` routes too whenever a Bearer token verifies,
so the previous rule of "the token if present, otherwise the body email" let any token holder
move a public credential request off the body identity and onto their own account's bucket: k
valid tokens bought k x 10 login attempts per minute against one target account, bounded only
by the per-IP bucket. Now a valid token on `POST /auth/login` (or verify-email,
resend-verification, password/reset-request, password/reset-confirm) changes nothing: the
attempt is charged to the address in the body, and `password/change` is charged to the token's
user id even when the body carries a different address. There is no fallback between the two
sources, so neither a token nor a body field can select the other identity.

Passwords, codes, `newPassword` and `refreshToken` are never read into a tracker. The identity
is hashed before it reaches the tracker string, so no address appears in a counter key or a log
line; a unit test asserts every stored key is 64 hex characters and contains neither the address
nor the password.

Normalization is `trim` + `toLowerCase` (plus a 320-character cap), which matches what
`AuthService` does to the address before lookup, so `USER@Example.com` is charged to the same
bucket as `user@example.com`. A non-string JSON value is coerced rather than dropped, so a
malformed body shares a bucket instead of skipping the identity dimension. Requests that fail
DTO validation still consume the bucket, because the guard runs before the pipe: an invalid body
is never a way to get a free attempt.

## Client IP and trusted proxies

`resolveClientIp` (moved out of `PublicCatalogThrottlerGuard` into
`src/common/http/trusted-client-ip.ts`, behavior unchanged) is shared by both throttlers:

- `none` (default): the socket IP; every client-sent forwarded header is ignored.
- `vercel`: only the leftmost `x-vercel-forwarded-for`; `x-forwarded-for` is never read.
- Malformed or missing values fall back to the socket IP, and IPv6 is normalized to its /64.

`AUTH_RATE_LIMIT_TRUSTED_PROXY` defaults to the value of `PUBLIC_CATALOG_TRUSTED_PROXY`, so one
deployment cannot end up with two different answers about which proxy is trusted. In production
neither variable may be omitted: `parseConfig` refuses to start unless one of them is set
explicitly, so a deployment cannot silently inherit a default that reads a header it does not
control (which would let a caller choose its own ip bucket). This is startup validation of a
stated assumption, not proof of origin: `vercel` is correct only while the API origin cannot be
reached except through Vercel, and code cannot establish that. Confirming the platform's edge
behaviour is an operational check, and the notes do not claim it was performed here.

## Storage and multi-instance limitation

Storage is the library's in-memory `ThrottlerStorageService`: process-local, per application
instance. **This is not distributed enforcement.** With N API instances the effective limit is
N times the configured limit, because each instance counts only the requests it served. The
library sweeps idle records every 60 s, so counters are released after their window, and a
single origin can create at most its ip-bucket limit of distinct identity counters per window,
which bounds memory growth from attacker-controlled identities.

Redis or a database-backed limiter was deliberately **not** introduced: the existing
architecture enforces the policy correctly on one instance, and the spec forbids adding
infrastructure before establishing that it is insufficient. Making the limit exact across
instances is a separate infrastructure decision, not part of G-12.

## HTTP 429 contract

An exceeded bucket returns `429` with the same safe envelope as every other API error
(`code: RATE_LIMITED`, a generic message, a `requestId`) through the existing
`ThrottlerErrorFilter`, plus the standard `Retry-After` header in seconds. The guard rewrites
the library's `Retry-After-ip` name back to `Retry-After`, so the header a client sees does not
depend on which of the two buckets tripped; the informational `X-RateLimit-*` /
`X-RateLimit-*-ip` headers keep their suffix so both buckets stay observable. The response is
identical for a real and an unknown address, so the limiter adds no account-enumeration signal.

The guard also rewrites `X-RateLimit-Limit`, `X-RateLimit-Remaining` and `X-RateLimit-Reset` on
a 429 from the detail of the bucket that actually blocked the request, so those headers describe
the limiter that answered rather than whichever bucket happened to be evaluated first. On a
successful request the unsuffixed headers describe the identity bucket and the `-ip` headers
describe the origin bucket.

Block durations: `AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS` (default 60 s), `AUTH_RATE_LIMIT_IP_BLOCK_MS`
(default 60 s) and `AUTH_RATE_LIMIT_WINDOW_MS` (default 60 s). The identity block is one minute:
long enough that online guessing at 10 attempts per minute is hopeless, short enough that an
account hit by someone else's traffic recovers quickly.

## Identity block lifecycle and account-lockout DoS

The identity block is set when the identity bucket is exceeded and lasts
`AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS`. While it is active every request for that identity gets the
429 before the handler runs, and further requests do not extend it: the library keeps the
original block expiry and only resets the counter after the block and the window have passed, so
volume inside one block window cannot push its expiry out. A unit test hammers a blocked bucket
and then asserts the account is served again on schedule.

That bound is per block, not per attacker. Once the block expires the counter is reset, and the
next rejected request sets a fresh block. An attacker who keeps sending at a rate above the
identity limit therefore re-arms blocking window after window, and sustained periodic attempts
can keep a targeted account effectively locked out for as long as they continue. This is an
account-lockout / denial-of-service tradeoff of the identity-level bucket; it is not a claim that
a single block's timer is extended, because no request ever moves an active block's expiry, and
the block duration itself is unchanged (60 s by default). No lockout mechanism beyond the
identity bucket is added here.

Because the bucket is per account and no longer per (account, origin), a third party who burns
one account's budget can make that account's next requests fail for the length of the block. This
is the deliberate trade for closing the cross-IP bypass, and it is **not** protection against
account-lockout DoS; no such protection is claimed. The account-level controls that already
existed (`MAX_CODE_ATTEMPTS`, `RESEND_COOLDOWN_SECONDS`, `DAILY_CODE_CAP`) are unchanged and still
bound the flows they covered.

## Tests

- `test/unit/auth-rate-limit-policy.spec.ts`: route coverage over the controllers discovered
  from `AuthModule` metadata (including a controller added to the module metadata and a route
  added to an existing controller, both of which must fail the audit), the exemption list, table
  completeness, the identity source declared per route, value sanity, normalization, fail-closed
  fallback. Also the controller-aware key (two controllers with the same handler name resolving to
  different policies, and an unregistered colliding route failing the coverage audit) and the
  identity-source rule against `IS_PUBLIC_KEY` (a protected route declaring `'email'`, a public
  route declaring `'token'`, routes with no identity dimension, an unregistered protected route,
  and a controller-level `@Public()`).
- `test/unit/auth-throttler-guard.spec.ts`: real storage, real option factory. Identity shared
  across origins; ip shared across identities; both counted independently; 429 from either
  bucket alone; the identity block expiring on the configured duration and not being extended by
  repeated requests; `password/change` keyed on `req.auth.userId` regardless of `body.email`; a
  valid token that cannot move login (or any other public credential route) off the body email,
  and rotating tokens that still share one address bucket; refresh and logout ip-only with no
  identity bucket from a body email; `Retry-After`, `X-RateLimit-Limit` and `X-RateLimit-Remaining`
  matching the bucket that limited; the unchanged `ThrottlerException`; spoofed headers ignored in
  `none` mode; vercel leftmost-value and malformed-header fallback; no secret or unhashed
  identity in any key; two controllers sharing a handler name getting their own limits, identity
  source, headers and counters.
- `test/rls/auth-http-rate-limit.rls.spec.ts`: the same behavior over real HTTP against real
  PostgreSQL with RLS on: one identity budget across client origins, the ip bucket across
  identities, per-bucket `Retry-After`/`X-RateLimit-*`, block release, refresh and logout
  ip-only, `password/change` on the token user id, a valid token that cannot move login,
  verify-email or password/reset-confirm off the body email (and rotating tokens that buy
  nothing), the enumeration comparison, the tenant-value and invalid-body attempts, and health
  remaining unthrottled.
