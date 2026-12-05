# MultiStore IP-6 — Guest & Customer Flutter App: Approved Plan

Status: APPROVED 28 Nov 2026 (Telegram 31855059/31855066/31855074/31855080/31855082), based on the planning report of the same day (Telegram 31817898/31817903/31817910). Execution authorization covers M0 Foundation + M1 Guest Browsing, LOCAL ONLY: no staging, no commit, no push, no PR/merge, no M2, no backend changes. Editable files: `app/` (within M0/M1), `docs/ip6/IP6_plan.md`, `docs/dependencies.md`. `contracts/openapi.json`, `api/`, schema and migrations are read-only references.

Grounded in the repo at HEAD `63ebf95`: `contracts/openapi.json`, spec v4.9 (`docs/spec/MultiStore_Final_Technical_Document_v4.9.md`), `docs/ip5/IP5_schema_design.md` (J4/A-06, J7/A-09), `docs/folder-structure.md`, `app/` sources.

## 1. Architecture assessment

The app is an IP-2 foundation shell, not yet a feature app:

- Present: `main.dart` (env validation + ProviderScope), `app.dart` (MaterialApp with gen_l10n wired), `core/config/environment.dart` (`API_BASE_URL` via `--dart-define`, validated, never logged), `design_system/layout/directional.dart` + `tokens/spacing.dart` (RTL-aware helpers), generated localizations, import-boundary checker (`app/tool/check_boundaries.dart`), tests for each.
- Packages before IP-6: `flutter_riverpod ^3.0.0`, `material_ui ^1.1.0`, `flutter_localizations` (SDK), `intl`; dev: `mocktail ^1.0.4`, `flutter_lints ^6.0.0`. SDK `^3.14.0`.
- Absent (built in M0): `core/network`, `core/error`, `core/storage`, `core/routing`, tenant context, design-system state components, and all `features/*`.

Assessment (approved): the spec 4.2 architecture (feature three-layer presentation/domain/data, Riverpod for DI+state, no codegen, directional-only layout, gen_l10n) fits IP-6. **Continue the existing structure; no rebuild, no state-management change.**

## 2. OpenAPI / API capability matrix (contracts/openapi.json @ 63ebf95)

| Capability needed by 18.1/18.2 | API exists? | Operation / gap |
|---|---|---|
| Store entry by tenant code | YES (implicit) | Tenant code is the path segment `/t/{tenantCode}`; unknown/suspended → 404 no detail (TenantResolverGuard) |
| Store branding (colors, logo) | **NO — GAP** | No branding/store-profile endpoint; `tenants.contact_details` deferred (J7, no column) |
| Browse published categories | YES | `PublicCatalogController_listCategories` GET `/t/{tenantCode}/categories` |
| Browse published products | YES | `PublicCatalogController_listProducts` GET `/t/{tenantCode}/products` |
| Search by name | YES | same operation, `q` query param (maxLength 100) |
| Product detail + image | YES | `PublicCatalogController_getProduct` GET `/t/{tenantCode}/products/{id}`; image via D3 `MediaImageController_serve` GET `/t/{tenantCode}/products/{productId}/media/{mediaId}/image` |
| Cursor pagination | YES | `limit` (1–50, default 20), opaque `cursor`, `nextCursor` in `Page` response |
| Register / verify / resend | YES | `/auth/register`, `/auth/verify-email`, `/auth/resend-verification` |
| Login / refresh / logout / reset / change | YES | `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/password/*` |
| Customer profile view/edit (C8) | **NO — GAP** | No `/me` or profile endpoint |
| Favorites (C7, J4) | **NO — GAP** | No favorites table (A-06), no endpoints |
| Contact Store (G7/C9, J7) | **NO — GAP** | `tenants.contact_details` has no column (A-09) and no public read route |
| Rate limiting on public catalog | YES | 429 + `Retry-After` header; body `{code:"RATE_LIMITED", message, requestId}`; provisional 60 req/60 s per IP per endpoint |

