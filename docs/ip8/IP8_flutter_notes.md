# IP-8 Phase 4 — Flutter Super Admin area (work in progress)

Scope: the Flutter half of IP-8 (plan section 8). The backend (section 7 and Phase 2) is
already on `feat/ip8-admin-foundation` with Draft PR #16. This note records exactly what is
implemented, what was executed, and what remains. Nothing here changes a Gate, Debt or STM
status.

## Playbook preflight (executed before any application source was read)

```
PLAYBOOK PREFLIGHT
- Project ID: multistore (derived from the git origin remote; the shared playbook registry
  has no record for it, which matches the earlier "registration Local Only, nothing
  published" note, so no project/multistore branch exists upstream)
- Worktree and branch: ~/flutter-playbook (main, clean, e59...); a fresh clone of
  https://github.com/eng-hanysabry/flutter-playbook because the playbook is an external
  repository and is not a file in this repo
- Relevant lessons found: NAV-001, NAV-002, STATE-002, STATE-003, STATE-004, NET-002,
  NET-003, NET-004, UI-010, UI-012, UI-013, UI-014
- Why each lesson is relevant:
  STATE-004 (role/tenant state isolation across role switches, stale cache, singleton reset)
  is the direct precedent for Super Admin session state and for never trusting cached client
  role data; STATE-003 (no alert spam after a failed submit) governs the S1-S4 form error
  paths; STATE-002 (Modular.get vs module injector) does not apply directly (this app uses
  Riverpod and go_router) but its root-cause rule - resolve shared services from the root
  container - maps to reading `adminRepositoryProvider` from the shared ApiClient;
  NAV-001 (exact route paths, no trailing slash) governs the admin route paths and the
  post-login return; NAV-002 (analyzer excludes) confirms the existing analysis_options
  keeps analyze fast; UI-012/UI-013/UI-014/UI-010 (persistent form controllers, widget-test
  viewport setup, logical Row ordering, Arabic descender clipping) govern the screens and
  their tests; NET-002/003/004 (covariant list leaks, no-internet mapping, no synthetic
  offline success) govern how admin API failures surface instead of being masked.
- Investigation areas suggested by the lessons: session/role state and its isolation, the
  route guard and its redirect loops, form submission error state, localized (RTL) layout and
  widget-test viewport configuration, repository/domain list mapping, and honest failure
  reporting for writes whose outcome is unknown.
- Knowledge retrieval completed.
```

Integrity note: before that preflight the only thing done against the app was listing
directory and file names. No application source file was read before the preflight.

## Implemented (batch F1: session and routing)

| File | Change |
| --- | --- |
| `app/lib/features/auth/domain/auth_models.dart` | `AuthRole.superAdmin` (`SUPER_ADMIN`), server-assigned only |
| `app/lib/features/auth/data/auth_api.dart` | login accepts a SUPER_ADMIN answer for any requested mode; any other unexpected role still fails closed |
| `app/lib/features/auth/application/session_controller.dart` | `SessionStatus.superAdmin`, `SessionState.superAdmin`, `isSuperAdmin`, role-to-state mapping |
| `app/lib/features/auth/presentation/screens/login_screen.dart` | Admin entry: no store context, no reset/register links, session adopted only for a SUPER_ADMIN answer |
| `app/lib/features/admin/domain/admin_route_policy.dart` | admin routes, validated return path, guard (pure Dart) |
| `app/lib/core/routing/app_router.dart` | `/admin/login` route and the admin guard hook in `appRouteRedirect` |
| `app/lib/features/favorites/.../favorites_screen.dart` | exhaustive switch covers the new status |
| `app/lib/l10n/app_en.arb`, `app_ar.arb` | admin keys in both locales |

Guard behaviour: guest -> admin login keeping the destination; a still-restoring session is
never redirected; a Super Admin at the login route goes to the area; an ordinary signed-in
user is NOT redirected and sees Access Denied (same convention as the Merchant subtree), so
there is no redirect loop and no silent sign-out.

## Implemented (batch F2: data layer for S1-S6 and D3)

