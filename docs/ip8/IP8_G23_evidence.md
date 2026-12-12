# G-23 evidence: Super Admin step-up (D3) and admin boundaries (ADM-01 to ADM-06)

**Recorded status: `AVAILABLE EVIDENCE — PENDING SIGN-OFF`.**

Sections 3 and 4 record the historical run of 2026-12-09 and the CI runs on head `2c909f34`; they are
kept as written. Section 8 records the current evidence on head `1577954`, separated into local
execution and CI, and states which head each result belongs to.

G-23 is not marked PASSED. The gate table in spec section 22.1 keeps it OPEN. The gate needs
"tests passed after D3 is decided"; D3 is decided (password re-entry, five-minute window), the
tests exist and pass, and the two items this document cannot supply are a named reviewer
sign-off and the section 23 register entry. Both are recorded below as outstanding.

Gate definition: spec section 22.1, row G-23, "**New:** Super Admin step-up (D3) and admin
boundaries, ADM-01 to ADM-06", level P1, blocks "Enabling Super Admin sensitive operations".

## 1. Implemented functionality

| Operation | Route | Step-up | Audited as |
| --- | --- | --- | --- |
| S1 list tenants | `GET /admin/tenants` | no | `ADMIN_TENANT_LIST` |
| S2 create tenant | `POST /admin/tenants` | no | `ADMIN_TENANT_CREATE` |
| S3 suspend / reactivate | `PATCH /admin/tenants/:tenantId` | **yes** | `ADMIN_TENANT_STATUS` |
| S4 grant membership | `POST /admin/tenants/:tenantId/memberships` | **yes** | `ADMIN_MEMBERSHIP_GRANT` |
| S4 revoke membership | `DELETE /admin/tenants/:tenantId/memberships/:userId` | **yes** | `ADMIN_MEMBERSHIP_REVOKE` |
| S5 read audit log | `GET /admin/audit-log` | no | `ADMIN_AUDIT_READ` |
| S6 system status | `GET /admin/status` | no | not audited (spec 19.3) |
| D3 password step-up | `POST /admin/step-up` | n/a | `ADMIN_STEP_UP` |
| **S7 Gmail OAuth start** | **does not exist** | n/a | n/a |

S7 is **not implemented**, and the user has accepted that as a deferral. There is no OAuth
callback route and no redirect allowlist in the code; the one-time Gmail authorization is the
operator script `scripts/gmail-authorize.ts`. A server-side S7 would need a redirect URI, a
callback route with the account allowlist and a token destination the server can write.
On 10 December 2026 the user decided Option 1: the existing operator script
`scripts/gmail-authorize.ts` stays unchanged, and no Super Admin endpoint, no OAuth callback,
no redirect allowlist and no new OAuth architecture are added. That makes S7 an accepted,
documented deferral outside IP-8's delivered scope, not an open decision (user message
90687306, relayed by the main agent).
The delivered surface is S1-S6 plus D3.

## 2. Relevant code locations

| Concern | Location |
| --- | --- |
| Validation, actions, step-up window constant | `api/src/modules/admin/domain/admin-rules.ts` |
| Ports, row and actor types | `api/src/modules/admin/domain/admin-ports.ts` |
| Route inventory (eight rows, no exemptions) | `api/src/modules/admin/domain/admin-route-inventory.ts` |
| Per-route rate-limit policy and fail-closed fallback | `api/src/modules/admin/domain/admin-rate-limit-policy.ts` |
| S1-S5 service (transactions, tenant predicates) | `api/src/modules/admin/application/admin-service.ts` |
| S6 status | `api/src/modules/admin/application/admin-status-service.ts` |
| D3 step-up | `api/src/modules/admin/application/step-up-service.ts` |
| Audit writer and detail allowlist | `api/src/modules/admin/application/admin-audit-writer.ts` |
| Guards | `api/src/modules/admin/presentation/super-admin.guard.ts`, `admin-throttler.guard.ts` |
| Error envelope | `api/src/modules/admin/presentation/admin-error.filter.ts` |
| Boot-time route protection assertion | `api/src/modules/admin/presentation/admin-route-protection.assertion.ts` |
| Step-up table, RLS policy, `CHECK` constraints | `api/prisma/migrations/20261209170000_ip8_admin_foundation/migration.sql` |
| Flutter admin area | `app/lib/features/admin/`, `app/lib/features/auth/application/session_controller.dart`, `app/lib/core/routing/app_router.dart` |

## 3. Test coverage (historical, 2026-12-09)

Executed in this environment on 2026-12-09 (Node 24.24.0, PostgreSQL 16.16, RLS on). These counts
are historical; the current counts are in section 8:

