# Backend — Merchant Logo Lifecycle Integrity & Idempotency

**Milestone:** M7 backend remediation of `M7-R-01`, `M7-R-02`, `M7-R-06`; investigation of `M7-R-03`.
**Branch:** `wip/backend-media-lifecycle-integrity`, based on `main` at `eeb0a9f6d9fe731497b41bfabf880050a4ce9008` (the M8 merge commit).
**Authorization:** implementation, tests, documentation and one Draft PR. No merge, no production, no live Supabase, no production storage.
**Status:** implemented and verified locally against PostgreSQL 17.5 (see section 16). CI evidence is recorded once the workflow has run on the pushed head.

---

## 1. Scope and objective

The merchant store logo is the only resource in this milestone: the `STORE_LOGO` rows in `media_assets` and the single pointer `store_branding.logo_media_id` that names the current one, per tenant.

Objective: make the logo lifecycle correct under concurrent uploads, concurrent upload/removal, duplicate requests and failures, without changing the public API.

## 2. Original M7 risk evidence

Source: `docs/ip7/IP7_M7_closure.md`, section "Independent pre-merge review (2026-12-05) and explicit risk acceptance", lines 47-52.

- `M7-R-01` (P2, ACCEPTED — NOT FIXED): `PrismaMediaRepository.logoPointer` reads the pointer without a lock; two concurrent uploads can leave an ACTIVE logo row nothing points to and leak its storage objects.
- `M7-R-02` (P2, ACCEPTED — NOT FIXED): a remove racing an upload can null the pointer over a committed 201 upload from its stale read.
- `M7-R-06` (P2, ACCEPTED — NOT FIXED): the idempotency lookup runs after image processing and storage writes, so a replay redoes the storage work and a storage failure during the replay can return 500 `STORAGE_FAILURE` before reaching the stored result.
- `M7-R-03` (P3, deferred note): remove + remove re-deletes storage objects and can leave ORPHANED records.

Reproduction against real PostgreSQL is recorded in section 9 and in the test suite; each risk was reproduced before the fix, not inferred from the review text alone.

## 3. Endpoints and resources

| Item | Value |
|---|---|
| Upload / replace | `POST /t/:tenantCode/merchant/branding/logo` (`MerchantLogoController.upload`) |
| Remove | `DELETE /t/:tenantCode/merchant/branding/logo` (`MerchantLogoController.remove`) |
| Public read (unchanged) | `GET /t/:tenantCode/branding/logo` (`PublicBrandingController`) |
| Service | `MediaService.uploadLogo`, `MediaService.removeLogo` |
| Repository | `PrismaMediaRepository.logoPointer`, `lockLogoPointer`, `setLogoPointer`, `insert`, `findById`, `deleteById` |
| Table | `media_assets` (`kind = 'STORE_LOGO'`, `status IN ('UPLOADING','ACTIVE','FAILED','ORPHANED')`) |
| Pointer | `store_branding.logo_media_id` (composite FK `(tenant_id, logo_media_id)`) |
| Idempotency table | `idempotency_keys`, unique `(tenant_id, user_id, action, key)` |
| Storage keys | `media/{tenantId}/{assetId}/{variant}/{generation}` (`variantObjectKey`), three variants per upload |
| Actions | `media.logo.upload`, `media.logo.delete` |

## 4. Explicit exclusions

- Product images (`MediaService.upload`, `replace`, `deleteMedia`) — different logical resource: no shared pointer, separate rows, and no M7 risk was raised against them. They share the idempotency helper but are not changed by this milestone.
- Branding fields (`display_name`, colors, contact details) and the public branding read path.
- Other upload endpoints, other file types, the Drive adapter itself.
- `DI-1` (scheduled outbox retry), `D7`, `IP-8`, `IP-9`, Flutter, `flutter-playbook`.

## 5. Existing lifecycle (before the fix)

Upload (`uploadLogo`):

1. Guards: JWT, `MERCHANT` role, URL tenant resolution, membership re-check (global guard chain).
2. Multipart parse, 5 MB cap (multer), `assertNoSmuggledFields`.
3. `processBounded` → sharp: sniffed format, 4000 px cap, three WebP variants (process-local semaphore of 2).
4. `storeVariants`: three `storage.store` calls, objects first; a partial failure compensates what was stored and throws `STORAGE_FAILURE`.
5. `idempotent('media.logo.upload', key, {bytes: sha256(file)}, work)`:
   `runner.run` → one PostgreSQL transaction: `SET LOCAL app.role/app.tenant_id/app.user_id`, idempotency `find`, `work`, idempotency `insert` (`ON CONFLICT DO NOTHING`), commit.
