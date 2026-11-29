# IP-6 Backend Mini-Batch — Evidence File

Date: 2026-11-29. Scope: Steps 1–3 of the IP-6 Backend Mini-Batch (STM-22 validators, D1
Branding + J7 Contact Details, J4/STM-03 Favorites) plus the follow-up linter and
documentation task. Everything here ran **locally only**; nothing was staged, committed,
or pushed. HEAD remained `85033ece23edc15d46a4613d891e22ee4904ccd3` throughout.

Authorization: Hany's Telegram messages 32168586 / 32168591 / 32168596 (2026-11-28,
Steps 1–3) and 34156253 / 34156257 / 34156264 (2026-11-29, linter fix + docs).
Verbatim copies: /downloads/IP4_approval_verbatim-caf7af70.md (sandbox-local).

## 1. STM-22 status

**VERIFIED — local test evidence accepted** (approved by Hany, message 34156253 §4).

Prior state: NOT VERIFIED in `docs/evidence/ip5/IP5_acceptance_evidence.md` (no IP-5
test referenced STM-22, XSS, or URL-scheme rejection). The IP-5 file keeps that record;
this file supersedes the status only.

### Scope of verification — exactly what the 19 tests cover

- **Inert storage of script payloads**: a `<script>alert(1)</script>` branding
  display_name is stored verbatim in the database and returned as JSON (never HTML),
  verified in the stored row and in the public response.
- **URL-scheme rejection**: branding/contact/favorites inputs contain no URL-accepting
  field, so `javascript:` and other URL schemes are rejected per-field — 5 URL-shaped
  payloads in contact channels → 400; a `javascript:`-shaped logo media id → 400.
- **Per-field validators**: `src/common/validation/field-policies.ts`
  (assertUuidValue, assertPlainText, assertHexColor, assertPhoneNumber,
  assertEmailAddress, assertContactDetails; FieldValidationError).

Tests (all executed, none inferred):

| Suite | File | Count | Result |
|---|---|---|---|
| Unit | `test/unit/field-policies.spec.ts` | 13 | PASS 13/13 |
| API/RLS | `test/rls/stm22.rls.spec.ts` | 6 | PASS 6/6 |

Command (both suites, local PostgreSQL 16 on 127.0.0.1:54400):

```
npx -y node@24 --experimental-vm-modules node_modules/jest/bin/jest.js \
  --selectProjects unit rls --runInBand --forceExit
```

Full-suite result on the final tree: **468/468 passed** (398 baseline + 70 new), zero
regressions; coverage: lines 99.13%, statements 95.07%, functions 94.56%, branches 89.29%.

### Boundaries of this acceptance (explicitly NOT covered)

- This acceptance does **not** close G-16; catalog risks and anything outside the 19
  tests still need their own review. G-12, G-16, G-21 remain **OPEN**. DI-1 remains
  **DEFERRED**.
- No browser/DOM rendering test was run; inert storage and JSON-only output were
  verified at the API and database level, not by executing a client.
- Local test evidence only: no CI run covered these tests (nothing was pushed, per
  the authorization boundary).

## 2. STORE_LOGO upload — deferred to IP-7 (approved D8 follow-up, message 34156253 §3)

- Logo **serving** is in IP-6 scope and is implemented and tested:
  `GET /t/:tenantCode/branding/logo` (bytes via the backend only, no Drive IDs/URLs,
  no silent fallback, SUSPENDED → 404).
- Logo **upload** is deferred: the current media upload route
  (`POST /t/:tenantCode/merchant/products/:productId/media`) requires a product and
  creates PRODUCT_IMAGE rows, and the DB CHECK
  `(kind='PRODUCT_IMAGE') = (product_id IS NOT NULL)` forbids a logo under it. No new
  upload endpoint was built; no CHECK constraint, schema, or media flow was changed.

### IP-7 architectural note (documentation of a future decision only — NOT authorization)

The preliminarily approved direction for IP-7 (Merchant Application / Dashboard) is a
dedicated route such as:

```
POST /t/:tenantCode/merchant/branding/logo
```

reusing the existing media processing pipeline (sharp, StorageProvider), creating a
Media Asset of kind STORE_LOGO with tenant ownership enforced. This paragraph records a
direction only; implementing it requires a separate explicit authorization.

## 3. STM-20 linter decision record (option A — approved, with an open spec-text conflict)

- Hany approved option A (message 34156253 §2): the `uuid-pk` lint accepts any column
  that is actually a UUID PRIMARY KEY, instead of requiring the literal name `id`.
  Constraints honored: no surrogate `id` added to store_branding; no table-specific
  exception; no suppression; UUID-PK requirement preserved; DB UUID defaults still
  forbidden (`no-id-default` intact); no other STM-20 rule weakened.
- Implementation: `api/scripts/migration-lints.ts` — the rule now verifies that the
  table has at least one uuid-typed PRIMARY KEY column (inline or single-column
  table-level constraint); a column named `id`, when present, must still be uuid with
  no database-side default. Tests: `test/unit/migration-lints.spec.ts` (12/12 PASS).
- `npm run lint:migrations` after the fix: **5 sql files, 122 source files, 0 violations**.
- **Open conflict surfaced during execution (presented back to Hany, awaiting ruling):**
  spec §5.6 (line 373: "Every table has a primary key column named `id` of type UUID";
  line 404: the Prisma schema lint requires a field named `id`) explicitly requires the
  name `id`, while the STM-20 test-row text (line 1129) says only "every table has a
  UUID PK". The STM-20 row and the approved D1/option-A agree; §5.6's wording does not.
  No spec text was changed (out of scope). The linter change is local, uncommitted, and
  provisional pending Hany's ruling on §5.6.

## 4. Security gate states (unchanged by this file)

| Gate | State |
|---|---|
| G-12 | OPEN |
| G-16 | OPEN |
| G-21 | OPEN |
| STM-22 | VERIFIED — local test evidence accepted (scope in §1) |
| DI-1 | DEFERRED |