| Suite | Result | What it covers |
| --- | --- | --- |
| `api` unit + integration (`npm test`) | 32 suites / 405 tests pass | admin service, rules, guards, throttle policy, step-up service, audit writer |
| `npm run test:rls` | 24 suites / 346 tests pass, including `admin-http.rls.spec.ts` (11 cases) and `admin-route-protection.rls.spec.ts` (9 cases) | the eight routes over HTTP with a real database and RLS: allowed, refused, audited, step-up required, tenant validation |
| `flutter test` (admin + auth + catalog + merchant batches) | 51 admin tests, then 80 admin tests after the coverage work; the other batches 406 / 490 / 245 / 196 / 161 / 125 tests | the Flutter admin area, its guard, its screens and its Arabic rendering |
| `flutter analyze --fatal-warnings --fatal-infos` | clean | no analyzer findings |
| `dart run tool/check_boundaries.dart` | 274 files, 0 violations | feature import boundaries |
| `dart run tool/check_l10n_parity.dart` | 409 keys, 0 mismatches | Arabic and English parity |
| `npm run contract:check` | up to date | the OpenAPI contract matches the controllers |

Per-ADM mapping:

| Item | Evidence | Status |
| --- | --- | --- |
| ADM-01 every operation rejects Guest, Customer and Merchant tokens and a forged SUPER_ADMIN claim | `admin-route-protection.rls.spec.ts` negative sweep over the eight routes (Merchant); `admin-http.rls.spec.ts` sweeps a Customer and a forged claim over the same inventory (section 8.2), asserting against persisted `audit_log` rows matched by request id. Guest is answered 401 by the global guard, not 404/403: an open wording difference, not an untested path | EVIDENCED — tests pass, per route for Customer, Merchant and forged claim; Guest status differs from the requirement's wording; S6 refusals persist under a fallback action name (section 8.2) |
| ADM-02 tenant parameter validated server-side | `admin-rules.ts` path-uuid + existence checks; RLS cases for missing tenant (`404`) and for a body carrying `tenantId` (`VALIDATION`) | EVIDENCED — tests pass |
| ADM-03 exactly one audit row per call, accepted or rejected | `admin-http.rls.spec.ts` audit assertions per refusal and per success | EVIDENCED — tests pass |
| ADM-04 S3 and S4 refused without a fresh step-up | `StepUpGuard` plus the in-transaction re-check; RLS cases for missing, expired and revoked windows | EVIDENCED — tests pass |
| ADM-05 the admin role has no grant on password hashes, tokens, codes or credentials | migration grants: `SELECT (id, email, status, created_at)` on `users`, no `auth_sessions`, no `verification_codes`, no `password_hash` | EVIDENCED — migration text |
| ADM-06 after S3 suspend, Guest and Customer access returns 404 within 60 s | Measured, not slept: `admin-tenant-cache.rls.spec.ts` records warm-to-suspend and post-suspend-to-first-404 for a Guest read and a Customer read (section 8.3: 59,984.9 ms and 59,960.8 ms post-suspend locally). The 404 is normal TTL expiry; there is no invalidation on suspend | PARTIAL — satisfied locally against the strict 60,000 ms line with a margin equal to warm-to-suspend, not measured against a deployed environment, and the requirement's intended semantics are ambiguous in the baseline (section 8.3) |

## 4. CI evidence (historical, head `2c909f34`)

Both workflows on the Phase 4 head `2c909f34b504786de4b0458d26f4e7af6e9dd6e7`. The runs on the
current head are in section 8:

- api: success — https://github.com/eng-hanysabry/multistore/actions/runs/48340287127
- app: success — https://github.com/eng-hanysabry/multistore/actions/runs/48340287393

What CI proves: the `api` job provisions a `postgres:16` service and runs `format:check`,
`lint`, `typecheck`, `build`, `lint:migrations`, `contract:check` and `npm run test:all`
(`jest --runInBand --coverage`, which selects both the `unit` and the `rls` projects), so the
RLS cases cited above do run in CI on this head. The `app` job runs
`dart format --set-exit-if-changed`, analyze with `--fatal-warnings --fatal-infos`, the
boundary, dependency and l10n parity checks, the Flutter test suite with coverage, the
coverage gate and a release APK build.

What CI does **not** prove: per-test results are not individually visible in the job summary
(the evidence is suite-level counts in the log), and no job was skipped on this head, so
nothing in this document rests on a skipped job.

## 5. Security controls

- Every admin route: admin throttle → `SuperAdminGuard` (per-request re-read of
  `is_super_admin`, account status and session row) → `StepUpGuard` where the operation needs
  it. The guard chain is asserted at boot against the inventory.
