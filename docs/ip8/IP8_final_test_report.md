# IP-8 final test report (plan section 10)

> **Structure of this document.** Section 0 is the current state at head
> `728c3d9c62595eb52755cc9cab8f520a128eb8f3` (2026-12-12). Sections 1 to 8 below were produced at
> head `fe9272c41f6cf4fd9abf5034097cec16cca35c6f` and are kept unchanged as history: their numbers,
> their "not run" rows and their milestone wording describe that head, not the current one.

## 0. Current state (2026-12-12)

**Implementation reference: head `728c3d9c62595eb52755cc9cab8f520a128eb8f3`** on branch
`feat/ip8-admin-foundation`, Draft PR #16 (open, Draft, unmerged). Sections 1 to 8 were written at
`fe9272c4` and are retained as history.

### 0.1 Commits after the historical head

| Commit | Scope | Evidence class |
| --- | --- | --- |
| `29dfb8a` | C8 backend: `GET /me`, `PATCH /me`, migration `20261212120000_c8_profile_settings`, rate-limit entries, `api/test/rls/profile-http.rls.spec.ts` (12 cases), doc phases | CI verified on that commit; local results reported in the batch report |
| `4da2259` | C8 Flutter half: `app/lib/features/profile/**`, route and entry point, 16 ARB keys, 21 tests | CI verified (api run `48957399360`, app run `48957399385`) |
| `ef5d26d` | OpenAPI fix: `ProfileController` registered in `api/scripts/generate-openapi.ts`, contract regenerated (+112 lines, -0), `api/test/unit/contract-profile-operations.spec.ts` | CI verified (api run `48960236441`: 810 tests; app run `48960236422`: 1245 tests, coverage 92.15%) |
| `728c3d9` | Tenant-cache hardening: fixed quotas (7,500 positive / 2,500 negative / 10,000 total), FIFO eviction, sweep-on-write, epoch guard against a stale write, `api/test/unit/tenant-resolver-cache.spec.ts` 5 to 24 cases | CI verified (api run `48963281761`: 63 suites / 829 tests, coverage 96.45%; app run `48963281767` green) |

C8 is complete at implementation and test level on both halves. That is not deployed verification
and it is not an acceptance decision.

### 0.2 The five evidence classes, kept apart

| Class | What it covers here |
| --- | --- |
| Local verification (this sandbox) | `npm run format:check`, `lint`, `typecheck`, `build`, `lint:migrations`, `contract:check`; api unit project 35 suites / 437 tests on Node 24; `flutter analyze`, `dart format --set-exit-if-changed`, `check_boundaries`, `check_l10n_parity`, and the profile and cache suites. The RLS and ADM-06 suites cannot run here at all: this sandbox has the PostgreSQL client but no server binary. |
| CI verification (GitHub Actions, per commit) | The api workflow (format, lint, typecheck, build, lint:migrations, contract:check, unit + isolation + RLS with the coverage gate, against `postgres:16`) and the app workflow (gen-l10n, format, analyze, boundaries, dependency guard, l10n parity, `flutter test --coverage`, 91.5% gate, APK build). Run IDs are in section 0.1. |
| Reported but not re-checked in this pass | The run IDs above were read from the GitHub API at the time of each batch and are quoted from those reads. I did not re-open every job log while writing this section; the per-commit status and the quoted test counts are what the API returned then. The `app` run for `29dfb8a` (`48955694906`) was still `in_progress` at its last read and was superseded by the app run on `ef5d26d`, which exercised the same app tree plus the C8 Flutter half. |
| Deployed verification | **None.** Nothing in IP-8 has been verified in a deployed environment. |
| Formal acceptance | **None added.** No gate moved. G-16 is SIGNED (Hany Sabry, 2026-12-11) and remains NOT PASSED; G-23 remains OPEN / NOT PASSED / NOT SIGNED; G-12 remains OPEN. |

### 0.3 Corrections to the historical sections