6. `work`: `logoPointer` (plain `SELECT`), `insert` ACTIVE row, `setLogoPointer`, delete the previous row, read back the new row.
7. On any error in step 5: compensate the three new objects (ORPHANED row if a delete fails).
8. If the idempotency insert lost the unique race or replayed: re-read the stored record and compensate this request's objects.
9. After commit: delete the previous logo's objects; a failed delete is kept as an ORPHANED row (no cleanup job: `DI-1` deferred).

Remove (`removeLogo`): same guard chain; `idempotent('media.logo.delete')` → one transaction that reads the pointer, clears it, deletes the named row; after commit, delete that row's objects (ORPHANED on failure).

Idempotency (before): the lookup happened inside the write transaction, i.e. after processing and after the three storage writes.

## 6. Identified race conditions (reproduced, see §9)

- **R-01** — two uploads each read the pointer outside any lock, then both commit: two ACTIVE `STORE_LOGO` rows, the pointer names one, the other is unreferenced and holds three objects. Reproduced 12/12 and 4/4.
- **R-02** — a remove reads the pointer, an upload commits a new row and pointer, then the remove's `UPDATE ... SET logo_media_id = NULL` lands after the upload's commit: pointer null, the committed 201 logo left ACTIVE and unreferenced, public `GET` returns 404 while its objects exist. Reproduced deterministically with a held row lock.
- **R-03** — two removes both read the same pointer and both delete the same three keys: three duplicate provider deletions per pair, both requests 204.
- **R-06** — a retry with the same key and bytes re-runs sharp and the three storage writes, then replays; if storage fails during the retry the client gets 500 `STORAGE_FAILURE` for an operation that already succeeded.

## 7. Invariants

1. A committed pointer never names a row whose objects were not stored (objects before metadata, unchanged).
2. A failed replacement keeps the previous logo and its objects.
3. Two concurrent uploads end in exactly one ACTIVE `STORE_LOGO` row, the pointer naming it, and only that row's three objects in storage.
4. A removal never deletes an object the current pointer references.
5. A stale removal cannot clear a newer pointer, and a stale upload cannot overwrite a newer committed state.
6. Same key + same bytes never repeats storage side effects and replays the original response.
7. Same key + different bytes is a 409 `IDEMPOTENCY_CONFLICT` with no side effects.
8. A replay is scoped to tenant + user + action + key and never crosses tenants (RLS on `idempotency_keys`, `media_assets`, `store_branding`).
9. Partial failures have a defined outcome: compensated objects, ORPHANED row when a delete fails, no pointer change.
10. An operation that loses a race still reports what its own committed effect was (204 for a removal that ran before an upload; 201 for the upload that committed last).
11. Cleanup never deletes an object referenced by the current pointer.
12. The final state equals some valid sequential order of the same requests.

Enforcement: 1, 3, 4, 5 by the row lock plus transaction ordering (§10); 2, 9, 11 by object-before-metadata ordering, compensation and ORPHANED rows; 6, 7, 8 by the unique idempotency index, the fingerprint and RLS; 10, 12 by the lock's linearization point. All twelve are asserted by the PostgreSQL concurrency suite.

## 8. Selected design

### 8.1 Concurrency control: one row lock per tenant logo

`MediaRepository.lockLogoPointer(tx)` reads `store_branding.logo_media_id` with `SELECT ... FOR UPDATE`, inside the same transaction that mutates the pointer. Both `uploadLogo` and `removeLogo` take it as their first statement, before reading the pointer.

- The lock is the **linearization point**: concurrent logo mutations of one tenant serialize here, in lock-acquisition order. Each one reads the pointer the previous committed operation left behind, so no operation can act on a stale pointer.
- It is database-backed, so it holds across application instances (no process-local mutex).
- It is held only for the transaction's own statements. Image processing and every storage call happen **outside** it, so no transaction is open across a slow network operation.
- RLS still applies to the locked read: a session can only lock its own tenant's row.
- `store_branding` already exists one-row-per-tenant, so this needs no schema change and no migration.
- `SELECT ... FOR UPDATE` was chosen over an advisory lock (no extra key namespace to keep correct), over optimistic versioning (no version column, and a retry loop would be new API surface), and over an operation table (a new state machine for a two-operation resource).