Response shapes verified against the API implementation (read-only reference): `Page<T> = { items: T[], nextCursor: string|null }`; `PublicCategory = { id, name, createdAt }`; `PublicProduct = { id, name, description|null, priceAmount: string|null (exact numeric(14,3) decimal text, never float), priceCurrency: string|null, categoryId: string|null, publishedAt, createdAt, imageUrl: string|null }`. `imageUrl` is a RELATIVE D3 path `/t/{tenantCode}/products/{productId}/media/{mediaId}/image` built by the server from the verified tenant code. Error envelope everywhere: `{code, message, requestId}`.

## 3. Guest & Customer screen map

Access: G = Guest, C = Customer (Customer can do everything Guest can, C6).

| Screen | Route | Access | API | States | Milestone |
|---|---|---|---|---|---|
| Store entry (manual tenant code) | `/` | G, C | first catalog call validates the code | loading / error (404 store not found, no detail) | M1 |
| Store home (neutral default theme) | `/t/:tenantCode` | G, C | implicit | success / 404 | M1 |
| Categories listing | `/t/:tenantCode/categories` | G, C | `listCategories` | loading / success / empty / error / 429 | M1 |
| Products listing (+ category filter) | `/t/:tenantCode/products?categoryId=` | G, C | `listProducts` | loading / success / empty / error / 429 | M1 |
| Search | `/t/:tenantCode/search` | G, C | `listProducts?q=` | loading / success / empty / error / 429 | M1 |
| Product details + image | `/t/:tenantCode/products/:id` | G, C | `getProduct`; image from `imageUrl` (D3) | loading / success / error(404) / 429 | M1 |
| Registration / verification / login / reset | `/auth/...` | G | auth operations | per flow | M2 (not started) |
| Customer profile (C8) | — | C | **GAP** | — | deferred |
| Favorites (C7) | — | C | **GAP** | — | deferred |
| Contact Store (G7/C9) | — | G, C | **GAP** | — | deferred |
| Store home + branding (G3 full) | `/t/:tenantCode` | G, C | **GAP: branding endpoint** | neutral default in M1 | deferred |

Merchant/Admin screens: out of scope for IP-6.

## 4. User flows (M1 subset)

1. Guest enters store code → navigate to `/t/:tenantCode` → first catalog request validates the code; unknown/suspended tenant shows a 404-safe state with no detail (no existence leak).
2. Browse categories: `listCategories`, paginated; loading/success/empty/error/429 states.
3. Browse products: `listProducts` with cursor "load more", pull-to-refresh, category filter via `categoryId`; tenant/filter change resets cursor, ignores stale results, prevents duplicate requests and duplicate products across pages.
4. Search: `listProducts?q=`, debounced, maxLength 100 respected, no empty-query requests, stale search results discarded, cursor never shared between queries, no client-side filtering as a server-search substitute, no automatic retry on 429 (manual retry after the Retry-After wait is shown).
5. Product details: `getProduct`; only actually-available fields rendered; drafts never shown (server 404 = unavailable); no invented data.
6. Product image via D3: render `imageUrl` exactly as given (relative D3 path resolved with Dart `Uri` resolution against `API_BASE_URL`, honoring its path prefix — never string concatenation, never assuming the base is a domain root; absolute URLs checked for allowed scheme/host matching the API origin, no credentials to untrusted hosts). Loading/error/empty placeholders; `Image.network` only; no Drive URL, storage key or media-key construction client-side.

Every state in Arabic RTL and English LTR. Flows 7–8 of the planning report (registration, login, guest→customer transition) are M2 and NOT STARTED.

## 5. RTL/LTR strategy

- gen_l10n with ARB files; layout direction follows locale; `EdgeInsetsDirectional`/`AlignmentDirectional` only; no hardcoded visible strings; errors mapped from machine-readable codes to ARB strings.
- Numbers/prices via `intl` locale symbols with string-based decimal formatting that preserves all three decimal places (never floating-point); Arabic and English locales; currency code handled; null price/currency handled.
- Directional navigation icons auto-mirror; product images and neutral icons are not flipped.
- Widget tests run each screen and state in both Arabic RTL and English LTR.

