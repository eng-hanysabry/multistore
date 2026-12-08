# Backend — DI-2 Remediation: Merchant Branding Logo Lifecycle Protection

| Field | Value |
|---|---|
| Canonical debt ID | **DI-2** |
| Alias | BL-R-01 (reference only, never a separate entry) |
| Title | Legacy Branding Update Bypasses Merchant Logo Lifecycle Protection |
| Base | `main` at `3cb839cfe38d0763a92e10e61437ad691c9ae4ba` (media lifecycle merge; M8 `eeb0a9f` in its history) |
| Branch | `wip/di2-branding-logo-lifecycle` |
| Authorization | Implementation, tests, documentation, local commits, one Draft PR. No merge, no Ready conversion, no production, no live Supabase, no Flutter. |
| Status at time of writing | Design (Stage 2). Implementation, test and CI evidence are recorded in section 13 once they exist. |

Evidence tags, as elsewhere in `docs/`:

- **Fact from Code**: read from the source at the base commit.
- **Engineering Inference**: a conclusion drawn from the code, not observed in a run.
- **Not Run**: no execution evidence exists for the item.

---

## 1. Current branding PATCH flow (Fact from Code)

`PATCH /t/:tenantCode/merchant/branding` → `MerchantBrandingController.updateBranding`
(`api/src/modules/branding/presentation/merchant-branding.controller.ts:46-49`) →
`BrandingService.updateBranding` (`api/src/modules/branding/application/branding-service.ts:124-145`)
→ `BrandingRepository.upsert` (`api/src/modules/branding/infrastructure/prisma-branding-repository.ts:78-88`).

1. The global guard chain owns authentication, the MERCHANT role, URL tenant resolution and
   the membership re-check. No tenant value can arrive in the body.
2. The global `ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true })`
   validates the DTO and rejects unknown fields.
3. `assertBrandingInput` applies the per-field policies (plain text display name, `#RRGGBB`
   colors, UUID logo id) and throws `BrandingError('VALIDATION')` on a policy failure.
4. When `logoMediaId` is truthy, the service reads the media row through the branding
   repository and requires `kind = STORE_LOGO` and `status = ACTIVE`.
5. `upsert` writes `display_name`, `primary_color`, `secondary_color` **and**
   `logo_media_id` in one `INSERT ... ON CONFLICT (tenant_id) DO UPDATE`.

### 1.1 The defect

- `@IsOptional()` skips validation for both `undefined` and `null`, so the DTO passes both
  states through unchanged; the two states are still distinguishable at that point.
- The service then collapses them: `logoMediaId: input.logoMediaId ?? null`
  (`branding-service.ts:139`). An omitted field and an explicit `null` become the same
  instruction.
- `upsert` writes `logo_media_id = EXCLUDED.logo_media_id` (`:86`) with no pointer read and
  no lock, so it bypasses the coordination added for upload and removal
  (`MediaService.uploadLogo` / `removeLogo`, `media-service.ts:386-468`, which take
  `lockLogoPointer` → `SELECT ... FOR UPDATE` in the same transaction,
  `prisma-media-repository.ts:132-146`).
- The previous `STORE_LOGO` row and its storage objects are left behind: the pointer moves
  but nothing deletes the row, records `ORPHANED`, or deletes the objects.

## 2. Corrected DTO and service semantics

The request pipeline keeps three distinct states end to end:

| Request state | DTO value | Service decision | Branding row | Media row | Storage |
|---|---|---|---|---|---|
| Field omitted | `undefined` | preserve | other fields updated, `logo_media_id` untouched | untouched | untouched |
| `"logoMediaId": null` | `null` | remove | other fields updated, pointer cleared | current `STORE_LOGO` row deleted in the same transaction | current logo's objects deleted after commit (`ORPHANED` row if a delete fails) |
| `"logoMediaId": "<uuid>"` | string | assign | other fields updated, pointer set to the id | previous `STORE_LOGO` row deleted in the same transaction | previous logo's objects deleted after commit |
| `"logoMediaId": "<not a uuid>"` | string | reject | nothing written (transaction rolls back) | untouched | untouched |
| Valid UUID, not assignable (unknown, other tenant, wrong kind, not `ACTIVE`) | string | reject | nothing written | untouched | untouched |
| UUID already current | string | assign, no-op | other fields updated, pointer unchanged | current row kept | untouched |

`resolveLogoUpdate` in `api/src/modules/branding/domain/branding-rules.ts` is the single
place that maps the DTO value to one of the three states. No `??` fallback remains on the
logo field.