Deadlock freedom: both paths take the same single lock first and only then touch `media_assets`, so there is no lock-order inversion.

### 8.2 Idempotency: fast replay, authoritative claim in the write transaction

1. After the guard chain and the cheap request checks, `replayOf()` runs a short read transaction: if a record exists for `(tenant, user, action, key)` the request is answered from it (or 409 on a fingerprint mismatch) **before** processing and before any storage write.
2. The authoritative claim remains the `INSERT ... ON CONFLICT (tenant_id, user_id, action, key) DO NOTHING` inside the mutation transaction, so two concurrent duplicates cannot both execute the side effects: the loser's insert conflicts, the transaction rolls back, and the loser replays the committed result and compensates its own objects.
3. No reservation state column is added. `idempotency_keys` is INSERT-only for the application role (no UPDATE policy or grant), so a two-phase "in-progress then finalize" record would require a new grant and a new policy — more security surface than the defect justifies.

Identity: tenant + authenticated user + action + client key (the existing unique index). Fingerprint: `sha256("action\n" + JSON.stringify(payload))`, where the logo payload is `{ bytes: sha256(fileBytes) }` — content, never the filename or size alone, and never raw bytes.

Ordering, final: guards → multipart/size checks → replay pre-check → sharp → storage → transaction (lock, authoritative lookup, mutate, insert record) → commit → post-commit deletion of the previous logo's objects.

### 8.3 Database and storage consistency boundary

PostgreSQL and object storage do not share a transaction, and this design does not claim they do. The guarantee is directional and enforced by ordering:

- Objects are written **before** the row that references them, so a committed pointer never names missing bytes.
- The pointer is switched **inside** the transaction that also deletes the previous row, so a crash before commit leaves the old logo intact and the new objects unreferenced (compensated in-process; if the process dies, the objects are an orphan set with no row — the pre-existing `DI-1` limitation, unchanged and documented).
- The previous logo's objects are deleted **after** commit, and only for the row the transaction actually replaced; a failed delete is preserved as an ORPHANED row.
- A removal clears the pointer and deletes the row in one transaction, then deletes that row's objects.

### 8.4 Conflict policy

Lock-acquisition order defines the sequential equivalent; the public contract is unchanged:

- upload + upload → the later lock holder's logo is current; the earlier one is replaced exactly as a sequential replace would replace it (one ACTIVE row, its three objects, the replaced row's objects deleted).
- upload + remove, remove first → final state is "no logo" only if the removal is the later operation; otherwise the upload's logo is current.
- remove + remove → the first clears it; the second finds no pointer, returns 204 and performs no storage deletion.

No API change: same paths, bodies, status codes, error codes and `logoUrl` shape.

## 9. Reproduction evidence (before the fix)

Local PostgreSQL 17.5, two independent Prisma clients, deterministic coordination. Full commands and output are recorded in Stage 8.

| Risk | Interleaving | Result before the fix |
|---|---|---|
| R-01 | two concurrent `uploadLogo`, storage barrier | 12/12 runs: `rows=2`, pointer set, 6 objects stored |
| R-02 | held `store_branding` row lock; upload commits, then the stale remove's UPDATE | `activeRows=1`, `pointer=null`, orphaned ACTIVE row |
| R-03 | two concurrent `removeLogo` | 6/6 runs: 6 delete calls, 3 duplicate deletions, both 204 |
| R-06 | replay with the same key and bytes while storage fails | `STORAGE_FAILURE` instead of 201, one store attempt on the replay |

## 10. Transaction boundaries and locking

| Operation | Transaction | Lock | Storage inside the transaction? |
|---|---|---|---|
| Logo upload | one `runner.run` | `store_branding` row, `FOR UPDATE`, first statement | No |
| Logo remove | one `runner.run` | same | No (deletion happens after commit) |
| Idempotency pre-check | one short read transaction | none | No |

## 11. Failure handling and recovery