- No `@Roles` shortcut: the role check lives in the guard that audits refusals.
- Fail-closed database: no `ADMIN_DATABASE_URL` means `503`, never the application connection.
- One audit row per call, including refusals and failures; the read (S5) never returns `detail`.
- Step-up: Argon2id verification with a dummy-hash path so an unknown account costs one
  verification; a generic refusal for a wrong password and an unverifiable account; a
  five-minute window bound to the session, enforced by the guard, the transaction and a table
  `CHECK`.
- `Cache-Control: no-store` on every admin response.

## 6. Remaining limitations

1. S7 is not implemented and is an accepted deferral (see section 1): the operator script stays
   unchanged and no server-side OAuth surface is added.
2. The admin rate limiter is in-memory per process and is not a distributed limit.
3. No device or emulator run for the Flutter area.
4. No audit retention or partitioning policy.
5. Correction, 2026-12-12: the RLS project **does** run in CI. The `api` job's step 12 runs `npm run test:all`, which selects both the unit and the rls projects. The earlier statement that the RLS suite carrying ADM-01 to ADM-04 evidence does not run in CI was wrong and is corrected here. What remains true is that CI publishes suite-level results only, so per-case outcomes are repository-reported rather than visible in the job summary.

## 7. Explicitly unverified items

| Item | Why it is unverified |
| --- | --- |
| A named reviewer sign-off for G-23 | No name, signature or timestamp exists anywhere in the repository; none is invented here. |
| The section 23 register entry for G-23 | Correction, 2026-12-12: the register entry was written in commit `9bd6958` (`docs(ip8): register execution evidence and open G-23`) as OPEN, NOT PASSED, NOT SIGNED with Hany Sabry designated only. An entry is not a sign-off, so the sign-off row above still stands. |
| Vercel proxy behaviour for the admin throttle's client-address header | Not inspected in this pass; recorded as open for G-12 as well. |
| ADM-06's 60-second bound | Measured only as "refused after suspend", not timed. |
| Any production behaviour | Nothing here was exercised against a deployed environment. |

## 8. Current evidence (2026-12-12)

Head for every result in this section: `1577954746f2fbcf4a17d6d4bdd61cf6f893b63c` (branch
`feat/ip8-admin-foundation`). Local execution and CI are kept apart below, and CI is cited only for
a commit it actually ran on.

### 8.1 Local execution

2026-12-12, Node 24.24.0, PostgreSQL 16.16, `--selectProjects rls --runInBand`:

| Suite | Cases | Result |
| --- | --- | --- |
| `api/test/rls/admin-http.rls.spec.ts` | 17 | pass (15 before this pass, plus 2 new ADM-01 cases) |
| `api/test/rls/admin-route-protection.rls.spec.ts` | 9 | pass |
| `api/test/rls/admin-grants.rls.spec.ts` | 5 | pass |
| `api/test/rls/admin-tenant-cache.rls.spec.ts` | 2 | pass (the fixed 61-second sleep replaced by two measured probes) |
| `api/test/rls/auth-http-rate-limit.rls.spec.ts` | 19 | pass |
| `api/test/rls/public-catalog-rate-limit.rls.spec.ts` | 8 | pass |

The admin HTTP, route-protection and grants suites were also run together in one invocation: 3
suites, 31 cases, all passing. The two tenant-cache cases each run past the 60-second cache TTL, so
they were run one at a time rather than in that combined invocation.

### 8.2 ADM-01 per-route coverage (new)

Both new cases loop `ADMIN_ROUTE_INVENTORY`, so eight routes per identity and sixteen refusals per
run: a Customer with no admin grant, and a user who never held the flag presenting a validly signed
`SUPER_ADMIN` claim on a live session. Every route answers 403 `FORBIDDEN`, and the audit assertion
holds for every one of them. The fixtures are real rows (an existing tenant, existing users, bodies
a Super Admin could send), so what is refused is authorization rather than request parsing.
Merchant coverage was already per-route in `admin-route-protection.rls.spec.ts`. Guest remains a 401
`UNAUTHENTICATED` from the global guard, before the admin boundary: the requirement says 404/403,
the implementation says 401, and that difference is still open for a decision.

#### What the audit assertion actually proves

`auditRows()` runs a real `SELECT action, outcome, actor_user_id, tenant_id, request_id, detail FROM
audit_log` through the superuser client, so every assertion is against a persisted row, not a
response body or an in-memory record. For each route and each identity the test filters that table
by the response's own `requestId` and requires exactly one row, outcome `REJECTED`, actor equal to
the caller, action equal to the inventory's action; then it requires zero `ALLOWED` rows for that
caller. The response is used only for the status code and the request id.