- **ADM-06.** Section 3 records ADM-06 as `PARTIAL` because the 60-second bound was not measured.
  That was accurate at `fe9272c4`. The bound is now measured inside one CI job against PostgreSQL
  16, with two application instances: `api/test/rls/admin-tenant-cache.rls.spec.ts` (7 cases) shows
  the serving instance answering 404 on the next request and a second instance bounded by the 30 s
  TTL (measured 30,162.2 ms), recorded in `docs/ip8/IP8_G23_evidence.md` section 8. **CI does not
  establish deployed cross-instance behaviour**: both instances live in one job, on one database,
  with no load balancer, no network latency and no second deployment. The 60,000 ms requirement
  therefore still needs a timed check against a deployed environment, and this document does not
  claim one.
- **ADM-06's requirement is 60,000 ms.** The 30-second cache TTL is the implementation's bound
  under that requirement, not a substitute for it. `CACHE_TTL_MS` is still 30,000 (commit
  `728c3d9`), unchanged by the hardening.
- **Documentation staleness.** The previous version of this document and
  `docs/ip8/IP8_flutter_notes.md` were stale relative to the four commits in section 0.1: neither
  mentioned C8, the OpenAPI registration fix or the cache hardening, and the numbers in sections 1
  to 4 (56 suites / 751 tests, coverage 96.14%, 409 ARB keys) describe `fe9272c4`. An earlier
  statement that the documentation set was consistent with the code was wrong for those documents.
  `IP8_flutter_notes.md` still ends with "Phase 5 ... has not been started"; this section is that
  phase, and it covers the test report, the evidence index, the S7 location and the register's
  environment line only.
- **S7.** S7 (Gmail OAuth start) is an approved deferral under the 2026-12-10 decision (user
  message 90687306), not a passed criterion, not a partial implementation and not pending work.
  Section 8's milestone wording stays as history; nothing here upgrades S7.
- **Suite counts are not per-requirement proof.** A green suite proves that the cases in it passed.
  It does not prove every sub-requirement of an acceptance item, and no row below should be read
  that way.

Head under test: `fe9272c41f6cf4fd9abf5034097cec16cca35c6f` (the last commit that changes code,
tests or the review document; this report is committed on top of it, and the doc-only commit
re-runs the same two workflows), branch `feat/ip8-admin-foundation`,
Draft PR #16. Local environment: 1 CPU, 2 GB RAM, Node 24.24.0, PostgreSQL 16.16 (unix socket in
`/tmp/pgdata`), Flutter 3.50.2 stable.

Every row below was executed in this environment or in CI as stated. Where a check could not be
executed locally, the row says so and names the exact remaining verification.

## 1. API quality gate (10.1)

| # | Check | Command | Expected | Actual | Status | Where |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Formatting | `npm run format:check` | clean | "All matched files use Prettier code style!" | PASS (exit 0) | local |
| 2 | Lint | `npm run lint` | no errors | no output | PASS (exit 0) | local |
| 3 | Types | `npm run typecheck` | no errors | `tsc --noEmit` clean | PASS (exit 0) | local |
| 4 | Build | `npm run build` | succeeds | succeeded | PASS (exit 0) | local |
| 5 | Migration lint | `npm run lint:migrations` | 0 violations | "7 sql files, 154 source files, 0 violations" | PASS (exit 0) | local |
| 6 | Contract | `npm run contract:check` | up to date | "contracts/openapi.json is up to date" | PASS (exit 0) | local |
| 7 | Full suite | `npm run test:all` | all suites pass | **56 suites / 751 tests passed** | PASS (exit 0) | local |
| 8 | Unit only | `npm test` | all pass | **33 suites / 409 tests** | PASS (exit 0) | local |
| 9 | RLS | `npm run test:rls` | all pass against PostgreSQL | **26 suites / 354 tests passed** (25/353 with the 62-second cache-window spec excluded from the batched run, then that spec run on its own: 1/1) | PASS (exit 0) | local |
| 10 | Coverage | part of `test:all` | thresholds 80/70/80/80 | statements **94.49%**, branches **85.92%**, functions **95.18%**, lines **96.14%** | PASS | local |
| 11 | Admin authorization | `test/rls/admin-http.rls.spec.ts`, `test/rls/admin-route-protection.rls.spec.ts` | refusals and admissions per route | 11 + 9 cases pass | PASS | local, in `test:all` |
| 12 | Audit | same suites, audit assertions per call | one row per call | pass | PASS | local, in `test:all` |
| 13 | Step-up | `admin-http.rls.spec.ts` (S3/S4), `test/unit/admin-step-up*` | refused without a window, accepted with one | pass | PASS | local, in `test:all` |
| 14 | Route protection | `admin-route-protection.rls.spec.ts` incl. the boot assertion | every route inventoried and guarded | pass | PASS | local, in `test:all` |
| 15 | Regression | the rest of the 56 suites (catalog, media, branding, auth, favorites, outbox, migrations) | unchanged | pass | PASS | local, in `test:all` |