| File | Change |
| --- | --- |
| `app/lib/features/admin/domain/admin_models.dart` | `AdminTenant`, `AdminMembership`, `AdminAuditEntry`, `AdminSystemStatus`, `AdminStepUp`, `AdminPage<T>`, all strictly parsed |
| `app/lib/features/admin/domain/admin_failure.dart` | failure vocabulary mirroring the API's admin codes plus transport failures |
| `app/lib/features/admin/domain/admin_repository.dart` | S1-S6 plus step-up contract |
| `app/lib/features/admin/data/admin_api.dart` | paths, bodies and query keys exactly as the controllers parse them |
| `app/lib/features/admin/data/admin_repository_impl.dart` | a body that does not match the contract becomes `InvalidDataError` |
| `app/lib/features/admin/application/admin_providers.dart` | repository provider, tenant list (paged), audit log (filtered, paged), system status, step-up and the protected writes |
| `app/lib/core/error/error_mapper.dart` | a 503 is now an `ApiError` so an admin UNAVAILABLE is distinguishable from a generic failure |
| `app/lib/features/admin/presentation/admin_error_text.dart`, `admin_access_denied_view.dart`, `admin_step_up_dialog.dart` | localized failure text, the Access Denied view, the D3 password dialog |

## Executed and passing (local, this box)

- `flutter analyze --fatal-warnings --fatal-infos`: No issues found.
- `flutter test test/features/admin`: 30 tests pass (12 route policy, 5 failure mapping, 13 transport contract).
- `flutter test test/features/auth test/tool`: 125 pass, then 69 pass after the l10n additions (auth role handling, l10n parity, boundary and dependency guards).
- `flutter test test/features/favorites test/features/merchant_access test/core`: 245 pass.
- `flutter test test/features/merchant_categories test/features/merchant_products test/features/merchant_access`: 490 pass (re-run after the 503 mapping change).
- `dart run tool/check_boundaries.dart`: 258 files, 0 violations.
- `dart run tool/check_l10n_parity.dart`: 365 keys, 0 mismatches.

Level of evidence: analyzer, unit and widget-test level only. There is no Android SDK and no
device in this box, so nothing here is a device run and no Flutter check is claimed beyond
what was executed above.

## Implemented (batch F3: S1 with S3 on each row)

| File | Change |
| --- | --- |
| `app/lib/features/admin/presentation/admin_tenants_screen.dart` | S1 list (paged, refresh, empty, loading, error, denied) with S3 suspend/reactivate per row behind the D3 password dialog |
| `app/lib/core/routing/app_router.dart` | `/admin` route |
| `app/lib/l10n/*.arb` | screen keys in both locales |

S3 flow as executed: password dialog -> POST /admin/step-up -> PATCH /admin/tenants/:id. A
write that still answers STEP_UP_REQUIRED (the five-minute window expired in between) asks
for the password once more instead of failing silently. Cancelling the dialog sends nothing.

Batch F3 tests executed: 6 widget tests over the real router, session controller and admin
data layer with only the HTTP adapter faked - list renders, an ordinary signed-in user gets
Access Denied with zero admin requests, empty state, 503 -> error state -> retry succeeds,
suspend asks for the password then PATCHes the status, and cancel sends nothing. Plus the
30 F2 tests and 161 auth/tool tests still green; boundary check 263 files 0 violations; ARB
parity 377 keys 0 mismatches.

## Implemented (batch F4: S2 and S6)

| File | Change |
| --- | --- |
| `app/lib/features/admin/presentation/admin_tenant_create_screen.dart` | S2 create tenant: code + name, client-side required checks, conflict and validation messages inline, controllers owned by the State (playbook UI-012) |
| `app/lib/features/admin/presentation/admin_status_screen.dart` | S6 status: database, RLS canary and mail with the degraded reason, explicit refresh only |
| `app/lib/core/routing/app_router.dart` | `/admin/tenants/new` and `/admin/status` routes |

Batch F4 tests executed (5 widget tests, same harness): create posts exactly code+name and
returns to the list; empty fields are refused with no request at all; a duplicate code shows
the conflict message and stays on the form; S6 renders database/canary/mail with the degraded
reason; an ordinary Merchant session is denied and makes no request. All 41 admin tests pass.

## Implemented (batch F5: S4, S5 and the localization tests)

| File | Change |
| --- | --- |
| `app/lib/features/admin/presentation/admin_memberships_screen.dart` | S4 grant and revoke for the tenant in the path, both behind the D3 password dialog; the screen reports the outcome of the action it performed because the API has no membership list endpoint |
| `app/lib/features/admin/presentation/admin_audit_screen.dart` | S5 audit log with an outcome filter, load more, empty state, and rows that never include the stored detail |
| `app/lib/core/routing/app_router.dart` | `/admin/tenants/:tenantId/memberships` and `/admin/audit` routes |
| `app/test/features/admin/presentation/admin_localization_test.dart` | Arabic RTL rendering of the tenant list and the status screen |