#### S6: a refused call on the one operation the specification does not audit

What the baseline says. Section 19.3 (line 1704) lists S6 with `Audited: no`. Section 19.4 rule 9
(line 1721) says "Every admin call writes an audit row (actor, tenant, operation, time), including
rejected calls (6.1, 6.7)", and it does not carve S6 out. The two statements are not reconciled in
the baseline text.

What the implementation does. A successful S6 call writes nothing, which follows 19.3. A refused S6
call writes exactly one REJECTED row, which follows 19.4 rule 9. The S6 handler carries no
`@AdminActionName`, so the guard's fallback applies and the persisted `action` value is
`ADMIN_UNRECOGNIZED_ROUTE` (`super-admin.guard.ts:56`, used by `actionOf` at line 73).

What that value is. A persisted string, written through the same audit writer as every other
refusal. `audit_log.action` is `text NOT NULL` with no value constraint (only `outcome` carries a
CHECK), so the database stores it as written. Two consequences worth recording: the name reads as
"unrecognized route" for a route that is fully inventoried and known, which is misleading; and the
value is not in `ADMIN_ACTIONS`, so S5's `action` filter, which validates against
`ADMIN_ACTION_NAMES`, cannot select those rows. Neither is a security defect and neither was
changed here.

Status: the refusal record is real and persisted, exactly one per attempt with zero ALLOWED rows.
The naming and filterability gaps are recorded, and the 19.3 versus 19.4 tension is reported rather
than resolved.

### 8.3 ADM-06 measured values (new)

#### How the cache behaves, from the code

- The entry is created on a miss in `PrismaTenantResolver.resolve()`, and its expiry is stamped at
  resolution time: `expiresAt = now + 60_000` (`prisma-tenant-resolver.ts:32-40`).
- Nothing invalidates it on suspension. The resolver exposes no invalidation path and no admin code
  path touches the cache; S3 writes `tenants.status` through the admin connection only.
- The observed 404 is therefore normal TTL expiry of the entry the warming read wrote. There is no
  explicit invalidation on suspend, and this document does not claim one.

#### Measured intervals

Timer: `process.hrtime.bigint()`. The post-suspend timer starts when the suspension response
completes. Polling interval 250 ms, ceiling 70,000 ms.

| Identity | warm_to_suspend_ms | post_suspend_to_first_404_ms | polls |
| --- | --- | --- | --- |
| Guest (anonymous read of `/t/<code>/products`) | 182.1 | 59,984.9 | 236 |
| Customer (same route with a Customer token) | 177.9 | 59,960.8 | 235 |

The post-suspend figure includes the polling interval and the request latency, so it is an upper
bound on the true propagation instant, not an exact measurement of it.

#### Against the requirement

The strict line is 60,000 ms. Both figures are under it, so the condition is satisfied by this
measurement, narrowly. The arithmetic says why: post-suspend is about 60,000 minus warm-to-suspend
plus a residual of polling and latency (60,000 − 182.1 = 59,817.9 against an observed 59,984.9, a
residual of about 167 ms). The margin is the interval between the warming read and the suspension,
so the bound holds only because that interval exceeded the polling residual; a cache warmed in the
same millisecond as the suspension, polled at 250 ms, could report a first 404 just over 60,000 ms.

The baseline's own semantics are ambiguous and this document does not resolve them. Section 19.3
(line 1710) says "The suspend effect reaches Guests and Customers within the 60-second
tenant-resolution cache window (6.7)"; ADM-06 (line 1734) says "After S3 suspend, Guest and Customer
access to the tenant returns 404 within 60 seconds". The baseline neither requires the suspension to
be instant nor requires the cache to be invalidated on suspend. Read as "within the cache window",
the local measurement satisfies the requirement. Read strictly as "within 60 seconds of the
suspension regardless of when the cache was warmed", it passes only by the margin above. That
choice belongs to the user.

Local, one instance, not a deployed environment.

### 8.4 CI on this head

- `api` run `48899604105`, event `pull_request`, conclusion `success`, head `15779547`. Job `api`
  step 12 "Unit, isolation and RLS tests with coverage gate" ran `npm run test:all`.
- `app` run `48899604100`, event `pull_request`, conclusion `success`, head `15779547`. Job `app`
  ran `flutter test --coverage`, the coverage gate and the APK build.

What CI proves here: both projects ran on this exact head and nothing failed. What it does not
prove: per-case results are not published, so the case counts and the ADM-06 numbers above are
local evidence. The runs cited in section 4 (`48340287127`, `48340287393`) ran on head `2c909f34`,
before these tests existed, and are not evidence for them.