Two environment notes that affected how these were run, not whether they passed:

- The first `npm run test:all` attempt died with a V8 out-of-memory abort at the default heap on
  this 2 GB box. It was re-run with `NODE_OPTIONS=--max-old-space-size=3200` and completed: 56
  suites, 751 tests, exit 0.
- The RLS suites connect over the unix socket `/tmp/pgdata/.s.PGSQL.5432`. A server started with
  default socket directories fails them with `ENOENT`; the gate above was run with
  `pg_ctl -o "-k /tmp/pgdata -c listen_addresses=''"`. This is a harness detail of this sandbox,
  not a repository change.

## 2. Flutter quality gate (10.2)

| # | Check | Command | Expected | Actual | Status | Where |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | l10n generation | `flutter gen-l10n` | no error | exit 0 | PASS | local |
| 2 | Formatting | `dart format --set-exit-if-changed .` | 0 changed | "Formatted 280 files (0 changed)" | PASS (exit 0) | local |
| 3 | Static analysis | `flutter analyze --fatal-warnings --fatal-infos` | no issues | "No issues found!" | PASS (exit 0) | local |
| 4 | Boundaries | `dart run tool/check_boundaries.dart` | 0 violations | "274 files, 0 violations" | PASS (exit 0) | local |
| 5 | Dependency guard | `dart run tool/check_dependencies.dart` | 0 unapproved | "14 approved, 14 declared, 0 unapproved" | PASS (exit 0) | local |
| 6 | Localization parity | `dart run tool/check_l10n_parity.dart` | 0 mismatches | "409 keys, 0 mismatches" | PASS (exit 0) | local |
| 7-9 | Widget, navigation, auth and admin tests | `flutter test --coverage` in batches | all pass | admin/auth/catalog/favorites/core/tool/app_test **345 pass**; merchant_categories+products **307 pass**; merchant_branding/contact/logo/branding **262 pass** | PASS in those batches | local |
| 10 | Coverage verification | `flutter test --coverage` + the 91.5% gate | gate passes | CI: `flutter test --coverage` **success**, coverage gate **success** | PASS | CI |
| 11 | APK build | workflow step "Build downloadable APK" | artifact produced | CI: **success**, artifact uploaded | PASS | CI |

Limitations, stated plainly:

- The whole Flutter suite in **one** `flutter test --coverage` command does not complete inside
  this sandbox's per-command limit on 1 CPU / 2 GB: it was killed at 115 s, and the two
  `merchant_access` / `merchant_media` batches also hit the limit. The batches above therefore
  cover every test directory except those two, and the single-command run plus the coverage gate
  are evidenced by CI, where both passed.
- No Android SDK and no device here, so the APK build was not run locally. CI built it.

## 3. Security acceptance tests (10.3)

Executed through `npm run test:all` (which runs both Jest projects). Case names are quoted from
the files so each claim can be traced.

