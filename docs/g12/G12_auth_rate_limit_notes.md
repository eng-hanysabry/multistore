# G-12 auth rate limiting — implementation notes

Authorization: Telegram 83367323 / 83367330 / 83367332 / 83367333 and "نفذ" 83367675
(9 Dec 2026). Scope: G-12 only. DI-1, IP-8, IP-9, M9 and D7 are untouched, no Gate, Debt or
STM status is changed here, and this document does not claim any status change.

## What was missing

`@nestjs/throttler` 6.8.0 was already installed and wired, but only for public browsing:
`PublicCatalogThrottlerGuard` is applied with `@UseGuards` on `PublicCatalogController` and
`PublicBrandingController`. `docs/ip5/IP5_step9_notes.md` records that the auth endpoints were
deliberately left unaffected by that work. The account-level controls that existed before G-12
(`MAX_CODE_ATTEMPTS` per code, `RESEND_COOLDOWN_SECONDS`, `DAILY_CODE_CAP`) are per-account and
do not limit login at all, so an origin could guess passwords or codes at full speed.

## Protected endpoints

Every route on `AuthController` is covered by `@UseGuards(AuthThrottlerGuard)` on the
controller. Two independent buckets run per request: the identity bucket (client IP + the
identity presented) and the ip bucket (client IP across all identities). Limits are the policy
table in `src/modules/auth/domain/auth-rate-limit-policy.ts`; the window is 60 s by default.

| Endpoint | Identity / window | IP / window | Why |
| --- | --- | --- | --- |
| `POST /auth/login` | 10 | 60 | password guessing per account; credential stuffing per origin |
| `POST /auth/register` | 5 | 30 | mass account creation, one email each; email verification still gates sign-in |
| `POST /auth/verify-email` | 10 | 60 | 6-digit code guessing (10^6 space, plus MAX_CODE_ATTEMPTS and single-use codes) |
| `POST /auth/resend-verification` | 3 | 10 | every allowed request queues a real email |
| `POST /auth/password/reset-request` | 3 | 10 | email bombing and enumeration amplification |
| `POST /auth/password/reset-confirm` | 10 | 60 | code guessing plus a password change |
| `POST /auth/password/change` | 5 (user id) | 60 | argon2 cost, authenticated credential change |
| `POST /auth/refresh` | — | 60 | body carries a refresh token, so no identity dimension |
| `POST /auth/logout` | — | 60 | idempotent and cheap; flood guard only |

`GET /me/merchant/tenants` (`MerchantTenantsController`, same module) is **not** throttled: it
is an authenticated read of the caller's own stores with no credential, no code and no mail,
and it is already behind the global JWT and role guards. A handler with no entry in the policy
table is limited by `AUTH_RATE_LIMIT_FALLBACK` (3 identity / 10 ip), and a unit test fails until
a real policy entry is added, so a new auth route cannot ship unlimited.

Unchanged: every non-auth route. There is no global `APP_GUARD` for throttling, and
`/health/live` and `/health/ready` carry no limiter headers (asserted in the integration test).

## Tracking keys

- Identity bucket tracker: `clientIp | sha256(normalized identity)`.
- IP bucket tracker: `clientIp`.
- The library then hashes `AuthController-<handler>-<throttler>-<tracker>` into the counter key.

The only values that can become an identity are the request body's `email` field and, for
`password/change`, the `userId` of the already-verified access token (`user:` prefix, so it can
never collide with an address). Passwords, codes, `newPassword` and `refreshToken` are never
read into a tracker. The identity is hashed before it reaches the tracker string, so no address
appears in a counter key or a log line; a unit test asserts every stored key is 64 hex
characters and contains neither the address nor the password.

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
deployment cannot end up with two different answers about which proxy is trusted.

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

Block durations: `AUTH_RATE_LIMIT_IDENTITY_BLOCK_MS` (default 300 s) and
`AUTH_RATE_LIMIT_IP_BLOCK_MS` (default 60 s), with `AUTH_RATE_LIMIT_WINDOW_MS` (default 60 s).

## Tests

- `test/unit/auth-rate-limit-policy.spec.ts`: table completeness against the real controller,
  value sanity, normalization, fail-closed fallback.
- `test/unit/auth-throttler-guard.spec.ts`: real storage, real option factory: below-limit
  allow, first over-limit reject, window reset, block duration, per-endpoint buckets, casing
  bypass, spoofed headers, vercel mode, ip bucket across identities, refresh ip-only, user-id
  identity, no secret in any key, standard `Retry-After` on both buckets.
- `test/rls/auth-http-rate-limit.rls.spec.ts`: the same behavior over real HTTP against real
  PostgreSQL with RLS on, including the enumeration comparison, the tenant-value and
  invalid-body bypass attempts, the ip bucket release after its block, and health remaining
  unthrottled.
