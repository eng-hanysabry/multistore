# G-23 evidence: Super Admin step-up (D3) and admin boundaries (ADM-01 to ADM-06)

**Recorded status: `AVAILABLE EVIDENCE — PENDING SIGN-OFF`.**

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

## 3. Test coverage

Executed in this environment on 2026-12-09 (Node 24.24.0, PostgreSQL 16.16, RLS on):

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
| ADM-01 every operation rejects Guest, Customer and Merchant tokens and a forged SUPER_ADMIN claim | `admin-route-protection.rls.spec.ts` negative sweep over the eight routes; `admin-http.rls.spec.ts` | EVIDENCED — tests pass |
| ADM-02 tenant parameter validated server-side | `admin-rules.ts` path-uuid + existence checks; RLS cases for missing tenant (`404`) and for a body carrying `tenantId` (`VALIDATION`) | EVIDENCED — tests pass |
| ADM-03 exactly one audit row per call, accepted or rejected | `admin-http.rls.spec.ts` audit assertions per refusal and per success | EVIDENCED — tests pass |
| ADM-04 S3 and S4 refused without a fresh step-up | `StepUpGuard` plus the in-transaction re-check; RLS cases for missing, expired and revoked windows | EVIDENCED — tests pass |
| ADM-05 the admin role has no grant on password hashes, tokens, codes or credentials | migration grants: `SELECT (id, email, status, created_at)` on `users`, no `auth_sessions`, no `verification_codes`, no `password_hash` | EVIDENCED — migration text |
| ADM-06 after S3 suspend, Guest and Customer access returns 404 within 60 s | RLS suspend case asserts the merchant read is refused after the suspend | PARTIAL — the 60-second propagation claim depends on caching that IP-8 does not change; not measured end to end |

## 4. CI evidence

Both workflows on the Phase 4 head `2c909f34b504786de4b0458d26f4e7af6e9dd6e7`:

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
5. The RLS suite that carries ADM-01 to ADM-04 evidence does not run in CI.

## 7. Explicitly unverified items

| Item | Why it is unverified |
| --- | --- |
| A named reviewer sign-off for G-23 | No name, signature or timestamp exists anywhere in the repository; none is invented here. |
| The section 23 register entry for G-23 | The register entry has not been written; it is one of the outstanding items the plan names. |
| Vercel proxy behaviour for the admin throttle's client-address header | Not inspected in this pass; recorded as open for G-12 as well. |
| ADM-06's 60-second bound | Measured only as "refused after suspend", not timed. |
| Any production behaviour | Nothing here was exercised against a deployed environment. |