The DTO class keeps `@IsOptional() @IsString()` (so the accepted wire shape is unchanged)
and gains an `@ApiPropertyOptional` description; the three-state decision is made in the
service, not by the validator, because `@IsOptional()` cannot express "absent" versus
"explicitly null". A DTO-level test pins that both states survive the validation and
transformation pipeline unchanged.

## 3. Logo ID validation and ownership (Workstream B)

Validation happens **inside the transaction, after the pointer row lock**, so the answer
cannot go stale before the write:

1. Shape: `assertLogoMediaId` rejects anything that is not a UUID before a transaction is
   opened (`BrandingError('VALIDATION')`, no database round-trip).
2. Existence, kind, state, ownership: the lifecycle operation reads the media row through
   the media repository under the merchant's RLS context. `media_assets` merchant policies
   make another tenant's row invisible, so a cross-tenant id is indistinguishable from an
   unknown id.
3. The row must be `kind = STORE_LOGO` and `status = ACTIVE`.
4. The caller's authority is unchanged: the guard chain already resolved the tenant from
   the URL and re-checked membership; the pointer write itself is scoped by RLS plus the
   composite foreign key `(tenant_id, logo_media_id)`.

Every rejection is `BrandingError('VALIDATION')` → HTTP 400, exactly as today, so no new
public error semantics and no new information about other tenants' media are introduced.
The rejection happens inside the transaction that also writes the branding fields, so an
invalid id leaves **no** partially updated branding record.

## 4. Shared lifecycle integration (Workstream C)

`MediaService` stays the only owner of logo mutations. It gains three public operations
that the branding module calls, implemented with the same primitives the upload and
removal paths already use:

| Operation | Contract |
|---|---|
| `assignLogoWithinTransaction(tx, mediaId)` | caller's transaction: lock the pointer, validate the target, set the pointer, delete the previous `STORE_LOGO` row, return the previous row's storage keys (empty when the id is already current) |
| `removeLogoWithinTransaction(tx)` | caller's transaction: lock the pointer, clear it, delete the current `STORE_LOGO` row, return its storage keys |
| `deleteLogoObjects(scope, keys)` | after the caller commits: delete the objects, record an `ORPHANED` row when a delete fails (unchanged DI-1 behaviour) |

`uploadLogo` and `removeLogo` are refactored onto the same internal pointer-swap helper, so
there is one implementation of "move the pointer and delete what it used to name".

The merchant scope is not a parameter of the two in-transaction operations: they run inside the
caller's transaction, which already carries the merchant RLS context, so `tenantId` and `userId`
come from that context (`api/src/modules/media/application/media-service.ts:476` and `:487`).
Only `deleteLogoObjects` takes the scope explicitly, because it runs after the commit.

The branding module declares only the port it needs
(`api/src/modules/branding/domain/branding-logo-lifecycle.ts`); `MediaService` satisfies it
structurally, the same way the branding module already consumes the media module's storage
provider (5.3: no cross-module domain import). `BrandingModule` imports `MediaModule` and
`MediaModule` exports `MediaService`; the media module never imports branding, so there is
no cycle and no second lifecycle service.

`PrismaBrandingRepository.upsert` keeps handling the non-logo branding fields and no longer
accepts or writes `logo_media_id`. Its port signature drops the field, so a future caller
cannot reintroduce the bypass by accident.

## 5. Repository write ownership (Workstream D)

| Writer | Column | Coordination |
|---|---|---|
| `MediaService.uploadLogo` | `logo_media_id` | `lockLogoPointer` in the write transaction |
| `MediaService.removeLogo` | `logo_media_id` | `lockLogoPointer` in the write transaction |
| `MediaService.assignLogoWithinTransaction` (branding PATCH) | `logo_media_id` | `lockLogoPointer` in the branding transaction |
| `MediaService.removeLogoWithinTransaction` (branding PATCH) | `logo_media_id` | `lockLogoPointer` in the branding transaction |
| `PrismaBrandingRepository.upsert` | **not** `logo_media_id` | n/a: the column is out of its signature and its SQL |

The unlocked `MediaRepository.logoPointer` read had no production caller and was the one
remaining unlocked door into the pointer; it is removed from the port and the Prisma
implementation. `lockLogoPointer` is the only pointer read left on the media port.

## 6. Protected pointer reads

