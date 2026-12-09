# IP-8 final test report (plan section 10)

Head under test: `99bbb81fd358d05162c2ca201706d8f70ad8dae5`, branch `feat/ip8-admin-foundation`,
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
| 8 | Unit only | `npm test` | all pass | 32 suites / 405 tests | PASS (exit 0) | local |
| 9 | RLS | `npm run test:rls` | all pass against PostgreSQL | **24 suites / 346 tests passed** | PASS (exit 0) | local |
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
| api | 99bbb81 | SUCCESS — format:check, lint, typecheck, build, lint:migrations, contract:check, `test:all` against a `postgres:16` service | https://github.com/eng-hanysabry/multistore/actions/runs/48345671465 |
| app | 99bbb81 | SUCCESS — gen-l10n, format, analyze, boundaries, dependencies, l10n parity, `flutter test --coverage`, coverage gate (91.5%), release APK build, artifact upload | https://github.com/eng-hanysabry/multistore/actions/runs/48345671506 |

The PR touches `api/**`, `app/**` and `contracts/**`, so both path-gated jobs ran rather than
being skipped: the `changes` job reported relevant changes in both workflows, and no step in
either job is in a skipped state. Per-test visibility in CI is suite-level, not per case.

## 5. Not run

| Item | Why | Remaining verification |
| --- | --- | --- |
| Local APK build | no Android SDK in this environment | CI step 15 on 99bbb81 succeeded; a device run is still outstanding |
| Local single-command `flutter test --coverage` | 1 CPU / 2 GB sandbox, per-command limit | CI step 13 on 99bbb81 succeeded |
| `merchant_access` and `merchant_media` Flutter batches locally | same limit | covered by CI's full suite |
| STM-15, STM-17, STM-18 case-by-case | not re-derived in this pass | their suites pass in CI and locally |
| ADM-06 60-second bound | not measured | needs a timed end-to-end check against a deployed environment |
| Any production or deployed-environment check | nothing was deployed | separate from IP-8 |

## 6. What this report does not do

It does not close a gate. G-12, G-16 and G-23 stay OPEN with `AVAILABLE EVIDENCE — PENDING
SIGN-OFF`, and the independent review (Phase 7) is not performed here.