| Item | Case(s) that provide the evidence | Result |
| --- | --- | --- |
| ADM-01 every operation rejects Guest, Customer and Merchant tokens and a forged SUPER_ADMIN claim | `admin-route-protection`: "refuses every route without a token, with a token that is not a Super Admin, and admits a Super Admin"; `admin-http`: "a verified non-admin token is 403 on every admin route, and each refusal is audited" | PASS |
| ADM-02 tenant parameter validated server-side | `admin-route-protection`: "refuses an unknown tenant id with 404 and audits the refusal, rather than leaking another tenant"; "refuses a malformed tenant id as a validation error, not a 500, once step-up is satisfied" | PASS |
| ADM-03 exactly one audit row per call, accepted or rejected | `admin-http`: "a malformed body is 400 and still audited as REJECTED (ADM-03)"; `admin-route-protection`: "audits every refusal it made, and never writes an ALLOWED row for one" | PASS |
| ADM-04 S3 and S4 refused without a fresh step-up | `admin-route-protection`: "refuses a missing step-up and an expired step-up on the routes that require one"; `admin-http`: "S3 needs step-up: 403 STEP_UP_REQUIRED, then the same call succeeds after the password"; "a step-up is bound to the session that earned it, not to the account" | PASS |
| ADM-05 admin role has no grant on hashes, tokens, codes or credentials | migration grants (`SELECT (id, email, status, created_at)` on `users`; no `auth_sessions`, no `verification_codes`); `test/unit/credential-isolation.spec.ts` passes | PASS (static grants + executed unit suite) |
| ADM-06 after S3 suspend, Guest and Customer access returns 404 within 60 s | `admin-http` suspend path asserts the refusal after the suspend; the 60-second bound is not measured | **PARTIAL** |
| STM-15 to STM-18 | `test/rls/auth-http.rls.spec.ts` (8 cases) includes the named case "STM-16: mass assignment of role, is_super_admin or tenant_id is rejected; no row created"; STM-15, STM-17 and STM-18 are owned by the auth and JWT suites that also pass in `test:all` | STM-16 named and executed; STM-15/17/18 pass as part of their suites but were **not re-derived case by case** in this pass |
| STM-24 admin half | `admin-route-protection`: "answers 429 with Retry-After once an origin exceeds the admin read limit, without locking the account out"; the 19 `auth-http-rate-limit.rls.spec.ts` cases cover the auth half | PASS |
| Other negative authorization scenarios | `admin-route-protection`: "rejects route variants and methods that do not exist under /admin"; `admin-http`: "revoking the flag, disabling the account or revoking the session stops the next call" | PASS |

## 4. CI verification (10.4)

| Workflow | Head | Result | Link |
| --- | --- | --- | --- |
| api | `fe9272c41f6cf4fd9abf5034097cec16cca35c6f` | SUCCESS — format:check, lint, typecheck, build, lint:migrations, contract:check, unit + isolation + RLS tests with the coverage gate, against a `postgres:16` service | https://github.com/eng-hanysabry/multistore/actions/runs/48359402196 |
| app | `fe9272c41f6cf4fd9abf5034097cec16cca35c6f` | SUCCESS — gen-l10n, format, analyze, boundaries, dependencies, l10n parity, `flutter test --coverage`, coverage gate (91.5%), release APK build, artifact upload | https://github.com/eng-hanysabry/multistore/actions/runs/48359402467 |

The PR touches `api/**`, `app/**` and `contracts/**`, so both path-gated jobs ran rather than
being skipped: the `changes` job reported relevant changes in both workflows, and no step in
either job is in a skipped state. Per-test visibility in CI is suite-level, not per case.

Earlier heads in this series, for the record: `99bbb81` (api runs/48345671465, app
runs/48345671506), `4c8260e` (runs/48350247820, runs/48350247897), `4edfbb3`
(runs/48356306548, runs/48356306454).

## 5. Not run

| Item | Why | Remaining verification |
| --- | --- | --- |
| Local APK build | no Android SDK in this environment | CI step 15 on 99bbb81 succeeded; a device run is still outstanding |
| Local single-command `flutter test --coverage` | 1 CPU / 2 GB sandbox, per-command limit | CI step 13 on 99bbb81 succeeded |
| `merchant_access` and `merchant_media` Flutter batches locally | same limit | covered by CI's full suite |
| STM-15, STM-17, STM-18 case-by-case | not re-derived in this pass | their suites pass in CI and locally |
| ADM-06 60-second bound | measured on a local instance only (`test/rls/admin-tenant-cache.rls.spec.ts`: 200 immediately after suspension, 404 after 61 s), not against a deployed environment | a timed check against a deployment |
| Coverage re-measurement after the review-closure tests | the combined `--coverage` run over 58 suites exceeded this sandbox's per-command time limit once the 62-second cache spec was included; the numbers in row 10 are the last complete measurement, before the 12 tests added here | CI's `test:all` job measures coverage on this head |
| Any production or deployed-environment check | nothing was deployed | separate from IP-8 |

