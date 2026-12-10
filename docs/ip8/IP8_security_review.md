> **Status note, added after this review on 10 December 2026.** S7 (Gmail OAuth start) was
> subsequently decided by the user on 10 December 2026 (user message 90687306) as an accepted
> out-of-scope deferral: the operator script `scripts/gmail-authorize.ts` stays unchanged, and no
> server-side OAuth surface is added (no Super Admin endpoint, no OAuth callback, no redirect
> allowlist, no new OAuth architecture). GAP-1 below is therefore closed as an accepted deferral
> rather than an open finding, and it is not a pending product decision. This note does not say S7
> is implemented, and it passes or closes no gate. The body below is the reviewer's original text,
> left verbatim as written at review time.

---

# IP-8 Super Admin — independent security review

Repository `eng-hanysabry/multistore`. Draft PR #16, branch `feat/ip8-admin-foundation`.
Base `fd7ad5017668d94f4a440502657cf9538b3e0f9d`, head reviewed `4c8260ec2ef65ec3a9071686295d8f64b4a46c3c`.
Complete diff reviewed: 89 files, 12,092 insertions, 60 deletions (every added file read in full,
including tests, migrations, contracts, CI and docs).

Reviewer did not write this code and did not rely on the PR's summaries. Where the PR or the docs
made a cheap-to-check claim, the claim was checked against the code, the generated contract, or a
running instance.

## Verdict

**No blocking or high-severity security defect was found.** The authorization boundary holds up
under direct attack attempts: the role claim is only a filter, the database re-read is the
authority, step-up is bound to the session with a server-side five-minute window, every
privileged write and its audit row commit in one transaction, and every `/admin/*` route is
guarded with a boot-time assertion that I proved fires.

Two things stop IP-8 from being *complete* as the plan defines completion, and neither is a
security defect in the shipped code:

1. **S7 is absent** (plan Batch 4, Definition of Done "S7 implemented"). Deliberately deferred,
   reported as a gap.
2. **Three test categories the plan requires do not exist** (audit-writer failure handling, S1–S4
   failure/rollback, tenant-cache consistency). The security guarantees they would cover are
   argued in comments but never exercised.

Everything else below is low severity or an observation.

---

## 1. Findings by severity

### BLOCKER

None.

### HIGH

None.

### MEDIUM-1 — The audit-failure, rollback and cache-consistency tests the plan requires do not exist