## 6. Approved decisions (D1–D10)

| # | Decision (as approved) |
|---|---|
| D1 Branding | Deferred past M1. M1 starts with a clean default store UI keyed by tenantCode and a neutral default theme. No invented store name/colors/logo; no waiting for a branding endpoint. STORE_LOGO has no approved public serving route: the product-image D3 route must NOT be used for a logo. Branding is planned into a later backend batch with contact_details and Favorites after M1/M2. |
| D2 Dio | APPROVED. dio is the base HTTP client, per architecture and IP-6 specs. |
| D3 GoRouter | APPROVED. Store routes: `/`, `/t/:tenantCode`, `/t/:tenantCode/categories`, `/t/:tenantCode/products`, `/t/:tenantCode/search`, `/t/:tenantCode/products/:productId` (final split may adapt to current routing while preserving tenant path context). Path-based store links approved; NO Android App Links / iOS Universal Links / domain or platform configuration in this phase. |
| D4 flutter_secure_storage | APPROVED for a secure token-storage abstraction under `core/storage` for M2 use. In M0/M1: no Login/Register/Verification, no Auth Interceptor, no refresh flow, no real tokens written, no real accounts, and secure storage is NOT used for language, onboarding or other non-sensitive data. |
| Image caching | cached_network_image DEFERRED. M1 uses `Image.network` with suitable loading/error placeholders. |
| D5 Favorites | Deferred to a later backend batch after M1/M2. No Flutter favorites UI or API calls now. |
| D6 contact_details | G-note approved as-is (merchant publishes contact data; app renders available contact methods; device handles the call/message; the server never sends messages or calls on the user's behalf). Implementation deferred to a separate backend batch after M1/M2; no schema/API change now. |
| D7 Customer Profile | Deferred. No `/me` or profile endpoints or profile UI now. |
| D8 Tenant context continuity | Tenant context is designed independent of authentication state and is preserved across a later Guest→Customer transition. No authentication flows in M1. |
| D9 Onboarding localization | Temporary ARB placeholder keys where needed; no final marketing copy invented; no persistent-preferences dependency. |
| D10 Deep links | `/t/:tenantCode` path approved; manual tenant-code entry stays available in M1. No custom scheme, platform association files or domain setup now. |

## 7. Approved package list

Only these three may be installed (each recorded in `docs/dependencies.md` with resolved versions, roles and licenses):

| Package | Role | License |
|---|---|---|
| dio | HTTP client (`core/network`) | MIT |
| go_router | Declarative routing with tenant path context (`core/routing`) | BSD-3 |
| flutter_secure_storage | Token-storage abstraction for M2 (`core/storage`) | BSD-3 |

Forbidden: cached_network_image, shared_preferences, any fourth package, force/dependency overrides, blanket dependency upgrades, Flutter SDK upgrade, replacing Riverpod/gen_l10n or any existing dependency. Reused as-is: flutter_riverpod, intl, material_ui, flutter_localizations, mocktail (dev), flutter_lints (dev).

## 8. Deferred backend gaps (out of M1; documented, not worked around)

1. Branding/store-profile public read (blocks full G3 store home; M1 ships a neutral default store UI).
2. Favorites API + schema (J4/A-06; blocks C7).
3. contact_details column + public read (J7/A-09; blocks G7/C9 Contact Store).
4. Customer profile endpoints (C8; no `/me`).
5. Store directory deliberately absent (G2: manual code entry / path links only).

Planned sequencing: one backend batch after M1/M2 covering branding + contact_details + favorites, then Flutter slices for each. Profile per D7 decision.

## 9. Milestones and acceptance criteria

| Milestone | Scope | Acceptance |
|---|---|---|
| M0 Foundation | `core/network` (dio, base URL from API_BASE_URL incl. its path prefix, timeouts, typed client, JSON decoding, cancellation, safe error mapping, no sensitive logging, no Auth Interceptor), `core/error` (typed errors: envelope {code,message,requestId}, connection, timeout, server, 401/404/429, invalid data; Retry-After parsed from headers, validated, exposed as a wait duration, no invented duration on malformed values, no automatic retries), tenant context (route-path-derived only; never from body/header/query; no cross-tenant mixing; stale results of previous tenant cancelled/ignored), `core/routing` (GoRouter: root/manual entry, `/t/:tenantCode` and catalog routes, correct back navigation, unknown-route handling, 404-via-API tenant handling, no auth guards), `core/storage` (secure token-storage abstraction: read/write/delete, safe error mapping, no sensitive logging, testable with fake storage), design-system state components (loading/empty/error+retry/image-loading/image-error/404/429 using existing tokens, directional layout, theme, ARB), boundary checker update (domain/ imports no Flutter, no dio, no presentation code, no platform storage; violation-detection proof test) | All M0 unit tests pass (dio config, base URL/path prefix, error mapper, 429 Retry-After parsing, tenant extraction, tenant switching/stale handling, router paths, storage abstraction with fake, boundary rules, no-secret-logging); analyze/format/boundary checks clean |
| M1 Guest Browsing | The M1A–M1G slice: store entry, categories, products (pagination ≤50 page size, filter, load more, pull-to-refresh, duplicate/stale prevention), search (debounce, maxLength 100, 60 req/60 s respect, manual retry after Retry-After), product details, D3 image rendering, decimal price formatting (no precision loss, large NUMERIC(14,3) values, EGP and other currencies, null handling) | Contract tests against `contracts/openapi.json` fixtures (operations/paths, query params, response models, error envelopes, pagination cursor, imageUrl, Retry-After); widget tests in AR RTL + EN LTR for every screen and state (loading/success/empty/error/404/429) incl. debounce, filter changes, pagination, duplicate/stale prevention, tenant switching, image states, decimal display; Guest Browse integration test over a fake/mock Dio adapter with no external network (enter code → categories → products → paginate → search → detail → image URI resolution → image state → 404/429), in both languages where applicable; `flutter analyze`, `flutter test`, `dart run tool/check_boundaries.dart` all run and reported with real counts |
| M2 (NOT STARTED) | Auth: register, verify, login, refresh, logout, reset; route guards; secure storage use | separate authorization |
| M3/M4 (NOT STARTED) | Favorites UI; Contact Store + profile | after their backend batches and contracts are approved |

## 10. Security/privacy requirements

- Tenant from the URL path only; never trust body/query/header tenant values.
- No tokens in M1; no sensitive logging (Authorization headers, tokens, passwords, verification codes) anywhere; guest requests carry no Bearer token.
- Public routes: no auth interceptor in M0/M1.
- Rate limiting: honor Retry-After; no client retry loops; no background jobs; search debounce keeps the app well under the provisional 60/60 s budget.
- No Drive URLs, storage keys or media-key construction client-side; `imageUrl` rendered as given.
- All security gates remain OPEN (G-12, G-16, G-21 explicitly); STM-22 remains NOT VERIFIED and must not be considered PASS because IP-6 started; DI-1 remains Deferred. This plan changes no gate state.
- Correction (2026-12-05, M8 reconciliation): STM-22 is VERIFIED - Local Evidence Only per docs/evidence/ip6/IP6_minibatch_evidence.md (19 tests: 13 unit + 6 RLS, approved). The NOT VERIFIED wording above is the earlier point-in-time record. This is not production verification and closes no gate; G-16 stays OPEN.
- Boundaries: local execution only; no staging/commit/push/PR; no `api/`, schema, migration or contract changes; no real Supabase/Google Drive/OAuth/credentials; no production API or credentials; no Vercel work.

## 11. Acceptance summary

M1 is complete only when: the M1 flow works against the real contract shapes with fake transport, every listed test ran and passed with real counts, analyze/format/boundary checks pass, and the final report shows actual `git` state proving no staging/commit/push and no out-of-scope changes. Outstanding at M1 end (by design): M2 auth not started; Favorites, contact_details, Profile, Branding deferred; no cached_network_image; no shared_preferences.