## 6. What this report does not do

It does not close a gate. G-12, G-16 and G-23 stay OPEN with `AVAILABLE EVIDENCE — PENDING
SIGN-OFF`, and the independent review (Phase 7) is not performed here.

## 7. Independent review findings and resolutions

The review is committed verbatim as `docs/ip8/IP8_security_review.md`. It found no blocker and no
high-severity defect. This section is the resolution record for every finding it raised.

| Finding | Severity | What I did | State |
| --- | --- | --- | --- |
| MEDIUM-1: the audit-failure, rollback and cache-consistency tests the plan requires do not exist | MEDIUM | Added all three categories. (1) `api/test/unit/admin-audit-writer.spec.ts`: `write` propagates so the caller transaction aborts; `recordOutsideTransaction` resolves and logs exactly once on a failed insert, on a failed transaction, and carries only action + outcome in the log. (2) `api/test/rls/admin-http.rls.spec.ts` gains two cases: a FAILED audit row is actually produced when the operation itself fails (tenant INSERT revoked, 503 `UNAVAILABLE`, no tenant row, exactly one FAILED row); and a failed audit insert stops the privileged change from committing (audit INSERT revoked, 503, no tenant row, no audit row). (3) `api/test/rls/admin-tenant-cache.rls.spec.ts` asserts the cache window the reviewer measured: 200 immediately after S3 suspends the tenant, 404 after 61 s. Executed locally: 4 + 2 + 1 tests, all pass. | CLOSED |
| LOW-1: the contract says 204 for S4 revoke, the route answers 200 with a body | LOW | Followed the instruction to make the contract match the implementation, not the reverse: `admin-membership.controller.ts` now documents `@ApiOkResponse({ type: AdminMembershipViewDto })` instead of `@ApiNoContentResponse`, and `contracts/openapi.json` was regenerated. `npm run contract:check` passes (exit 0). The Flutter contract test (`app/test/features/catalog/data/openapi_contract_test.dart`, 5 tests) passes. The app's `deleteNoContent` call still works because the body is optional to it; it was left as-is rather than changed in the same pass. | CLOSED |
| LOW-2: two documentation statements contradict the implementation | LOW | `docs/ip8/IP8_admin_module.md` now says a revoked or expired session answers `403 FORBIDDEN` (`session_not_active`) and only a missing or unverifiable token is a 401 from the global guard; the `401`/`or 401 when the session is gone` sentences are gone. The OpenAPI `message` field description in `admin-dto.ts` now describes fixed human-readable text with the reason kept to the audit row. | CLOSED |
| LOW-3: the privileged role holds grants no IP-8 operation uses | LOW | New migration `api/prisma/migrations/20261209190000_ip8_admin_least_privilege/migration.sql` revokes `DELETE` on `memberships` and `SELECT` on `categories`, `products`, `media_assets`, `store_branding`, `favorites`. No grant turned out to be needed by an S1-S6 path: the admin repository touches only `tenants`, `users` (four columns), `memberships`, `audit_log` and `admin_step_up`. New suite `api/test/rls/admin-grants.rls.spec.ts` asserts the exact grant set, the `users` column restriction, that `DELETE FROM memberships` is refused with `42501` while `UPDATE ... SET status = 'REVOKED'` still works, that the five tables are unreadable, and that the routes' own reads and audit write still work. All RLS suites pass with the migration applied. | CLOSED |
| LOW-4: anonymous traffic to `/admin/*` is not throttled, and the policy comment claims the ip bucket bounds it | LOW | Took the reviewer's second option: corrected the comment. `admin-rate-limit-policy.ts` now states that the ip bucket bounds attributable traffic only, that the global `JwtAuthGuard` answers an unauthenticated request 401 before the limiter runs, and that anonymous probing is bounded only by what the deployment puts in front of the API. Recorded as an open limitation, not as covered. No production behaviour changed. | CLOSED as a documentation fix; the underlying limitation is recorded below |
| LOW-5 (raised by the closure review): the route suite ran against the pre-review grant set, and `ip4.rls.spec.ts` still asserted the removed `DELETE` | LOW | `admin-http.rls.spec.ts` now applies `20261209190000_ip8_admin_least_privilege`, so every admin route is exercised under the grants that actually ship; `ip4.rls.spec.ts` applies it too and its expected row for `multistore_admin` on `memberships` is now INSERT/SELECT/UPDATE. The catalog, media, branding and favorites revokes are guarded on table presence, so the migration applies on a database where IP-5 and IP-6 have not run. Executed: ip4 + admin-http + admin-grants together, 53 tests pass. | CLOSED |
| Nit: the least-privilege migration's header said `admin_step_up` keeps `SELECT, INSERT, UPDATE` | NIT | Header corrected to `SELECT, INSERT`, with the reason (a step-up row is inserted once and read until it expires; nothing updates it). | CLOSED |
| GAP-1: S7 (Gmail OAuth start) is not implemented | GAP | Accepted deferral, not an open decision. On 10 December 2026 the user chose Option 1 (user message 90687306, relayed by the main agent): the existing operator script `scripts/gmail-authorize.ts` stays unchanged, and no Super Admin endpoint, OAuth callback, redirect allowlist or new OAuth architecture is added. Nothing in the S7 area was coded or changed after that decision. It stays recorded here as a limitation of the delivered scope. | CLOSED as an accepted, documented out-of-scope deferral |

