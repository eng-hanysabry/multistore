# IP-7 M7 notes (Merchant Store Logo)

## M6 merge result
PR #5 (Merchant Contact) was verified open with base `main` and HEAD exactly `d06e40cc4155cee968d4240d0210968c58a4c9de` (pre-merge checks: `app` run 47392244374 success, `api` run 47392244332 success on that HEAD), the diff was reviewed, then the PR was marked ready and merged with a merge commit. Merge commit `c0521c98aca7923ceec2fdeb7c9700b2ba198ff1`, merged 2026-12-04 18:18:42 UTC. Post-merge CI on `main` at the merge SHA succeeded before M7 started: `app` run 47396361224, `api` run 47396361291, `outbox-sweep` run 47396530925, all success. No force push, no history rewrite, no other change to `main`. The M6 branch was not deleted.

Playbook preflight: the external Flutter Playbook reading sequence ran before any M7 code. All 24 lessons were read in this run (validate ERRORS=0). The playbook registration for `multistore` remains Local Only (local commit d478763; nothing published; no token requested or used on the flutter-playbook remote).

## Scope
On the merchant Branding screen: pick a store logo from the device, upload it, see the current logo, remove it, and have the public store view refresh after a confirmed change. AR and EN, tenant isolation. Backend routes used exactly as they exist: `POST` and `DELETE /t/{tenantCode}/merchant/branding/logo`, `GET /t/{tenantCode}/merchant/branding`, and the public `GET /t/{tenantCode}/branding/logo?size=display`. No new endpoint and no backend behavior change.

## Backend contract (read from `api/src/modules/media` and `api/src/modules/branding`, no behavior change)
- Upload and attach are ONE atomic call: `POST` multipart field `file`, optional `Idempotency-Key` header, returns 201 with the media record `{id, kind: STORE_LOGO, status: ACTIVE, contentType, byteSize, widthPx, heightPx, createdAt, logoUrl}`. The same transaction replaces the previous logo. There is no separate finalize/attach step, so the app does not invent one.
- `DELETE` on the same path removes the logo: 204, idempotent (Clear/Remove is supported by the backend).
- The branding record (`GET /t/{tc}/merchant/branding`) carries `logoMediaId`; it is the has-logo source of truth. 409 `BRANDING_REQUIRED` when the store has no branding record yet, so the logo section asks to save branding first.
- Logo bytes for display come from the public `GET /t/{tc}/branding/logo?size=display` (webp; 404 when there is no logo).
- Limits are enforced by the backend only: 5 MB, jpeg/png/webp verified by content sniffing, 4000 px bound, SVG rejected. The client mirrors the size/type sniff as an early hint; the backend answer is always final.

## Flutter architecture (`features/merchant_logo`, mirrors M4/M5/M6)
- `domain/` (pure Dart): `StoreLogo`, repository interface; failures reuse the M4 `MediaFailure` model, extended with a `brandingRequired` kind for the 409 mapping.
- `data/`: API over the shared `ApiClient` (multipart POST, DELETE, public bytes GET), DTO parsing that refuses a wrong `kind`, a non-`ACTIVE` status, or a missing id (no unconfirmed success from an unexpected body).
- `application/`: a notifier keyed by tenant code (epoch, load generation, revoked flag, F-1 resolving counter, shared `handleTenantRequestFailure`). It watches the store membership and the branding record's `(status, logoMediaId)`. Success is shown only after the backend's 201/204. After a confirmed write it sets the applied logo, loads its bytes, reloads the merchant branding record, and bumps the M5 per-store `brandingRevisionProvider` — the only public-refresh path. A session or tenant change cancels an in-flight write and drops its result; nothing stale is applied to the new state (same semantics as M4).
- Idempotency follows the M4 rule: the same `Idempotency-Key` is reused only while the outcome is unknown (network/offline); a definitive answer (including 500 `STORAGE_FAILURE`) gets a new key on retry, and a new selection always gets a new key.
- `presentation/`: a logo section at the top of the existing Branding screen (states: no-branding hint, loading, empty with Add, current logo with Remove behind a confirm dialog, pending preview with Upload/Cancel, busy, per-action error with Retry). The shell `logo` tile stays disabled: the logo lives on the Branding screen, same precedent as the M4 `media` tile.
- No new dependency, no own HTTP client, no token storage, no route change.

## Deliberate exclusions (documented, not bugs)
- No lost-pick recovery for the logo: the M4 recovery mechanism is product-scoped. After an app restart with an unsent pick, the user picks again — the same as unsent M5/M6 form text.
- Local pick checks are hints only; nothing the backend would accept is normalized or altered, and the file is sent as picked.

## Tests
44 new tests, full suite 1088 passed locally (CI=true):
- domain/data: DTO parsing (contract body, wrong kind, non-ACTIVE status, missing id, non-map body all refused) and the `BRANDING_REQUIRED` failure mapping (definitive, not outcome-unknown).
- notifier (27): pick validation (bad type, oversize refused before any request), upload success only after 201, storage failure keeps the pending image, same-key retry only after a lost answer (fake replay returns the first result, one logo row), new selection gets a new key, attach state from the branding record, remove success/failure (failure keeps the current logo), double-submit ignored, no success before completion, Guest/Customer/foreign tenant send nothing (403/404 mapped, no unauthorized request), two tenants isolated, stale upload after a session change is cancelled and applies nothing, revision bumped only after a confirmed write, bytes 404 handled, replace keeps the old logo on failure.
- widget (12, EN and AR): no-branding hint, empty state with Add, current logo with Remove, pick-then-upload with the success only after the 201, refused type reported with nothing sent, upload failure with retry, remove confirm and cancel paths.

## Verification on the final HEAD `ded91427fbf8427eb4a9d2e1c75d21cb1fba1c58`
- `flutter test` full suite: 1088 tests passed (44 new). Run in seven directory batches, each `All tests passed!`, coverage merged from the seven lcov outputs.
- Coverage: 92.28% overall (5861/6351 lines; project bar 91.5%).
- `flutter analyze --fatal-warnings --fatal-infos`: no issues.
- `dart format --set-exit-if-changed`: clean.
- `dart run tool/check_boundaries.dart`: 159 files, 0 violations.
- `flutter gen-l10n`: regenerated; ARB key parity EN/AR holds.
- App CI on the exact HEAD: see the PR body (must pass; reported in the final closure report).

## Unchanged
Gates G-12, G-16 and G-21 stay OPEN. STM-22 stays VERIFIED with local evidence only. DI-1 and D7 stay DEFERRED. The M4 media idempotency/replacement and ORPHANED storage-cleanup debt stays open and untouched. Its effect on M7: the logo upload reuses the M4 failure/idempotency model, so it inherits the same known limitation — a storage-side orphan is possible in the same narrow window the M4 debt describes (backend-side cleanup); M7 neither worsens nor fixes it, and no M7 code claims to. The APK is a CI build-verification output: unsigned for production, placeholder API URL, not device-tested. No live backend test and no device test was run for M7. M7 stays a Draft PR; it is not marked ready, not merged, and no M8 work was started.