| Failure | Behavior |
|---|---|
| Before storage (validation, processing) | nothing stored, nothing written, safe error code |
| Storage write fails mid-set | stored objects compensated, ORPHANED rows for any that cannot be deleted, `STORAGE_FAILURE` |
| Storage ok, database fails | new objects compensated, previous logo and pointer untouched |
| Idempotency insert loses the race | transaction rolls back, committed result replayed, own objects compensated |
| Storage delete fails after commit | ORPHANED row with the key; pointer/row state is already consistent |
| Process dies after storage, before commit | objects unreferenced with no row: pre-existing `DI-1` limitation, unchanged |
| Client times out after commit, retries | replay pre-check returns the stored 201 without side effects |
| Retry while the original is still running | the retry does its own processing, then loses the unique insert, replays and compensates |

## 12. Tenant isolation

Unchanged and unweakened: the guard chain resolves the tenant from the URL and re-checks membership; every statement runs under `SET LOCAL app.tenant_id` with RLS and FORCE RLS; the idempotency record is keyed by the session's tenant and user; the lock can only reach the session's own `store_branding` row; object keys embed the tenant id and are server-generated. No grant, policy or guard is modified by this milestone.

## 13. Migration

None. The fix uses an existing row and an existing index; `FOR UPDATE` needs only the `SELECT` privilege already granted.

## 14. PostgreSQL test strategy

New suite `api/test/rls/merchant-logo-concurrency.rls.spec.ts` (jest project `rls`, real PostgreSQL, RLS on, roles `multistore_app`/`multistore_admin`/`multistore_owner`):

- Two independent `PrismaClient` instances, each with `connection_limit=1`, driving two `MediaService` instances over the real repository, RLS runner and sharp processor; one shared controllable storage double that records every store/delete and can block or fail on demand.
- Deterministic coordination: a deferred gate in the storage double to hold one request inside its storage phase, and a third connection holding the `store_branding` row lock to queue the two write transactions in a chosen order. No `sleep` is used as the race mechanism.
- Final-state assertions on the pointer, the `STORE_LOGO` rows, the idempotency records, the exact set of stored keys, the store/delete call counts, and the returned status.

## 15. Remaining limitations and rollback

- Local evidence is PostgreSQL 17.5; Backend CI runs PostgreSQL 16. Both are reported separately; neither is production evidence.
- Orphaned objects after a hard process crash are still only recoverable manually (`DI-1` deferred, unchanged).
- Rollback: revert the branch; no schema or data change is involved.

## 16. Validation evidence

### 16.1 Local environment

| Item | Value |
|---|---|
| PostgreSQL | 17.5 (isolated cluster, throwaway data directory, test-only roles from the RLS harness) |
| Node.js | 24.9.0 (the repository's engines floor; the image default Node 22 cannot load @nestjs/core under jest, an environment limitation rather than a code failure) |
| Storage | in-memory controllable double (no provider, no network, no production bucket) |
| Commands | the repository's own scripts: format:check, lint, typecheck, build, lint:migrations, contract:check, test:all |

### 16.2 Results

| Check | Result |
|---|---|
| npm run format:check | exit 0 |
| npm run lint | exit 0 |
| npm run typecheck | exit 0 |
| npm run build | exit 0 |
| npm run lint:migrations | exit 0 |
| npm run contract:check | exit 0 |
| npm run test:all | 47 suites, 582 tests, all passing, coverage above the 80% gate |
| merchant-logo-concurrency.rls.spec.ts | 18 concurrency tests passing on PostgreSQL 17.5 |

The new suite is in the rls jest project, which test:all runs, so Backend CI executes it against its PostgreSQL 16 service. The CI run ID, tested SHA and conclusion are recorded in the Draft PR.

### 16.3 M7 debt status

| Risk | Status | Evidence level |
|---|---|---|
| M7-R-01 | FIXED - LOCAL POSTGRESQL INTEGRATION EVIDENCE | real PostgreSQL 17.5, two independent clients |
| M7-R-02 | FIXED - LOCAL POSTGRESQL INTEGRATION EVIDENCE | real PostgreSQL 17.5, held row lock interleaving |
| M7-R-06 | FIXED - LOCAL POSTGRESQL INTEGRATION EVIDENCE | real PostgreSQL 17.5 plus unit evidence |
| M7-R-03 | FIXED (defect reproduced, then prevented by the same lock) - LOCAL POSTGRESQL INTEGRATION EVIDENCE | duplicate provider deletions gone |

CI-level evidence is not claimed here; production verification is not claimed anywhere in this document.
