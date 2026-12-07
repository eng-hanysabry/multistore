# Backend — Debt: Legacy Branding Update Bypasses Merchant Logo Lifecycle Protection

| Field | Value |
|---|---|
| Status | **OPEN — DOCUMENTED — PENDING SEPARATE REMEDIATION AUTHORIZATION** |
| Priority | Medium — caller and impact assessment pending |
| Origin | Discovered during independent review of the merged Backend Media Lifecycle Integrity milestone |
| Related merge | `3cb839c` (PR #8, `wip/backend-media-lifecycle-integrity`) |
| Classification | Legacy API / Media Lifecycle Consistency / Concurrency Protection |
| Register entry | `docs/DEFERRED_ISSUES.md` (DI-2) |
| Fix authorized | **Yes — 7 Dec 2026** (DI-2 remediation authorization) |
| Remediation | Implemented on `wip/di2-branding-logo-lifecycle`; see `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md` |
| Status after remediation | **IMPLEMENTED — PENDING INDEPENDENT REVIEW AND MERGE** (not merged, not reviewed, no gate closed) |

Evidence tags used in this document, as in the rest of `docs/`:

- **Fact from Code**: read from the source or migrations at merge commit `3cb839c`.
- **Engineering Inference**: a conclusion drawn from the code, not observed in a run.
- **Pending Decision**: needs her answer; not decided here.
- **Not Run**: no evidence exists for this item in this document.

## 1. The debt as recorded

**Description.** The legacy branding update endpoint writes `logo_media_id` directly, without using the merchant logo lifecycle coordination and locking mechanism added by the merged milestone. When a client submits a branding update without `logoMediaId`, the current implementation clears the merchant's logo reference and does not coordinate with the associated logo media record or the storage object lifecycle.

Consequences:

- The pointer is cleared.
- The logo media record is left unhandled.
- The storage object is left with no active reference.
- Lifecycle operations bypass the concurrency protection added for uploads and removals.

**Current impact.** The Flutter application does not send this request pattern. The endpoint remains an alternative write path, so external, legacy or future callers may. It is pre-existing code outside the merged PR and is not a regression.

**Expected remediation (not authorized now).** All merchant logo mutations follow the same lifecycle and concurrency rules; the legacy path must not silently clear the pointer merely because `logoMediaId` is omitted unless the contract requires it; intentional removal uses the coordinated lifecycle operation; API compatibility is preserved and omitted is distinguished from explicit null where the contract requires it.

**Required regression tests (for the eventual fix, not now).** Omitted `logoMediaId`; explicit null; valid `logoMediaId`; concurrent with upload; concurrent with removal; assertions on the pointer, the media records and the storage objects; regression tests for existing branding update behaviour.

**Scope boundary.** Discovered outside the merged PR, not an incomplete implementation and not a failed review. The merged PR is not modified and its history is not rewritten. Remediation does not begin without separate authorization.

## 2. The two write paths (Fact from Code)

| | Legacy branding path | Coordinated lifecycle path |
|---|---|---|
| Entry point | `PATCH /t/:tenantCode/merchant/branding` (`MerchantBrandingController.updateBranding`, `api/src/modules/branding/presentation/merchant-branding.controller.ts:46-49`) | `POST` / `DELETE /t/:tenantCode/merchant/branding/logo` (`MediaService.uploadLogo` / `removeLogo`, `api/src/modules/media/application/media-service.ts:386-443` and `:451-468`) |
| Application layer | `BrandingService.updateBranding` (`api/src/modules/branding/application/branding-service.ts:124-145`) | `MediaService` inside `idempotent(...)` (`media-service.ts:401-430`, `:455-465`) |
| Pointer write | `PrismaBrandingRepository.upsert` → `INSERT ... ON CONFLICT (tenant_id) DO UPDATE SET ... logo_media_id = EXCLUDED.logo_media_id` (`api/src/modules/branding/infrastructure/prisma-branding-repository.ts:78-88`, write at `:86`) | `lockLogoPointer` then `setLogoPointer` (`api/src/modules/media/infrastructure/prisma-media-repository.ts:132-139`, `:141-146`) |
| Pointer read before the write | none | `SELECT ... FOR UPDATE` (`prisma-media-repository.ts:132-139`) |
| Concurrency protection | none: the upsert takes no explicit lock and reads no pointer | row lock held to commit; `uploadLogo` and `removeLogo` serialize on it |
| Previous logo row | untouched (stays `ACTIVE`, unreferenced) | deleted in the same transaction that moves the pointer (`media-service.ts:421-427`, `:458-463`) |
| Storage objects | untouched (no cleanup, no `ORPHANED` bookkeeping) | previous logo's objects deleted after commit; a failed delete is kept as `ORPHANED` (`media-service.ts:441`, `:466`) |
| Idempotency | none (documented as a full-state replace) | `Idempotency-Key` replay support |

Both paths run through the same tenant transaction runner (`api/src/infrastructure/prisma/tenant-transaction-runner.ts:8-24`), which sets the RLS context per transaction and passes no `isolationLevel`, so both run at PostgreSQL's default READ COMMITTED.

## 3. Investigation answers

### 3.1 The legacy DTO, and omitted versus explicitly null `logoMediaId`

**Fact from Code.** The DTO declares `logoMediaId?: string | null` behind `@IsOptional() @IsString()` (`api/src/modules/branding/presentation/branding.dtos.ts:22-24`); `displayName` and `primaryColor` are required (`:11-16`) and `secondaryColor` is optional and nullable (`:18-20`).

The global pipe is `new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true })` (`api/src/common/http/configure-app.ts:20-22`). It strips unknown fields and rejects them; it does not distinguish an absent property from an explicit null, and `@IsOptional()` skips validation for both.

The service then collapses the two cases:

- `branding-service.ts:127` validates the logo only when the value is truthy, so neither `undefined` nor `null` reaches the media check at `:129-132`.
- `branding-service.ts:139` writes `logoMediaId: input.logoMediaId ?? null`, so an omitted field and an explicit null both reach the repository as `null`.
- `assertBrandingInput` (`api/src/modules/branding/domain/branding-rules.ts:32-43`) accepts `undefined` and `null` alike (`:38`).

**Result:** today the endpoint has no notion of "field absent". Omission and explicit null are the same instruction: clear the pointer. The existing unit test at `api/test/unit/branding-service.spec.ts:172` calls `updateBranding` with no `logoMediaId` at all and asserts nothing about the pointer; the behaviour is only pinned for the explicit-null case (`api/test/rls/branding-http.rls.spec.ts:437-440`) and the valid-id case (`:447-450`, `api/test/unit/branding-service.spec.ts:176-185`). No test exercises the case at all: the one helper that does omit the field, `setBranding()` (`api/test/rls/ip7.rls.spec.ts:343-348`), is called only before any logo exists (`:383`), and every other branding PATCH in the suite either sends an explicit `logoMediaId` or runs against a store with no logo.

### 3.2 Known callers, and whether the endpoint is meant to support partial updates

**Fact from Code.** The only client in this repository is the Flutter merchant app:

- `app/lib/features/merchant_branding/data/merchant_branding_api.dart:18-22` (`update`, commented "full replace").
- `app/lib/features/merchant_branding/data/merchant_branding_repository_impl.dart:17-27`.
- The body is built by `brandingUpdateBody` (`app/lib/features/merchant_branding/data/merchant_branding_dtos.dart:36-44`), which **always** includes `logoMediaId` (`:43`), taken from the record currently shown (`app/lib/features/merchant_branding/application/merchant_branding_providers.dart:264-272`, value at `:271`).
- The client states the rule it relies on: "`secondaryColor` and `logoMediaId` are always present (null clears), because the backend replaces the full record and an omitted logo would be removed" (`merchant_branding_dtos.dart:33-35`); the same rule is repeated on the model field (`app/lib/features/merchant_branding/domain/merchant_branding.dart:33-36`).

So the app never omits the field: it echoes the current value, which is consistent with the recorded impact that the Flutter application does not send the failing pattern. The remaining callers are backend tests (`api/test/rls/branding-http.rls.spec.ts`, `api/test/unit/branding-service.spec.ts`) and any external, legacy or future client, which cannot be enumerated from this repository.

**Partial updates:** the endpoint is documented and implemented as a full-state replace, not a partial update:

- Controller: "PATCH replaces the full record, so a replayed request has the same effect" (`merchant-branding.controller.ts:19-25`).
- Service: "PATCH replaces the full record, so replays are naturally idempotent" (`branding-service.ts:50-55`).
- Endpoint inventory: "Update (full-state)" (`docs/ip7/IP7_plan.md:196`), with the status "PARTIAL for logo (see section E) / IMPLEMENTED + CONTRACT GAP".
- The planning record already names this exact hole: "PATCH with logoMediaId null already unsets the pointer but leaves the media" (`docs/ip7/IP7_plan.md:243`).

### 3.3 Existing API compatibility requirements

**Fact from Code / Fact from OpenAPI.**

- `contracts/openapi.json` is generated from the code by `npm run contract:generate` and CI fails if it is stale (`docs/api.md:2`). Any DTO change in a fix must therefore be regenerated in the same change.
- The machine-readable contract does **not** currently pin this field: the `PATCH /t/{tenantCode}/merchant/branding` operation (`operationId MerchantBrandingController_updateBranding`) references `UpdateBrandingDto`, and that schema is empty (`{"type": "object", "properties": {}}`). It documents neither required fields nor the nullability of `logoMediaId`, and only a 200 response.
- The closest written contract is the endpoint inventory line `docs/ip7/IP7_plan.md:196`: `logoMediaId? uuid | null`, and "logoMediaId must reference an ACTIVE media of kind STORE_LOGO in the same tenant".
- No written API compatibility or deprecation policy exists in the repository: a search for backward-compatibility, breaking-change or API-versioning statements finds only the UUID backward-compatibility note in `docs/spec/MultiStore_Final_Technical_Document_v4.9.md:27`.
- The one client-side requirement that does exist is the app's full-replace rule quoted in 3.2: the app depends on "null clears", and on sending the field every time.

**Pending Decision.** What the compatibility floor must be for external callers of this endpoint, and whether the contract may change shape at all. Nothing in the repository states it.

### 3.4 Should omission preserve the logo, and does explicit null mean removal?

**Pending Decision.** This is hers. The code answers what happens today, not what should happen:

- Today: omission and explicit null both clear the pointer (3.1), and the media record and objects are left in place (2).
- If the contract is "full-state replace" (the current documented reading), omission clearing is correct by definition, and the defect narrows to what the clear does to the media row and the objects.
- If the contract is "partial update", omission must preserve and only an explicit null may clear, which changes behaviour for any caller that relies on omission today.

The two readings differ in what a fix must do, so a fix cannot be designed before this is answered. The app is unaffected either way, because it always sends the field.

### 3.5 Every direct write to `logo_media_id` that bypasses the lifecycle service

**Fact from Code.** There are exactly two production write paths to `store_branding.logo_media_id` in `api/src`:

1. **The bypass:** `PrismaBrandingRepository.upsert` (`api/src/modules/branding/infrastructure/prisma-branding-repository.ts:78-88`), called from `BrandingService.updateBranding` (`branding-service.ts:134-140`). It writes an absolute value with `ON CONFLICT (tenant_id) DO UPDATE ... logo_media_id = EXCLUDED.logo_media_id` (`:82-86`), after no pointer read and under no lock.
2. **The coordinated path:** `PrismaMediaRepository.setLogoPointer` (`api/src/modules/media/infrastructure/prisma-media-repository.ts:141-146`), always preceded by `lockLogoPointer` (`:132-139`) in the same transaction, used only by `MediaService.uploadLogo` (`media-service.ts:402`, `:419`) and `MediaService.removeLogo` (`:456`, `:459`).

No other module, service or migration writes the column (`api/prisma/migrations/20261128120000_ip6_branding_and_contact/migration.sql:16-18` defines it; `api/prisma/schema.prisma:44-56` maps it).

Outside production code, the column is written directly by tests and fixtures: `api/test/rls/merchant-logo-concurrency.rls.spec.ts:184` (`UPDATE store_branding SET logo_media_id = NULL`), `api/test/rls/branding-http.rls.spec.ts:457` (insert), and the app's fake backend `app/test/helpers/fake_logo_backend.dart:27`.

Related, not a write: `MediaRepository.logoPointer` (`api/src/modules/media/domain/media-repository.ts:69-76`, implementation at `prisma-media-repository.ts:118-124`) is the unlocked read the port still exposes. Its own comment says to use it only where the value cannot race a logo mutation, and no production caller uses it (`media-service.ts` uses `lockLogoPointer` in both mutations; the unit test asserts the unlocked read is never taken, `api/test/unit/media-service.spec.ts:615`). It is a remaining unlocked door in the port, not an active path.

### 3.6 Can the same issue occur during a concurrent upload or removal?

**Fact from Code.** The mechanisms are in place for the conclusion:

- The branding path takes no lock and reads no pointer before writing (`prisma-branding-repository.ts:78-88`); `ON CONFLICT ... DO UPDATE` takes the conflicting row's lock, so it can wait behind a lifecycle transaction but then applies its own absolute value.
- The lifecycle path holds the `store_branding` row lock from `lockLogoPointer` to commit (`media-service.ts:402-430`, `:456-465`), and deletes the previous logo row only when the pointer it read under the lock was non-null (`:421-427`).
- The pointer's composite foreign key is `ON DELETE RESTRICT` (`migration.sql:18`), so a pointer to a deleted media row is a database error, and a media row that the pointer references cannot be deleted.
- The branding error filter maps only `BrandingError` codes (`api/src/modules/branding/presentation/branding-error.filter.ts:10-22`); a database error is unmapped and surfaces as a server failure, not as a 4xx.

**Engineering Inference.** Three interleavings follow, all reachable without any code change:

1. **Branding update without `logoMediaId` against an in-flight upload.** `uploadLogo` locks the row, inserts the new `STORE_LOGO` row, moves the pointer and commits (201). The branding upsert, which started before that commit, waits on the same row and then writes `logo_media_id = NULL`. Result: the pointer is null over a committed 201 upload, the new media row stays `ACTIVE` with nothing pointing at it, its three storage objects stay with no active reference, and the public logo read answers 404 (`branding-service.ts:98-115`). Both requests report success. This is the M7-R-02 outcome reached through the legacy door.
2. **Branding update first, upload second.** The upload's `lockLogoPointer` reads null, so the previous-row deletion at `media-service.ts:421-427` is skipped, and any logo row that was `ACTIVE` before the clear stays `ACTIVE` and unreferenced. The bypass therefore also makes the lifecycle path blind to the orphan it created.
3. **Branding update naming a logo that a removal is deleting.** The branding validation reads the media row as `ACTIVE` (`branding-service.ts:127-133`), the removal then clears the pointer and deletes that row, and the branding upsert writes the pointer to the deleted row: a foreign-key violation at commit, surfaced as a server failure. In the reverse order, the branding upsert commits the pointer first and the removal's `deleteById` then hits `ON DELETE RESTRICT`, so `DELETE /branding/logo` fails instead of answering 204 and its pointer clear rolls back with it.

Two single-request cases need no concurrency at all: a branding update that sets a different `logoMediaId` leaves the previous logo row `ACTIVE` with its objects in place and no `ORPHANED` bookkeeping (contrast `media-service.ts:421-427`, `:441`), and two branding updates racing each other do the same to whichever logo loses.

**Not Run.** No reproduction was executed. This environment has no PostgreSQL server (only client binaries), so the race could not be run against a real database here. The milestone that fixed M7-R-01/R-02 reproduced its races on local PostgreSQL 17.5 with the `api/test/rls` project (`docs/backend/BACKEND_MEDIA_LIFECYCLE_INTEGRITY.md:184`); the same harness is the way to confirm these three interleavings, and that confirmation belongs to the authorized fix, not to this record.

## 4. What this record does not do

- No code, schema, migration or test change. The only repository change is documentation: this file and the `DI-2` row in `docs/DEFERRED_ISSUES.md`.
- No fix, no branch for a fix, no remediation design.
- The merged milestone (`3cb839c`, PR #8) and its documents are untouched, including the M7 risk register in `docs/ip7/IP7_M7_closure.md` and the M7 debt status table in `docs/backend/BACKEND_MEDIA_LIFECYCLE_INTEGRITY.md:216-225`.
- No gate, risk or deferred status changes: G-12, G-16, G-21 stay OPEN, STM-22 stays VERIFIED with local evidence only, DI-1 stays DEFERRED.

## 5. Open questions for her

1. Is `PATCH /t/:tenantCode/merchant/branding` a full-state replace, where omission of `logoMediaId` legitimately clears the logo, or a partial update, where omission must preserve it and only an explicit null may clear? (Section 3.4.)
2. What is the compatibility floor for external callers of this endpoint, given that the OpenAPI document does not describe the field at all today? (Section 3.3.)
3. Does remediation include the unlocked `logoPointer` read still exposed on the media repository port? (Section 3.5.)

Final state: OPEN — DOCUMENTED — PENDING SEPARATE REMEDIATION AUTHORIZATION.

## 6. Remediation (7 Dec 2026) — recorded after this investigation

This record is kept as the original finding and is not rewritten. The remediation it asked for
is implemented on `wip/di2-branding-logo-lifecycle`, based on `main` at `3cb839c`:

- The three states are now distinct: an omitted `logoMediaId` preserves the logo, an explicit
  `null` removes it through the merchant logo lifecycle, and a uuid is assigned only after the
  lifecycle validates it as an `ACTIVE` `STORE_LOGO` of this tenant under the pointer row lock.
- `PrismaBrandingRepository.upsert` no longer accepts or writes `logo_media_id`, so the bypass
  described in section 2 and 3.5 is closed.
- The unlocked `MediaRepository.logoPointer` read named in 3.5 is removed from the port.
- The three interleavings in 3.6 are covered by `api/test/rls/branding-logo-concurrency.rls.spec.ts`
  (two independent clients, held row lock, storage double) and the semantics by
  `api/test/rls/branding-http.rls.spec.ts`. Both run in the `rls` jest project, which Backend CI
  executes against its PostgreSQL service; the CI evidence is recorded in the remediation document.

Design, evidence and remaining limitations: `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md`.