Batch F5 tests executed: 6 widget tests (grant posts the membership after the password,
revoke sends the DELETE, a malformed user id is refused before any request, the audit list
renders and filters by outcome, an empty log shows the empty state) plus 2 localization
tests asserting `TextDirection.rtl` and Arabic strings. 48 admin tests pass in total;
boundary check 270 files 0 violations; ARB parity 408 keys 0 mismatches; analyze clean.

## Implemented (batch F6: the entry point)

`app/lib/features/catalog/presentation/screens/store_entry_screen.dart` now shows an
Administration button only for a session the API reported as SUPER_ADMIN; a Customer and a
guest see nothing. It is a convenience, not a security control: the routes and every
operation are authorized by the backend.

Batch F6 tests executed: 3 widget tests (a Super Admin gets the entry and lands on `/admin`,
a Customer has none, a guest has none). 51 admin tests pass; 196 catalog/auth/admin tests
pass; boundary check 271 files 0 violations; ARB parity 409 keys 0 mismatches; analyze clean.

Full-suite sweep before the push, in batches so each run finished inside the tool timeout:
406 tests in merchant_branding, merchant_contact, merchant_media, merchant_logo and branding;
490 in merchant_categories, merchant_products and merchant_access; 245 in favorites,
merchant_access and core; 161 and 125 in auth and tool; 196 in admin, catalog and auth. No
failure in any batch. This is local evidence only; the branch CI has not run on these
commits yet because nothing is pushed.

## CI repair after the first push (format and coverage)

The first app workflow run on this branch failed twice, both times on a project
gate rather than on behaviour:

1. `dart format --set-exit-if-changed .` (run 48335656610, step 8). The local
   gate had run analyze, the tests, the boundary check and the l10n parity check
   but never the formatter. `dart format .` reformatted 17 admin files (8 lib, 9
   test); nothing but whitespace and line wrapping changed. After it, analyze was
   clean and the admin and auth tests passed, and the 17 files were pushed.
2. `Coverage gate (91.5% of instrumented lines)` (run 48336867851, step 14):
   line coverage 90.55% (6612/7302), 70 covered lines short. The gate was green
   on the Phase 3 head, so the shortfall came from the new admin files.

The gap was closed with behaviour tests, not with threshold changes and not with
tests that only touch lines:

| File | What it covers |
| --- | --- |
| `test/features/admin/presentation/admin_flows_test.dart` | S1 load more and the last-page cursor; S3 with a refused step-up (no write follows) and with the five-minute window expiring mid-write (the dialog asks again, the second write lands); an empty password refused inside the dialog; S5 outcome filter round trip and paging; a refused audit read becoming Access Denied with no further call; S4 refused step-up, refused revoke and an empty user id; the audit and membership screens in Arabic RTL |
| `test/features/admin/application/admin_providers_test.dart` | the notifiers on their own: paging, a failed page keeping the rows, a duplicate load more ignored, Access Denied on a refused list, audit filters carried into load more, S6 unavailable then recovered, step-up refusal, status replace, create prepend, refused grant and revoke, and a second write refused while one is in flight |
| `test/features/admin/presentation/admin_error_text_test.dart` | all twelve failure kinds in English and Arabic, each with its own text and no server message leaked |

Executed after the repair: `dart format --set-exit-if-changed .` 280 files 0
changed; `flutter analyze --fatal-warnings --fatal-infos` no issues; `flutter
test test/features/admin` 80 tests pass (51 before); `dart run
tool/check_boundaries.dart` 274 files 0 violations; `dart run
tool/check_l10n_parity.dart` 409 keys 0 mismatches. Uncovered lines in the admin
files themselves fell from 117 to 39 on the admin-only coverage run.

## Remaining

1. S7 (Gmail OAuth start) stays out, and the user has accepted that as a deferral: the operator
   script stays unchanged and no server-side OAuth surface or S7 screen is added (user message
   90687306).
2. Phase 5 (documentation and evidence reconciliation) was done in commit `a3289a7` (2026-12-12)
   for the final test report, the IP-8 evidence index, the S7 entry in `IP8_admin_module.md`
   and the register's environment line only. Nothing else was reconciled, and this file was not
   updated beyond this line.