**Where.** Plan §6 Batch 1 ("Audit writer failure handling"), Batch 2 ("Cache invalidation or
consistency behavior", "Failure and rollback behavior where applicable"). Code the tests should
cover: `api/src/modules/admin/application/admin-audit-writer.ts:58-73`
(`recordOutsideTransaction`), `api/src/modules/admin/application/admin-service.ts:443-500`
(`audited`, the FAILED path), `api/src/infrastructure/prisma/prisma-tenant-resolver.ts:8-42`
(the 60-second tenant cache).

**Evidence.**

```
$ grep -rn "FAILED" api/test/rls/admin-http.rls.spec.ts api/test/rls/admin-route-protection.rls.spec.ts api/test/unit/admin-rules.spec.ts
api/test/unit/admin-rules.spec.ts:47:    expect(AUDIT_OUTCOMES).toEqual(['ALLOWED', 'REJECTED', 'FAILED']);
```

That single line is the only mention. No test ever produces a `FAILED` audit row, no test makes
an audit insert fail, no test asserts that a failed operation left no partial change behind, and
no test asserts anything about the tenant cache after S3. There is no unit test of
`AdminService`, `AdminAuditWriter` or `AdminStepUpService` at all; the two admin unit files test
pure functions only.

**Reproduction.** Read the two admin suites' test names (`grep -n "it(" api/test/rls/admin-*.ts
api/test/unit/admin-*.ts`): 20 cases, none of them a failure or rollback case.

**Security impact.** Two load-bearing guarantees of this milestone are unverified:
"a privileged change cannot commit without its audit row" and "a failed operation leaves nothing
behind". `recordOutsideTransaction` deliberately swallows its own failure
(`admin-audit-writer.ts:66-72`), so a broken audit sink on the FAILED path is silent by design.
If either guarantee regressed, every existing test would still pass. The plan explicitly says a
passing related unit test does not dismiss a finding; here there is not even that.

**Recommended fix.** Three small tests, no production code change:
1. Unit test `AdminAuditWriter` with a `db.transaction` double that rejects: assert
   `recordOutsideTransaction` resolves, logs once, and never throws; assert `write` propagates
   so the caller's transaction aborts.
2. RLS test: make the audit insert fail for one call (revoke `INSERT` on `audit_log` from
   `multistore_admin` for the duration, or inject a repository double that throws on
   `insertAudit`) and assert the tenant/membership row was **not** written and the answer is 503.
3. RLS test for the cache: the measurement in §2 below (200 immediately after suspend, 404 after
   61 s) is the test the plan asked for; it takes 62 seconds and can be tagged slow.

**Blocks the milestone?** It does not block the code. It does block the plan's Batch 1/Batch 2
exit conditions and the Definition of Done item "Tenant cache behavior verified", so it should be
closed before IP-8 is declared complete.

### LOW-1 — The published contract says `204` for S4 revoke; the route answers `200` with a body

**Where.** `api/src/modules/admin/presentation/admin-membership.controller.ts:93-111`
(`@Delete(':userId')` with `@ApiNoContentResponse`, no `@HttpCode(204)`),
`contracts/openapi.json` → `DELETE /admin/tenants/{tenantId}/memberships/{userId}` → `"204"`,
`api/test/rls/admin-http.rls.spec.ts:389-398` (`expect(200)`, `body.status === 'REVOKED'`).

**Reproduction.** Start the app, call the route with a valid step-up, observe `200` and a JSON
body; `npm run contract:check` still passes, so the contract is internally consistent and
externally wrong.

**Security impact.** None directly. It is a contract-accuracy defect: a client generated from
`contracts/openapi.json` expects no body, and the Flutter client already calls
`deleteNoContent` (`app/lib/features/admin/data/admin_api.dart:53-59`), so the two halves of the
repo disagree about the response shape. Dio tolerates the extra body today, which is why nothing
fails.

**Recommended fix.** Pick one and make all three agree: add `@HttpCode(204)` and return nothing,
or document `200` with `AdminMembershipViewDto` and change the Flutter call to `deleteJson`.

**Blocks the milestone?** No.

### LOW-2 — Two documentation statements contradict the implementation

**Where.**
- `docs/ip8/IP8_admin_module.md:33-39`: "the session row is read (ended or expired session →
  401)" and "answers `403 FORBIDDEN` (or `401` when the session is gone)". The guard returns
  **403** for a revoked or expired session (`super-admin.guard.ts:127` →
  `deny('session_not_active', 'forbidden')`), and the same PR's
  `docs/ip8/IP8_backend_notes.md` says so correctly ("A revoked session answers 403, not 401"),
  as does the RLS test.
- `api/src/modules/admin/presentation/admin-dto.ts:15-16`: the OpenAPI description for the error
  `message` field reads "Stable reason, never a message", but `admin-error.filter.ts:127-136`
  sends fixed human-readable text and puts the reason only in the audit row.

**Security impact.** None. Documentation that disagrees with behaviour is how a later reviewer
mis-reads a 403 as a bug and "fixes" it into a 401.

**Recommended fix.** Correct both sentences.

**Blocks the milestone?** No.

### LOW-3 — The privileged role holds write/read grants no IP-8 operation uses

**Where.** `api/prisma/migrations/20261126160002_ip4_identity_tenancy/migration.sql:186-189`
(`GRANT SELECT, INSERT, UPDATE, DELETE ON memberships TO multistore_admin`),
`20261127221500_ip5_catalog_and_media/migration.sql:162-164` (`SELECT` on `categories`,
`products`, `media_assets`), `20261128120000_ip6_branding_and_contact/migration.sql:42`,
`20261128120001_ip6_favorites/migration.sql:37`.

**Evidence.** The only membership write IP-8 performs is `UPDATE memberships SET status`
(`prisma-admin-repository.ts:189-203`); `DELETE` is never issued. No admin code path selects from
products, media, categories, branding or favorites — S1/S2/S3 read `tenants`, S4 reads `users`
(column-restricted) and `memberships`, S5/S6 read `audit_log` and the health ports.

**Security impact.** Least-privilege gap on the one credential whose whole purpose is to be
narrower than the owner role. If `ADMIN_DATABASE_URL` leaked, the holder could delete merchant
memberships (denying merchants access) and read every tenant's catalog, branding and favourites
content — capability the admin surface never exercises and the design does not describe.

**Recommended fix.** Revoke `DELETE` on `memberships` from `multistore_admin`. Either drop the
unused `SELECT`s or record, in the admin docs, which future operation each is held for. Both are
one-line migrations and change no behaviour.

**Blocks the milestone?** No, but worth doing before the credential exists outside a test
database.

### LOW-4 — Anonymous traffic to `/admin/*` is neither throttled nor audited, and the policy comment says otherwise

**Where.** `api/src/modules/admin/domain/admin-rate-limit-policy.ts:5-17` claims the ip bucket is
the ceiling on "an unauthenticated caller [who] can reach that write". The global `JwtAuthGuard`
is registered as `APP_GUARD` (`api/src/modules/auth/auth.module.ts:82-85`) and runs **before**
the controller-level `AdminThrottlerGuard`, so a request with no token is answered 401 by the
global guard and never reaches either the throttle or the audit writer.

**Reproduction.** `curl -i https://<host>/admin/tenants` with no `Authorization` header, in a
loop: every response is 401 `UNAUTHENTICATED`, no `Retry-After` ever appears, and `audit_log`
stays empty. Confirmed by the suite's own first case
(`admin-http.rls.spec.ts:117-126`), which asserts `auditRows()` is `[]`.

**Security impact.** Low, and the *absence* of an audit write is the right call (auditing
anonymous 401s would make `audit_log` an unauthenticated write target). The gap is the other
half: anonymous probing of the admin surface is unlimited per origin. Each such request costs a
JWT parse and no database work, so this is a cheap-probe surface rather than a DoS amplifier, and
every other unauthenticated route in the API behaves the same way.

**Recommended fix.** Either register a throttler as an `APP_GUARD` ahead of the auth guard, or
correct the policy comment to say the ip bucket bounds *attributable* refusals only.

**Blocks the milestone?** No.

### GAP-1 — S7 (Gmail OAuth start) is not implemented

**Where.** Plan §6 Batch 4 (S7), Definition of Done "S7 implemented" and "S1–S7 screens
implemented". `admin-route-inventory.ts:13-17` records the omission; `IP8_backend_notes.md`
(last section) explains why: no server-side callback route, no redirect allowlist, and the
current one-time authorization is the operator script `api/scripts/gmail-authorize.ts`.

**Assessment.** The reasoning is sound and honest: a server-side S7 needs a redirect URI, a
callback route with the account allowlist, and a token destination the API can write. Inventing
that inside IP-8 would have been worse than leaving it out. But the milestone's own Definition of
Done lists S7, so IP-8 cannot be marked complete while it is missing. This is a scope gap for a
product decision, not a defect.

**Blocks the milestone?** Yes, as a completion gate. No code fix is recommended until the product
decision exists.

### Observations (no action required for this milestone)

- **S3 does not invalidate the tenant cache, and that is within the approved window.** Measured
  on a running instance: after `PATCH /admin/tenants/:id {"status":"SUSPENDED"}`, the storefront
  path `GET /t/<code>/products` answered **200** immediately and **404** after 61 seconds (see
  §2). The cache TTL is 60 s (`prisma-tenant-resolver.ts:8`) and spec 6.7 names that window, so
  the plan's requirement ("not … beyond the approved consistency window") is met by inheritance
  rather than by new code. An operator suspending a tenant for abuse should expect up to 60 s of
  continued public service per instance.
- **Any authenticated non-admin can write audit rows.** A valid Customer/Merchant token hitting
  the 8 admin routes produces one `REJECTED` row per call, bounded by the ip bucket (60/min on
  reads, 30/min on writes, per instance). With `audit_log` having no retention policy (the PR's
  own known limitation 4), that is a slow growth vector available to any account holder. It is
  the deliberate price of ADM-03 and the throttle is the right mitigation; noting it because the
  retention half is still open.
- **S6 refusals are stored under `ADMIN_UNRECOGNIZED_ROUTE`**, which is not in
  `ADMIN_ACTION_NAMES`, so S5 cannot filter for them by action. They are visible unfiltered. A
  named constant in the filterable set would be tidier.
- **No database-level tie between `sessions.mode = 'SUPER_ADMIN'` and `users.is_super_admin`.**
  The IP-8 migration widens the CHECK (`migration.sql:50-53`) and the `session_issue` policy does
  not constrain `mode`, so a bug in `AuthService.login` could mint a SUPER_ADMIN-role token for
  an ordinary account. It would still get 403 from the guard's database re-read (I proved the
  equivalent with a hand-forged token, §2), and IP-7's `MERCHANT` mode is enforced the same way,
  so this is consistent with the codebase rather than a new weakness. A trigger mirroring
  `users_protect_sensitive` would be belt and braces.

---

## 2. Attacks I ran myself

Throwaway Jest spec against a real Nest app, real PostgreSQL, RLS on, `ADMIN_DATABASE_URL` as
`multistore_admin` (deleted after the run; nothing pushed, branch untouched).

| Probe | Result |
| --- | --- |
| Hand-signed token, valid HS256 with the app secret, `{sub: <merchant id>, role: "SUPER_ADMIN", sid: <that user's real session>}` → `GET /admin/tenants` | **403 `FORBIDDEN`**, and exactly one `ADMIN_TENANT_LIST:REJECTED` audit row with `actor_user_id` = the merchant. The claim buys nothing. |
| Login as Super Admin, `POST /auth/refresh` after `is_super_admin` is cleared | **401**, and the session row gets `revoked_at` set. A cleared flag cannot keep rotating tokens. |
| Step-up earned in session A, then `PATCH /admin/tenants/:id` from session B of the same account | **403 `STEP_UP_REQUIRED`**. |
| Suspend a tenant that was just resolved through the storefront, then re-request the storefront path | **200 immediately**, **404 after 61 s**. The 60-second window is real and bounded, not unbounded. |
| Boot the app with one extra uninventoried controller at `GET /admin/rogue` | Startup **fails**: `Admin route protection check failed: GET /admin/rogue: not_in_inventory …`. The Phase 3 assertion is wired, not decorative. |

## 3. What I executed

Environment: Node 24.24.0, PostgreSQL **19.0** (the box had no server binaries; see §5),
`NODE_OPTIONS=--max-old-space-size=3200`.

| Check | Result |
| --- | --- |
| `npx jest --selectProjects unit` | 32 suites / **405 tests pass** |
| `npx jest --selectProjects rls --runInBand` (24 suites, run in two batches) | **345 of 346 pass**; the one failure is `ip5.rls.spec.ts` "ON DELETE RESTRICT", which asserts PostgreSQL 16's message text `/violates foreign key constraint/i` and PostgreSQL 19 words it `violates RESTRICT setting of foreign key constraint`. Environmental, in a file this PR does not touch. |
| `npm run typecheck` | clean |
| `npm run lint` | 0 problems |
| `npm run format:check` | clean |
| `npm run lint:migrations` | 7 sql files, 154 source files, 0 violations |
| `npm run contract:check` | "contracts/openapi.json is up to date" |
| Test counts claimed by `IP8_final_test_report.md` (56 suites / 751 tests; 24 RLS suites / 346 tests) | **match exactly** what I measured (405 unit + 346 RLS = 751) |

The report's head is `99bbb81`, one commit behind the reviewed head; `git diff 99bbb81 4c8260e`
is the report file alone, so its numbers still describe the reviewed code.

---

## 4. Answers to the 22 review questions

**1. Can an ordinary authenticated user access any admin endpoint?**
No. `SuperAdminGuard` requires the verified token's role to be `SUPER_ADMIN` and then re-reads
`users.is_super_admin`, `users.status` and the session row (`super-admin.guard.ts:92-133`). A
Customer/Merchant token gets 403 on all eight routes: the route sweep drives every inventory row
(`admin-route-protection.rls.spec.ts:178-203`), and I separately proved a forged `SUPER_ADMIN`
claim for a non-admin account gets 403 with an audit row. `RolesGuard` is deliberately not used on
admin controllers so the refusal reaches the audit writer.

**2. Can an unauthenticated user access any admin endpoint?**
No. The global `JwtAuthGuard` rejects a missing or invalid Bearer token with 401 before any
admin guard runs; the sweep asserts 401/403 for every inventoried route and the first
`admin-http` case asserts the 401. No admin controller carries `@Public()` (grep: none).

**3. Can a revoked Super Admin continue using a stale authorization state?**
No. Three independent checks: the per-request re-read in the guard (flag cleared, account
disabled, session revoked or expired → 403); the refresh path
(`auth-service.ts:205-218`), which re-reads the flag and revokes the session; and the DB trigger
that forbids changing `is_super_admin` through any application role. Verified: the RLS case flips
the flag, the status and the session and each stops the very next call, and my probe shows a
refresh after a flag clear is refused with the session revoked. Worst case is bounded by the
15-minute access-token life only if the guard's read itself fails — and a failed read fails
closed (403).

**4. Can a client manipulate a role or tenant identifier to gain access?**
No. The role comes from the signed token (`jwt-access-token-signer.ts:35-65`, HS256 pinned,
issuer/audience/claims checked) and is then only a filter; the tenant comes from the path and is
validated as a UUID and loaded server-side; a `tenantId` in a body is rejected as an unknown
field (`admin-rules.ts:99-113`, exercised by the "smuggled tenantId" case). I forged a token with
`role: SUPER_ADMIN` and it got 403.

**5. Can an admin operation cross tenant boundaries?**
Not in the sense that matters: a Super Admin has platform-wide scope by design, so "cross-tenant"
is the job. What is enforced is that every tenant-scoped operation names its tenant in the path,
the tenant must exist (`findTenant` → 404 otherwise), and every read/write carries an explicit
`tenant_id` predicate (`prisma-admin-repository.ts:164-203`). An unknown tenant id is 404 with a
`REJECTED` audit row carrying that id, which is what the RLS case asserts. No operation derives a
tenant from a client-supplied body, and none widens a merchant's own visibility.

**6. Can an operation bypass the audit writer?**
No privileged write does. `AdminService.audited` runs the operation and its audit row in one
transaction (`admin-service.ts:448-500`); a rejected call commits its `REJECTED` row then throws;
a failure rolls back and the `FAILED` row is written in its own transaction. The step-up insert
and its audit row share a transaction (`step-up-service.ts:87-103`). The guard writes one row per
refusal. Two documented exceptions: S6 success writes nothing (spec 19.3 marks it unaudited) and
a throttle rejection writes nothing. See MEDIUM-1: the FAILED path has no test.

**7. Are denied operations audited where required?**
Yes for every attributable refusal: wrong role, cleared flag, disabled account, revoked session,
missing or expired step-up, validation, conflict, unknown resource. One row per refusal, with the
actor, the action, the target tenant and the request id the response carries. Anonymous 401s are
not audited, by design and documented in the PR notes; I agree with that tradeoff (see LOW-4).

**8. Can audit data leak secrets or personal information?**
No. `sanitizeAuditDetail` keeps only eight allowlisted keys with primitive values, truncated to
120 characters (`admin-rules.ts:276-306`); the password, tokens and headers are never passed to
it; the RLS suite asserts the audit rows do not contain the password or a created tenant's name.
S5 never selects `detail` (`prisma-admin-repository.ts:229-239`). The actor is stored as a UUID,
not an email.

**9. Can audit log viewing bypass its own audit requirements?**
No. `GET /admin/audit-log` goes through the same `audited()` path and writes its own
`ADMIN_AUDIT_READ:ALLOWED` row in the same transaction as the read, so a read that returns rows
also records itself. The filter only accepts the known action names, so it cannot be used as a
free-text probe against the table.

**10. Can S3 or S4 execute without valid step-up authentication?**
No. Two checks: `StepUpGuard` before the handler and `requireStepUp` inside the write transaction
(`admin-service.ts:414-422`), so an expiry or a concurrent request cannot slip between them. A
Super Admin with no step-up gets 403 `STEP_UP_REQUIRED` on all three routes; the malformed-id case
shows the gate runs even before parsing, so a caller without step-up learns nothing about the
resource.

**11. Can an expired step-up session be reused?**
No. `findValidStepUp` requires `expires_at > at` with the server clock
(`prisma-admin-repository.ts:270-295`), and the table CHECK forbids any window longer than five
minutes, so even a malicious writer cannot create a longer one. The RLS case inserts a genuinely
expired row (allowed by the CHECK) and gets `STEP_UP_REQUIRED`.

**12. Can a step-up verification be reused by another account?**
No. The row is keyed by `(user_id, session_id)` and both come from the verified token, never from
the request. Verified twice: the PR's case and my own (session B of the same account is refused).

**13. Can password verification be abused as a password oracle?**
Not practically. The endpoint requires a verified `SUPER_ADMIN` token first, so an ordinary user
cannot probe it at all. A wrong password and an unverifiable account give the same 403 and the
same audit reason (`step-up-service.ts:69-82`), and an unreadable hash still costs one argon2
verification against the same dummy hash the login flow uses. Guessing is bounded to 5/min per
account and 20/min per origin. The remaining signals are a 400 for a malformed body (a shape
error, not a credential answer) and response timing on argon2, which is the same cost whether or
not the account exists.

**14. Is the five-minute validity enforced server-side?**
Yes, in three places: `STEP_UP_WINDOW_MS` computes the expiry from the server clock on insert; the
`admin_step_up` CHECK `expires_at <= verified_at + interval '5 minutes'`; and the lookup compares
against the server's `now` inside the transaction. Nothing about the window lives on the client —
the Flutter dialog keeps only the typed password in memory for one call.

**15. Does every `/admin/*` route have the correct protection?**
Yes, for the eight registered routes. Each carries `AdminThrottlerGuard` then `SuperAdminGuard`,
with `StepUpGuard` on exactly S3 and S4; `AdminRouteProtectionAssertion` compares what Nest
actually registered against the inventory at `onModuleInit` and refuses to boot on a mismatch. I
proved the boot failure by adding an uninventoried `GET /admin/rogue`; the app refused to start
with the exact route named. The RLS suite repeats the comparison on a live app and checks that
stripping the guards is reported (so the check is not passing by looking at nothing).

**16. Are there undocumented or unjustified route exemptions?**
No. `ADMIN_ROUTE_EXEMPTIONS` is empty, a unit test asserts it stays empty, and the eight routes in
the inventory match the eight in the docs table and the eight in `contracts/openapi.json`. The one
deliberate difference is S6 being unaudited on success, which is a spec decision, documented in
three places, and asserted by a test.

**17. Does the privileged database connection have excessive access?**
Mostly no, with one gap. The connection is a single client built from an explicit
`ADMIN_DATABASE_URL`, refuses to fall back to `DATABASE_URL`, is reachable only inside
`AdminModule`, is exposed only as `transaction()`, and the config parser rejects a login that is
not `multistore_admin`. Authorization reads and password verification deliberately run on the
ordinary connection instead, so the admin role needs no grant on hashes (ADM-05 holds: its `users`
grant is `SELECT (id, email, status, created_at)`). The gap is LOW-3: `DELETE` on `memberships`
and read grants on catalog/media/branding/favorites that no IP-8 path uses.

**18. Can the Flutter application expose privileged credentials?**
No. The admin client carries only the user's own bearer token through the shared `ApiClient`; no
secret, key or service credential appears anywhere in `app/lib/features/admin/**` (grep for
`secret|api_key|token =` returns nothing). The step-up password is held in a controller for one
call and never persisted or logged (`admin_step_up_dialog.dart:4-49`).

**19. Can Flutter route handling be mistaken for backend authorization?**
Not by the code, and the docs say it plainly in four places. `admin_route_policy.dart` is labelled
a UX boundary; every admin screen re-checks `session.isSuperAdmin` and renders
`AdminAccessDeniedView` instead of cached data, so a stale provider cannot show a previous Super
Admin's tenant list to a different signed-in user on the same device; and every call is
re-authorized server-side, with the screen switching to Access Denied when the backend refuses.
The one thing the client cannot do is prove the claim itself — it trusts the role the API returned,
which is exactly the intended design because the backend re-reads the database on every request.

**20. Are error responses safe?**
Yes for admin routes: `AdminErrorFilter` maps every domain code to fixed text plus the request id,
with no driver message, no reason code and no stack. A missing tenant and a foreign tenant are
indistinguishable (404, same body). Unexpected errors are converted to `UNAVAILABLE` inside
`audited()` before they can escape. Non-`AdminError` exceptions would fall to Nest's default
generic 500, which is also safe. Successful admin responses carry `Cache-Control: no-store`.

**21. Are all required security tests actually executed?**
All tests that exist are executed and pass: 405 unit and 346 RLS cases locally (one environmental
failure explained in §3), and CI runs the same `test:all` with the coverage gate on `postgres:16`.
But the answer to the question as asked is **no**: three categories the plan requires do not
exist — audit-writer failure handling (Batch 1), S1–S4 failure/rollback and tenant-cache
consistency (Batch 2). See MEDIUM-1. Also unverified by me: the Flutter suites and the two CI
runs the report links, for the reasons in §5.

**22. Does the implementation introduce a new tenant-isolation regression?**
No, and I looked for one specifically. The two new RLS policies (`user_super_admin_self`,
`session_super_admin_self`) are scoped to `id/user_id = app.user_id`, which is set only from a
verified token or a verified refresh token, so they expose exactly the caller's own row — the same
shape as the existing CUSTOMER/MERCHANT self-reads. `app.role = 'SUPER_ADMIN'` is set only by the
identity reader and the refresh re-check, both server-side. Adding `SUPER_ADMIN` to `APP_ROLES`
does not let it satisfy any tenant policy (`tenant_resolve` and `tenant_self` still require
GUEST/CUSTOMER/MERCHANT), so a Super Admin cannot read tenant data through a merchant path. The
migration widens only `sessions.mode` and the `audit_log.outcome` CHECK, and touches no existing
policy. The IP-4 grant/policy suite (35 cases) and the full RLS suite still pass.

---

## 5. What I could not verify, and why

1. **Flutter gate.** No Flutter/Dart SDK on this box, so `flutter analyze`, the widget and
   navigation tests, the l10n parity check and the APK build were not run. I read the admin Dart
   code and its tests, but the report's "345 / 307 / 262 pass" figures are the author's, not mine.
2. **The two CI runs** (`48345671465`, `48345671506` at `99bbb81`). I did not open them; CI
   evidence in this review is limited to reading the workflow definitions (which do run
   `format:check`, `lint`, `typecheck`, `build`, `lint:migrations`, `contract:check`, `test:all`
   with coverage, and the Flutter gate) plus the fact that the same commands pass locally.
3. **PostgreSQL version.** The box had only the client for PostgreSQL 14; I ran the suites against
   a downloaded PostgreSQL 19.0 server on a unix socket in `/tmp/pgdata`, not the 16 the plan
   names. That is the source of the single `ip5` message-text failure. Nothing in IP-8 depends on
   a version-specific behaviour, but the exact-version run is still outstanding.
4. **Supabase-specific roles.** The migration revokes from `anon`, `authenticated` and
   `service_role` only if they exist; those roles are absent locally, so that branch is unexercised
   here. Unchanged from earlier milestones.
5. **The 60-second cache under multiple instances.** I measured one instance. The TTL is per
   process, so the bound holds per instance, but a deployment where instances start at different
   times was not exercised.
6. **`ADMIN_DATABASE_URL` provisioning.** The `multistore_admin` role is created by the test
   harness and `ops/backup/restore.sh`; no production provisioning of the credential or its
   secret was in scope, and I did not check any environment.
7. **S7's absence** is a product decision, not something I can verify as correct or incorrect.

---

# Addendum — review closure (head `4edfbb3c6c0a87c721928a645bc9988650b1745f`)

Reviewed the diff `4c8260e..4edfbb3` (12 files: 1 migration, 1 unit spec, 2 new RLS specs, 2
extended RLS specs, contract, DTO, controller, rate-limit comment, docs, and this review committed
verbatim into `docs/ip8/IP8_security_review.md`). Closures verified by running the tests, by
mutating the guarantee to prove the test bites, and by driving every admin route under the new
grants. No push, no branch edit; the working tree was left clean.

## Finding-by-finding

| Finding | State | What I verified |
| --- | --- | --- |
| MEDIUM-1 audit-failure / rollback / cache tests missing | **CLOSED** | All three exist and bite. Unit: `test/unit/admin-audit-writer.spec.ts`, 4 cases (write propagates; `recordOutsideTransaction` resolves, logs once, carries only action+outcome; succeeds through a fresh transaction; swallows a transaction-level failure). RLS: two new cases in `admin-http.rls.spec.ts` that break the sink by revoking a real grant. Cache: `admin-tenant-cache.rls.spec.ts` waits out the real TTL. |
| LOW-1 contract said 204, route returns 200 | **CLOSED** | `@ApiOkResponse({type: AdminMembershipViewDto})` + regenerated contract; `contract:check` passes; the route still answers 200 with the row. The Flutter `deleteNoContent` helper is now stale by name but not by behaviour (Dio accepts any 2xx and the body is ignored). Cosmetic only. |
| LOW-2 doc statements contradicted the guard | **CLOSED** | `IP8_admin_module.md` now says a revoked or expired session is 403 `session_not_active` and only a missing/unverifiable token is 401; the OpenAPI `message` description now describes fixed human-readable text. Both match `super-admin.guard.ts:127` and `admin-error.filter.ts:127-136`. |
| LOW-3 excessive grants on `multistore_admin` | **CLOSED** | New migration `20261209190000_ip8_admin_least_privilege` revokes exactly `memberships:DELETE` and `SELECT` on `categories`, `products`, `media_assets`, `store_branding`, `favorites`. Verified the resulting grant set is exactly the ten entries S1–S6 need, and **drove S1, S2, S3 (with step-up), S4 grant and revoke, S5 and S6 over HTTP against an instance built from all eight migrations** — every route still works. `admin-grants.rls.spec.ts` also proves `DELETE FROM memberships` is refused with `42501` while the revoke path's `UPDATE ... SET status` still works. |
| LOW-4 anonymous traffic unthrottled, comment claimed otherwise | **CLOSED as a documentation fix** (the option I recommended) | `admin-rate-limit-policy.ts` now states the ip bucket bounds attributable traffic only and names anonymous probing as an open limitation. The underlying limitation remains and is recorded in the report; no production behaviour changed, which is correct for this milestone. |
| GAP-1 S7 absent | **OPEN** | Unchanged, correctly recorded as pending the product decision. |

## Mutation test: do the new tests actually bite?

I broke the guarantee on purpose rather than trusting the green run. Patching
`AdminAuditWriter.write` to swallow the repository error:

- `test/unit/admin-audit-writer.spec.ts`: **2 of 4 cases fail** (the propagation contract).
- `admin-http.rls.spec.ts` "a failed audit insert stops the privileged change from committing":
  **fails with `expected 503, got 201 Created`** — the exact regression the test exists for.
- The FAILED-row case still passes, as it should: it breaks the tenant insert, not the audit
  insert.

Reverted immediately; `git status` clean. So the tests assert the guarantee, not the happy path.

## Executed on the new head

| Check | Result |
| --- | --- |
| `jest --selectProjects unit` | 33 suites / **409 tests pass** (matches the report's 33/409) |
| `admin-grants.rls.spec.ts` | 5 cases pass |
| `admin-http.rls.spec.ts` | 13 cases pass (11 + the 2 new ones) |
| `admin-tenant-cache.rls.spec.ts` | 1 case passes in 65.9 s (the 61-second wait is real) |
| `ip4.rls.spec.ts` | 35 cases pass |
| `typecheck`, `lint`, `format:check`, `lint:migrations` (8 sql files), `contract:check` | all clean |
| My throwaway all-migrations route probe | 2 cases pass, then deleted |

The report's revised counts (33/409 unit, 26/354 RLS) are consistent with what I measured.

## New findings from this diff

### LOW-5 — The route suite does not run against the production grant set, and one old test still asserts the removed privilege

**Where.** `api/test/rls/admin-http.rls.spec.ts:90-93` applies ip3, ip4, ip7 and
`ip8_admin_foundation` but **not** `20261209190000_ip8_admin_least_privilege`, so the suite that
exercises every admin route still runs with the old, wider grants. And
`api/test/rls/ip4.rls.spec.ts:150` asserts
`['multistore_admin', 'memberships', ['DELETE', 'INSERT', 'SELECT', 'UPDATE']]` — the grant the
new migration removes. It passes only because ip4 does not apply that migration.

**Reproduction.** `grep -n "applyMigration" api/test/rls/admin-http.rls.spec.ts` shows the
missing migration; `sed -n '140,155p' api/test/rls/ip4.rls.spec.ts` shows the stale row;
`jest --selectProjects rls ip4.rls.spec.ts` passes anyway.

**Security impact.** None today: I verified by hand that every route works under the reduced
grants. The risk is the shape of the trap — a future change that needs a revoked grant would pass
the route suite and fail in production, and a future consolidation of migrations would break ip4
for a reason unrelated to what it tests.

**Recommended fix.** Add the least-privilege migration to `admin-http.rls.spec.ts`'s migration
list (one line, and the suite already passes with it, as my probe showed), and update ip4's
expected row to the post-migration set — or move the "approved minimum" assertion out of ip4 into
`admin-grants.rls.spec.ts`, which already owns it.

**Blocks the milestone?** No.

### Nit — migration comment vs the grants it leaves

`20261209190000_ip8_admin_least_privilege/migration.sql` header says `admin_step_up` keeps
`SELECT, INSERT, UPDATE`; the actual grant is `SELECT, INSERT` (and `admin-grants.rls.spec.ts`
asserts exactly that). Comment only.

## Verdict

**Security posture unchanged from the first review: no blocker, no high-severity defect.** Four of
the four low findings are genuinely closed (three in code and contract, one as the documented
limitation I recommended), MEDIUM-1 is closed with tests I proved fail when the guarantee is
broken, and the least-privilege migration removes exactly the grants I flagged without breaking a
single route. One new low finding (LOW-5) and one comment nit came out of this diff.

**Nothing in this review now blocks the milestone except S7**, which remains a product decision
with the user, plus the pre-existing plan items that were already open (ADM-06 measured locally
only, Flutter device run, CI links I cannot open from here).
