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
| S6 system status | `GET /admin/status` | no | not audited on success (spec 19.3); a refusal is audited as `ADMIN_STATUS_READ` (19.4 rule 9) |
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
| ADM-01 every operation rejects Guest, Customer and Merchant tokens and a forged SUPER_ADMIN claim | `admin-route-protection.rls.spec.ts` negative sweep over the eight routes (Merchant); `admin-http.rls.spec.ts` sweeps a Customer and a forged claim over the same inventory (section 8.2), asserting against persisted `audit_log` rows matched by request id. Guest is answered 401 by the global guard, not 404/403: an open wording difference, not an untested path | EVIDENCED — tests pass, per route for Customer, Merchant and forged claim; Guest status differs from the requirement's wording (open, section 8.2); S6 refusals persist under `ADMIN_STATUS_READ` (section 8.2) |
| ADM-02 tenant parameter validated server-side | `admin-rules.ts` path-uuid + existence checks; RLS cases for missing tenant (`404`) and for a body carrying `tenantId` (`VALIDATION`) | EVIDENCED — tests pass |
| ADM-03 exactly one audit row per call, accepted or rejected | `admin-http.rls.spec.ts` audit assertions per refusal and per success | EVIDENCED — tests pass |
| ADM-04 S3 and S4 refused without a fresh step-up | `StepUpGuard` plus the in-transaction re-check; RLS cases for missing, expired and revoked windows | EVIDENCED — tests pass |
| ADM-05 the admin role has no grant on password hashes, tokens, codes or credentials | migration grants: `SELECT (id, email, status, created_at)` on `users`, no `auth_sessions`, no `verification_codes`, no `password_hash` | EVIDENCED — migration text |
| ADM-06 after S3 suspend, Guest and Customer access returns 404 within 60 s | Implemented as a 30-second tenant-resolution cache TTL plus post-commit local invalidation, measured per identity and across two application instances (sections 8.3 and 9) | EVIDENCED locally, 7 cases, every assertion held; not verified in a deployed environment, so the gate item stays PARTIAL |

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

What the implementation did until 2026-12-12. A successful S6 call wrote nothing (19.3) and a
refused S6 call wrote exactly one REJECTED row (19.4 rule 9), but the S6 handler carried no
`@AdminActionName`, so the guard's fallback applied and the persisted `action` value was
`ADMIN_UNRECOGNIZED_ROUTE` (`super-admin.guard.ts:56`, used by `actionOf` at line 73). That value
is a persisted string, not a label: `audit_log.action` is `text NOT NULL` with no value constraint
(only `outcome` carries a CHECK). It read as "unrecognized route" for a route that is fully
inventoried, and because it was not in `ADMIN_ACTIONS`, S5's `action` filter (validated against
`ADMIN_ACTION_NAMES`) could not select those rows.

What changed on 2026-12-12. The baseline now states the S6 clause explicitly (section 19.3: a
successful read is not audited; a rejected S6 call is audited as REJECTED under
`ADMIN_STATUS_READ`, per 19.4 rule 9). The implementation matches it: `ADMIN_STATUS_READ` is in
`ADMIN_ACTIONS`, the S6 handler carries `@AdminActionName(ADMIN_ACTIONS.statusRead)`, the route
inventory names it, and S5 can filter on it. Rows written before the change still carry
`ADMIN_UNRECOGNIZED_ROUTE`; they are legacy, are not rewritten, and are not backfilled.

Status: the refusal record is real and persisted, exactly one per attempt with zero ALLOWED rows,
under a named action that the S5 filter selects. The 19.3 versus 19.4 tension is resolved by the
baseline clause rather than by an implementation choice.

### 8.3 ADM-06 measured values (new)

#### What the implementation does now

- The tenant-resolution cache TTL is 30 seconds (`prisma-tenant-resolver.ts`), not 60. The TTL is
  the bound that holds on every instance, including instances that never saw the suspension.
- A committed status change invalidates the entry locally: `AdminService.setTenantStatus` calls the
  resolver's `invalidate(tenantCode)` after the transaction commits, never before, so a rejected or
  rolled-back change cannot drop a cache entry for a state the database does not have. A failure in
  the invalidation is swallowed and the TTL remains the bound; the committed change is never
  reversed or reinterpreted.
- One resolver per process: the provider moved into a global `TenancyModule`
  (`infrastructure/prisma/tenancy.module.ts`) and `TENANT_CACHE` is `useExisting` on
  `TENANT_RESOLVER`, so the admin path and the request guard share the same cache object.
- An expired entry is never served as a fallback: a miss re-queries, and a failed query throws
  rather than returning the stale tenant (`test/unit/tenant-resolver-cache.spec.ts`).
- There is still no cross-process notification and no epoch row. Invalidation is local; the TTL is
  the cross-instance mechanism.

#### Measured, 2026-12-12, one Node process, two Nest application instances, one database

Monotonic clock, 250 ms polling, 70,000 ms ceiling. The timer starts when the suspension response
completes, so each figure includes the polling interval and the request latency.

| Case | warm_to_suspend_ms | post_suspend_to_first_404_ms | Polls |
| --- | --- | --- | --- |
| Guest, instance that served the suspension | 11.4 | 4.3 | 1 |
| Customer, instance that served the suspension | 9.9 | 5.1 | 1 |
| Guest, second instance that did not | 9.2 | 30,162.2 | 119 |