| Read | Kind | Protection |
|---|---|---|
| `BrandingService.serveLogo` (public logo bytes) | pure read | none added; the RLS policy and the `kind`/`status` re-check decide the answer |
| `BrandingService.getStoreProfile` | pure read | none added |
| `BrandingService.getMerchantBranding` | pure read | none added |
| `MediaService.uploadLogo` pointer read | read-before-replace | `SELECT ... FOR UPDATE` (existing) |
| `MediaService.removeLogo` pointer read | read-before-delete | `SELECT ... FOR UPDATE` (existing) |
| branding PATCH assign | read-before-replace | `SELECT ... FOR UPDATE` (new, through the lifecycle operation) |
| branding PATCH remove | read-before-delete | `SELECT ... FOR UPDATE` (new, through the lifecycle operation) |
| branding PATCH omit | no pointer read at all | the pointer column is not written |

Pure reads keep no lock: they cannot change state, and locking them would serialize public
store-profile traffic against merchant logo writes for no invariant.

## 7. Concurrency behaviour

Serialization point: the `store_branding` row for the tenant. Every logo mutation takes
that row's lock (`SELECT ... FOR UPDATE`, or the row lock its own `UPDATE`/`INSERT ... ON
CONFLICT` already holds) and keeps it until commit. The branding PATCH writes the branding
fields first (its own row lock) and then takes the pointer through the lifecycle operation,
so both statements are in one transaction on the same row.

Selected conflict policy: **each committed operation sees the state the previous committed
operation left behind, so the final state always corresponds to a valid sequential
execution of the same requests** (upload and removal already behave this way; this change
extends the same rule to the branding PATCH). No first-write-wins or last-write-wins rule is
imposed on unrelated branding fields: they are a full-state replace, as documented, and the
row lock serializes concurrent PATCHes exactly as the database already serialized them.

Consequences:

- A branding PATCH that omits the field cannot overwrite or clear a concurrent upload: it
  never writes the column.
- A branding PATCH that removes the logo serializes with an upload/removal and applies its
  clear to the state the other operation committed, then deletes the row it cleared, so no
  row or object is left unreferenced.
- Two branding PATCHes assigning different ids serialize; the second deletes the first's
  row and objects after commit, so exactly one `ACTIVE` logo row and one pointer remain.

## 8. Failure and transaction boundaries

- The pointer read, the media validation, the branding-field write, the pointer write and
  the previous-row delete are one database transaction. No storage call happens inside it.
- Storage deletion of the replaced logo happens **after** the commit; a failed delete is
  recorded as an `ORPHANED` row (DI-1: no automated cleanup, unchanged) and the request
  still succeeds, exactly as `uploadLogo` already behaves.
- A database failure inside the transaction rolls the branding fields and the pointer back
  together; nothing is deleted from storage because the deletion is post-commit.
- A rejected logo id rolls the whole transaction back, so the branding fields are not
  partially applied.
- Object storage and PostgreSQL are not atomic and this design does not claim otherwise;
  it uses the existing compensation and `ORPHANED` bookkeeping.

## 9. API compatibility and OpenAPI

- Route, method, authentication, authorization, unrelated request fields, response shape
  and status codes are unchanged.
- `logoMediaId` becomes documented in the generated contract as optional and nullable, with
  the three input meanings and an example. Today `UpdateBrandingDto` is an empty schema in
  `contracts/openapi.json`, so the field is added without changing any other schema.
- **This is a behavioural correction, not full backward compatibility.** A caller that
  relied on omitting the field to clear the logo now gets the logo preserved and must send
  `null` to remove it. Known in-repository caller: the Flutter merchant app always sends
  the field (`app/lib/features/merchant_branding/data/merchant_branding_dtos.dart`), so it
  is unaffected. External callers cannot be enumerated from this repository and remain an
  explicit risk.
- No API versioning is introduced: the caller assessment found no concrete requirement that
  cannot be met by the documented `null` instruction.

## 10. Test strategy and evidence categories

| Category | What it proves | Where |
|---|---|---|
| Unit (no database) | three-state decision, validation order, lifecycle call shape, post-commit cleanup, DTO state preservation | `api/test/unit/branding-service.spec.ts`, `api/test/unit/branding-dto.spec.ts` |
| Mock-based integration | branding service over the real media service with fake repositories | unit project, same files |
| Real PostgreSQL integration | branding PATCH semantics and final pointer/row/object state against real PostgreSQL with RLS on | `api/test/rls/branding-http.rls.spec.ts` (HTTP) |
| Real PostgreSQL concurrency | the three DI-2 interleavings with two independent clients, deterministic synchronisation, final database and storage assertions | `api/test/rls/branding-logo-concurrency.rls.spec.ts` |
| CI PostgreSQL evidence | the rls project executed by the Backend workflow against its PostgreSQL service | recorded from the run on the final head |

Local environment limit (**Not Run**): this machine has PostgreSQL client binaries only, no
server, so no local PostgreSQL evidence is claimed for the concurrency scenarios. The three
interleavings stay **static findings until the CI PostgreSQL run executes them**; they are
not described as reproduced before that run exists.

CI: `.github/workflows/api.yml` runs on `pull_request`, provides a `postgres:16` service with
a readiness check, and runs `npm run test:all`, which includes the `rls` jest project. The
new suite therefore executes there with no workflow change. The workflow is not modified
unless the run shows the tests cannot execute.

## 11. Migration and dependencies

None. The fix uses the existing `store_branding` row, its existing row lock and the existing
composite foreign key. No schema change, no backfill, no new dependency.

## 12. Rollback

Revert the branch: no schema or data change is involved. A reverted deployment returns to
"omission clears the pointer" and the previous media row and objects stay behind, which is
the pre-DI-2 behaviour, not a new inconsistency.

## 13. Evidence

### 13.1 Environment

| Item | Value |
|---|---|
| Node.js (local) | 24.23.0 (the repository's engines floor). The image default Node 22 cannot load `@nestjs/*` under jest; that is a pre-existing environment limit, not a code failure. |
| PostgreSQL (local) | **None.** This machine has PostgreSQL 14 client binaries only (no `postgres`, `initdb` or `pg_ctl`), so no local PostgreSQL evidence exists for the concurrency scenarios. |
| Storage (local) | in-memory controllable double for the service-level tests; the real shared in-memory double for the HTTP suite. |

### 13.2 Local checks (all on the branch head)

| Command | Result |
|---|---|
| `npm run format:check` | exit 0 |
| `npm run lint` | exit 0 |
| `npm run typecheck` | exit 0 |
| `npm run build` | exit 0 |
| `npm run lint:migrations` | exit 0 |
| `npm run contract:check` | exit 0 (after regenerating `contracts/openapi.json`) |
| `npm test` (jest project `unit`) | 28 suites, 316 tests, all passing |
| `npm run test:all` | **Not run locally**: it includes the `rls` project, which needs a PostgreSQL server this machine does not have. |

### 13.3 Evidence categories actually achieved

| Category | Status |
|---|---|
| Unit (three-state decision, rejected ids, same-id no-op, post-commit cleanup, DTO state preservation) | Executed locally, passing |
| Mock-based integration (branding service over the lifecycle port, fake repositories) | Executed locally, passing |
| Static analysis (no direct `logo_media_id` write outside the lifecycle; the unlocked pointer read is gone) | Executed: `grep` over `api/src` plus the type signatures that make the write impossible |
| Real PostgreSQL integration (branding PATCH semantics, final pointer/row/object state) | **Not run locally.** Runs in Backend CI (`rls` project, PostgreSQL 16 service). |
| Real PostgreSQL concurrency (the three interleavings) | **Not run locally and not claimed as reproduced.** Runs in Backend CI; the run ID, tested SHA and result are recorded in the Draft PR and in section 13.4 after that run. |
| CI PostgreSQL evidence | Recorded after the Backend workflow runs on the final head (section 13.4). |

### 13.4 Final merge record and CI evidence

This section records the final state of DI-2 after PR #10 was merged. Pre-merge and post-merge CI
results are listed separately and are never presented as runs on the same commit.

#### 13.4.1 Merge record

| Item | Value |
|---|---|
| Pull request | `#10` — `wip/di2-branding-logo-lifecycle` → `main` |
| Final reviewed head (the head that was merged) | `0ba246d63a8865d97586fbdeffc1f63d52cf50ae` |
| Merge method | **Create a merge commit** (no squash, no rebase, no force push) |
| Merge commit on `main` | `a2fc2132ddfe6d76f2e7836280cebe81efd30ce6` |
| Parents of the merge commit | `3cb839cfe38d0763a92e10e61437ad691c9ae4ba` (`main` before the merge) and `0ba246d63a8865d97586fbdeffc1f63d52cf50ae` |
| Merge commit tree | `75d0eb8bc1bf2abff58fbaed26658300b8f86c9c`, identical to the reviewed head's tree, so the merge adds no content of its own |
| Merged at / by | `2026-12-08T10:44:49Z`, `eng-hanysabry` |
| Result | PR #10 is merged, and `main` points at the merge commit `a2fc213` |

#### 13.4.2 CI before the merge (on the merged head `0ba246d`)

| Workflow | Run ID | SHA | Event | Result |
|---|---|---|---|---|
| `api` (`.github/workflows/api.yml`) | `47866752340` | `0ba246d63a8865d97586fbdeffc1f63d52cf50ae` | `pull_request` | **success** |
| `app` (`.github/workflows/app.yml`) | `47866752016` | `0ba246d63a8865d97586fbdeffc1f63d52cf50ae` | `pull_request` | **success** |

These two runs belong to the head that was merged. They are not runs on the merge commit.

The `api` workflow ran its full step sequence against its `postgres:16` service (health-checked
with `pg_isready`): `npm ci`, `format:check`, `lint`, `typecheck`, `build`, `lint:migrations`,
`contract:check`, then the step `Unit, isolation and RLS tests with coverage gate`
(`npm run test:all`).

#### 13.4.3 CI after the merge (on the merge commit `a2fc213`)

| Workflow | Run ID | SHA | Event | Result |
|---|---|---|---|---|
| `api` | `48042852817` | `a2fc2132ddfe6d76f2e7836280cebe81efd30ce6` | `push` to `main` | **success** |
| `app` | `48042852735` | `a2fc2132ddfe6d76f2e7836280cebe81efd30ce6` | `push` to `main` | **success** |

No other workflow ran on `a2fc213`; these are the only two runs on that commit.

#### 13.4.4 Status retained as NOT VERIFIED

The items below stay **NOT VERIFIED**. CI success in general is not evidence for any of them.

| Item | Status | Why |
|---|---|---|
| Independent full-suite rerun — 49 suites / 623 tests | **NOT VERIFIED** | No complete independent evidence confirms that this suite was re-run against the final revision; the detailed CI logs are access-restricted and the attempt to read them returned HTTP 403. |
| Individual test-level verification — `branding-http.rls.spec.ts` | **NOT VERIFIED** | No record proves that each of the two tests passed separately on the final HEAD. CI did not run Jest with `--verbose` and produced no per-test log. |
| Local reproduction — PostgreSQL 16 + Node 24 | **NOT VERIFIED** | No independent local rerun exists. CI passing on PostgreSQL 16 does not by itself prove that a local rerun took place. |

What can be recorded is the CI step that runs the unit, isolation and RLS tests, and its success
at job level. That is not a per-test record and is not presented as one.

#### 13.4.5 Debt and gate identifiers (unchanged)

- **DI-2** remains the single primary identifier for this debt.
- **BL-R-01** remains an alias for DI-2, not a separate debt and not a duplicate record.
- **DI-1** remains separate and deferred.
- **D7** is unchanged.
- Gates keep their current state: **G-12 OPEN**, **G-16 OPEN**, **G-21 OPEN**,
  **STM-22 VERIFIED — LOCAL EVIDENCE ONLY**.
- No debt or gate is closed, reopened or re-classified by this update.

#### 13.4.6 Earlier heads on this branch (history, not the final record)

Earlier heads carried their own runs. They are recorded here as history:

| Run ID | Workflow | SHA | Result |
|---|---|---|---|
| `47858993641` | `api` | `51c1afc1c9b4f105079752c66bd8ac7440b1edf1` | success |
| `47859477396` | `api` | `bb258f25b8c298284b0a617c6571c6075aef5d30` | success |
| `47859477270` | `app` | `bb258f25b8c298284b0a617c6571c6075aef5d30` | success |
| `47858465895` | `api` | `f9275e6` | failure, test code only |

`51c1afc` is the last commit that changes code or tests. `bb258f2` adds documentation only and
carried its own green `api` and `app` runs: both workflows filter on `api/**`, `contracts/**`,
`app/**` and their own paths, evaluated over the files the pull request changes, so a
documentation-only commit on a branch that also changes code still triggers them.

Run `47858465895` failed on two assertions in test code only: the object-key helper counted the
original key twice, and an existing fixture assumed the seeded logo row survived an explicit
null, which the corrected lifecycle now deletes. Both were corrected in `51c1afc`, and no
production code changed between the two.

The three interleavings therefore executed against a real PostgreSQL 16 service, with two
independent Prisma clients per scenario and the deterministic coordination described in
section 10. That is **CI PostgreSQL concurrency evidence**, not local evidence: this machine has
no PostgreSQL server, and no local PostgreSQL claim is made anywhere in this document.