What stays open after this pass:

- Anonymous throttling of `/admin/*` (LOW-4): the limitation is now documented in the code and
  here. Closing it means registering a throttler as an `APP_GUARD` ahead of the auth guard, which
  changes the behaviour of every route in the API and is not part of this milestone.

S7 (Gmail OAuth start) is not open work: it is an accepted, documented out-of-scope deferral, as
recorded in the GAP-1 row above. S6 reports Gmail state without calling it, and no route starts a
Gmail authorization.

## 8. Definition of Done (plan section 12) and milestone status

The plan's Definition of Done has 56 items across five groups. Every item is satisfied except the
two that depend on S7, which the user has accepted as deferred.

| Group | Items | State |
| --- | --- | --- |
| Backend | 19 | 18 satisfied. The remaining item, "S7 implemented", is an accepted, documented out-of-scope deferral (below), not open work. |
| Admin Route Protection | 8 | All satisfied. |
| Flutter | 12 | 11 satisfied. "S1-S7 screens implemented" is satisfied for S1-S6 plus D3; the remaining S7 item is covered by the same accepted, documented out-of-scope deferral. |
| Documentation and Evidence | 12 | All satisfied. |
| Quality and Review | 5 | All satisfied. |

**Milestone status: complete as delivered. S7 (Gmail OAuth start) is an accepted, documented out-of-scope deferral, not open work and not a pending decision.**

The distinction that matters, in the words to use:

> IP-8 is complete as delivered. One plan item, S7 (Gmail OAuth start), is not implemented. On 10
> December 2026 the user decided that the existing operator script `scripts/gmail-authorize.ts`
> stays unchanged and that no Super Admin endpoint, OAuth callback, redirect allowlist or new OAuth
> architecture is added. S7 is therefore an accepted, documented deferral outside the delivered
> scope, not unfinished work and not a pending decision. IP-8 implementation is complete as
> delivered, with S7 accepted as an out-of-scope deferral. Related release-gate approvals remain
> pending and are tracked separately.

That is not the same as "S7 is done", and it is not the same as "S7 was forgotten": the operator
script still performs the one-time authorization, and the absence of a server-side OAuth surface is
recorded here, in the admin module documentation, in the G-23 and STM-24 evidence, in the route
inventory comment, in the Flutter notes and in the PR body.