The first two rows are local invalidation: the very next read 404s. The third is TTL expiry on an
instance that never saw the suspension: it kept serving the tenant (first poll 200) and stopped at
about the TTL. All three are under the 60,000 ms line. A single-instance number is never presented
as cross-instance evidence, and the two-instance test is two Nest applications in one process with
separate caches and a shared database, not a two-process deployment.

#### Against the requirement

The baseline clause (section 19.5, ADM-06) now reads: after a successfully committed suspension, a
new Guest or Customer tenant-scoped request must get 404 no later than 60,000 ms after the
suspension response completes, regardless of when the process's cache entry was populated, across
application instances, assuming authoritative database availability. Locally that holds for the
instance that served the suspension (about 5 ms) and for an instance that did not (about 30.2 s,
with the TTL as the bound). The worst case is the TTL plus request latency, which is why the TTL is
30 s rather than 60 s.

Not proven: any deployed environment. The clause assumes authoritative database availability, and
the failure path is proven only at the resolver level (an expired entry plus a failed read throws
rather than serving stale).

#### History

Before 2026-12-12 the design was a 60-second TTL with no invalidation, and the measured figures were
59,984.9 ms (Guest) and 59,960.8 ms (Customer) with a margin equal to the warm-to-suspend interval.
Those numbers are kept as the record of that design; they are superseded, not deleted.

### 8.4 CI on this head

- `api` run `48899604105`, event `pull_request`, conclusion `success`, head `15779547`. Job `api`
  step 12 "Unit, isolation and RLS tests with coverage gate" ran `npm run test:all`.
- `app` run `48899604100`, event `pull_request`, conclusion `success`, head `15779547`. Job `app`
  ran `flutter test --coverage`, the coverage gate and the APK build.

What CI proves here: both projects ran on this exact head and nothing failed. What it does not
prove: per-case results are not published, so the case counts and the ADM-06 numbers above are
local evidence. The runs cited in section 4 (`48340287127`, `48340287393`) ran on head `2c909f34`,
before these tests existed, and are not evidence for them.

## 9. Implementation record, 2026-12-12

What changed, on branch `feat/ip8-admin-foundation`:

- Implementation commit: `2f66928b33f7f6dea6fe1ba3c00359b7c76396c2`, parent
  `e4a2d059daa6c23ce06f64974e9cd5c1938bb50c`.
- S6: `ADMIN_STATUS_READ` added to `ADMIN_ACTIONS`; the S6 handler carries
  `@AdminActionName(ADMIN_ACTIONS.statusRead)`; the route inventory names it; S5 can filter on it;
  successful S6 reads stay unaudited; rows written earlier as `ADMIN_UNRECOGNIZED_ROUTE` are legacy
  and were neither rewritten nor backfilled.
- ADM-06: tenant-resolution TTL 30 s, a `TenantCacheInvalidator` port, `invalidate()` on the
  resolver, the call made after the status transaction commits in `AdminService.setTenantStatus`,
  and one resolver per process through the global `TenancyModule` (`TENANT_CACHE` is `useExisting`
  on `TENANT_RESOLVER`). No epoch row, no LISTEN/NOTIFY, no new dependency.
- Baseline: only the S6 clause (section 19.3) and the ADM-06 clause (section 19.5) changed.

Local execution, Node 24.24.0, PostgreSQL 16.16:

| Suite | Cases | Result |
| --- | --- | --- |
| `api/test/rls/admin-http.rls.spec.ts` | 19 | pass (2 new S6 cases) |
| `api/test/rls/admin-route-protection.rls.spec.ts` | 9 | pass |
| `api/test/rls/admin-grants.rls.spec.ts` | 5 | pass |
| `api/test/rls/tenant-resolution.rls.spec.ts` and `tenancy-runner.rls.spec.ts` | 9 | pass |
| `api/test/rls/admin-tenant-cache.rls.spec.ts` | 7 | pass (rewritten for ADM-06) |
| unit project, all suites | 34 suites / 414 tests | pass (5 new resolver-cache cases) |
| RLS project excluding the cache spec, one invocation | 26 suites / 373 tests | pass |

Also green locally: `npm run build`, `npm run contract:check`, `npm run lint:migrations` (8 sql
files, 155 source files, 0 violations), `prettier --check`, `eslint` on the changed files and
`tsc --noEmit`.

CI on this exact head, `2f66928b`: `api` run `48953300811`, event `pull_request`, conclusion
`success`, including the step that runs `npm run test:all`. `app` run `48953300823` was still
`in_progress` when this record was written; its conclusion is reported separately and is not claimed
here. CI is suite-level: it shows the projects ran on this head and nothing failed, not per-case
results.

Limitations recorded with the result: no deployed environment was exercised; the cross-instance
measurement is two Nest applications in one process with separate caches and one database, not two
processes; invalidation is local with the TTL as the cross-instance bound; the failure path for an
expired entry plus a failed read is proven at the resolver level only; the tenant cache is still
unbounded, which a separate issue proposal covers and which is not addressed here.

Gate status after this record: **G-23 stays OPEN, NOT PASSED, NOT SIGNED.** Two factual reasons:
ADM-01's Guest case answers 401 where the requirement's parenthetical says 404 or 403, and that
wording has not been reconciled the way the S6 clause now has; and no G-23 evidence has been
produced in a deployed environment. No delegated-owner acceptance wording is recorded, because it
was conditional on every dependent test being Passed and the evidence being complete.

