# IP-7 M8 — IP-6 Regression Map

Status: M8 implementation record. Every entry points at real test evidence in `app/test/`. No runtime/device or live-backend verification exists anywhere in this project; "verified" below means automated tests, green locally and in App CI on the M8 branch.

## 1. Scenario source and documentation conflict

The approved plan (`docs/ip7/IP7_plan.md`, §K, "Integration") references "the 18 scenarios in her 16.3 mapped to M1 to M8".

**Conflict, reported as required:** no document in this repository contains a section 16.3 or an enumerated list of 18 scenarios. `docs/spec/MultiStore_Final_Technical_Document_v4.9.md` has no 16.3. The source is one of her documents outside the repo, so the 18-scenario list cannot be enumerated or counted from repository evidence. Per the M8 authorization, only what can be verified is mapped below; no scenarios are invented to reach a number.

The verifiable regression dimensions in the repo are the plan §K "IP-6 regression" categories and the plan §K threat scenarios. Both are mapped here.

## 2. IP-6 regression categories (plan §K, verbatim names)

| # | Scenario (plan §K) | Expected behavior | Test file | Group / test | Status | Gap |
|---|---|---|---|---|---|---|
| R-1 | Guest browsing | Guests browse catalog, categories and product details without a session | app/test/features/catalog/integration_guest_browse_test.dart | 4 journey tests | Existing test, green | none |
| R-2 | Customer auth | Register/login/verify/reset journeys | app/test/features/auth/integration_auth_journey_test.dart | journey test + auth_screens_test.dart | Existing, green | none |
| R-3 | Favorites | Customer adds/removes/lists favorites; guest sent to login with `from` | app/test/features/favorites/integration_favorites_journey_test.dart; favorites_screen_test.dart; favorites_notifier_test.dart | 3 journey tests + screen/notifier suites; Arabic variant added in M8 | Existing + M8 addition, green | none |
| R-4 | Product details | Details screen, price rules, media | app/test/features/catalog/presentation/screens_test.dart (+ AR variants) | screen suite | Existing, green | none |
| R-5 | Public branding view and logo fetch | Store profile/theme render; logo served via URL | app/test/features/branding/integration_branding_journey_test.dart; public_store_branding_test.dart (merchant_branding) | 3 journey tests + public store tests | Existing, green | none |
| R-6 | Contact Store and url_launcher | Public contact channels open via url_launcher | app/test/features/branding/presentation/contact_links_test.dart (url launcher) + merchant_contact public-store tests | contact link tests; public store contact tests in merchant_contact_widget_test.dart | Existing, green | none |
| R-7 | Tenant isolation | One tenant's data never appears under another | app/test/features/merchant_products, merchant_media, merchant_logo (existing notifier tests); merchant_branding/merchant_contact/merchant_categories widget tests (M8 two-tenant isolation groups) | tenant switch + late-async-overwrite tests | Existing + M8 additions, green | none |
| R-8 | Session management | Refresh single-flight, expiry clears session, no silent downgrade, no stale async after session/tenant change | app/test/core/network/auth_interceptor_test.dart (9); session_controller_test.dart (9); merchant_flow_test.dart "token refresh and logout" + "session expiry during feature operations (IP-7 M8)" | expiry during load/save added in M8 | Existing + M8 additions, green | none |
| R-9 | AR/EN | Directional layouts, localized strings, ARB parity | [ar] variants in 15 test files; media_l10n_test.dart; favorites Arabic test (M8); test/tool/l10n_parity_test.dart (M8) | direction, content, parity | Existing + M8 additions, green | none |

## 3. Threat scenarios (plan §K)

| # | Scenario (plan §K) | Expected behavior | Test file | Status | Gap |
|---|---|---|---|---|---|
| T-1 | Manual tenantCode change | Backend 404 without membership; app shows generic unavailable, no store hint | merchant_flow_test.dart (store routes), per-feature "store not listed" tests | Existing, green | none |
| T-2 | Token reuse for another user | Server-side (signature/sid/session, rotation, reuse detection) | api-side concern; app interceptor tests cover single-flight refresh only | Covered indirectly | Server enforcement not app-testable |
| T-3 | Membership ends mid-screen | Next request 403/404; tenant state cleared; back to store selection | per-feature "access revoked goes to store selection" tests (branding, contact, categories, products, media, logo); F-1 regression tests (M2) | Existing, green | none |
| T-4 | Product ID from another store | 404; no cross-store data | merchant_products notifier tenant-isolation tests; two-tenant widget tests (M8) | Existing + M8, green | none |
| T-5 | Replay upload after session expiry | 401; no auto-replay after failed refresh | merchant_flow_test.dart "save hits 401 and refresh fails" (M8): one PATCH, no blind retry | M8 addition, green | none |
| T-6 | Direct API use outside Flutter | Server-side guards + RLS; Flutter hiding is UX only | api-side concern | Covered indirectly | Server enforcement not app-testable |
| T-7 | Logs never contain tokens/auth bodies/image bytes | No logging of secrets | no logging framework in app; manual code property | Not covered by an automated test | Manual property, documented |

## 4. New tests added during M8

- access_denied_flash_test.dart (8): F-6 no-flash and real-denial, deterministic (Completer-gated).
- merchant_flow_test.dart: 2 session-expiry-during-operation tests.
- merchant_branding / merchant_contact / merchant_categories widget tests: two-tenant isolation groups (switch + late async overwrite), 5 tests.
- favorites_screen_test.dart: 1 Arabic/RTL test.
- test/tool/l10n_parity_test.dart (6), test/tool/dependency_guard_test.dart (6), boundaries_test.dart (+4 fixtures).

## 5. Uncovered / indirect

- T-2 and T-6 are server-enforced; the app cannot test them beyond its own correct behavior.
- T-7 is a code property, not an automated test.
- The 18-scenario list from "her 16.3" remains unverifiable from the repo (section 1). If she supplies the list, this map extends to it one row per scenario.
