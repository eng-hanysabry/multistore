# MultiStore: Gate Evidence Reconciliation (G-16 first)

**Status of this document: PROPOSAL. Evidence documentation only. No gate is closed, no gate status is changed, no evidence is approved, and no reviewer has signed off.**

| Item | Value |
|---|---|
| Date | 2026-12-08 (Cairo, Africa/Cairo, UTC+02:00) |
| Repository | `eng-hanysabry/multistore` |
| Verified baseline | `fade5c690f48bda09c5b82c1e7afc6d530ac99f2` (`origin/main`) |
| Branch carrying this file | `docs/gate-evidence-reconciliation` |
| Delivery | One new file (this file), one branch, one Draft pull request against `main` |
| Pull request number | Not recorded in this file. It is stated in the report that accompanies the Draft pull request, because it cannot exist before this file is committed. |
| Specification referenced | `docs/spec/MultiStore_Final_Technical_Document_v4.9.md` (v4.9) |
| Authorization | Her Telegram messages 79583523, 79583532, 79583536, 79583543, 79583551, 79583557, 79583559, 79583564 (2026-12-08) |
| Change budget used | One new Markdown file under `docs/**`. No existing file was read-modified. |

This document organises evidence that already exists in the repository and in GitHub Actions at the verified baseline. It begins with G-16, then records the partial evidence for G-12, and preserves the existing STM-22 classification. It records what the evidence proves, what it does not prove, and what remains unverified.

---

## 1. Scope, authorization and baseline verification

### 1.1 What was authorized

One new documentation file under `docs/**`, one branch, one Draft pull request targeting `main`, and a final report. The proposed section 23 register entries live inside this file as a clearly labelled, unapplied proposal. The actual specification file was not edited, and no other documentation file was modified.

The principles applied throughout:

1. Evidence documentation is not gate closure.
2. A successful CI job is not automatically proof that every individual test passed.
3. Repository presence, CI execution, local evidence and external verification are kept distinct.
4. Missing evidence is labelled as missing or unverified, never inferred.
5. STM-22 is not upgraded from `VERIFIED — LOCAL EVIDENCE ONLY`.
6. DI-1, G-12, IP-8, IP-9, M9 and D7 were not started or implemented.
7. Conflicting historical documents were recorded with their evidence, not resolved silently.
8. No gate, debt or register status was changed.

### 1.2 Baseline verification

| Item | Observed value | Classification |
|---|---|---|
| Expected baseline | `fade5c690f48bda09c5b82c1e7afc6d530ac99f2` | (given) |
| Actual `refs/heads/main` on the remote | `fade5c690f48bda09c5b82c1e7afc6d530ac99f2` | VERIFIED — REPOSITORY |
| Shape of the baseline commit | merge commit, parents `8811e737efd6e12dfddd6453acd20c618a3006ee` and `cd03947fdc3445e170916925b36c411ba3d9a730` | VERIFIED — REPOSITORY |
| Baseline commit date | 2026-12-08 14:30:36 +0200 | VERIFIED — REPOSITORY |
| Baseline subject | `Merge pull request #12 from eng-hanysabry/ci/required-checks-path-gating` | VERIFIED — REPOSITORY |
| Commits after the baseline on `main` | none | VERIFIED — REPOSITORY |
| Working tree of the inspection clone | clean, detached at the baseline | VERIFIED — REPOSITORY |
| Authorized branch `docs/gate-evidence-reconciliation` on the remote | did not exist at the pre-creation check on 2026-12-08, before this work began. The branch was created afterwards and now carries this file. | VERIFIED — REPOSITORY (pre-creation check) |
| Open pull request from that branch | none at the pre-creation check. Pull request #13 was created from it afterwards and is still Draft. | VERIFIED — REPOSITORY (pre-creation check) |
| Remote branches at the baseline | `main`, `docs/di2-post-merge-record`, `gh-pages`, `wip/backend-legacy-branding-debt`, `wip/backend-media-lifecycle-integrity`, `wip/ip7-m3` … `wip/ip7-m8-integration-regression` (11 plus `HEAD`) | VERIFIED — REPOSITORY |

Every stop condition in her section 14 was checked before any content was written: the baseline matched, the branch name was free, no matching Draft pull request existed, and the inspection checkout was clean and isolated.

The two rows above that read "did not exist" or "none" record the state at that pre-creation check, which is what the stop conditions require. They are not statements about the current state: the branch now exists and pull request #13 is open and Draft.

### 1.3 How the baseline was inspected

A throwaway clone of the public repository was made in an isolated sandbox and checked out at the baseline commit. Nothing in that clone was pushed by that route; the branch and pull request were created through her signed-in GitHub session in the cloud browser, as she required. No credential, token, password or vault entry was requested, read, displayed or stored at any point.

### 1.4 Scope exclusions that were honoured

DI-1 (no dispatch, endpoint access, retry implementation, cron change or secret inspection), G-12 implementation (no Auth throttling, guard, decorator, configuration, test or API change), IP-8 (read-only documentation of the section 19 conflict only), IP-9, M9 (not defined anywhere and not invented), D7 (deferral untouched), DI-2 and PR #9 housekeeping, and any Production, Live Supabase, second project, deployment or live data access.

---

## 2. Evidence hierarchy and granularity (mandatory standalone section)

### 2.1 The evidence hierarchy used

1. Current source code, tests, migrations, configuration and workflow definitions on the verified baseline.
2. Current specification, gate register, evidence register, debt register, milestone plans and closure documents.
3. Git history and merged pull request records.
4. CI runs and check results tied to the exact commit SHA being discussed.
5. Previous investigation reports as supporting context only, never as a replacement for primary evidence.

### 2.2 What each label means, and what it does not mean

**A. VERIFIED — REPOSITORY.** The implementation, test file, test case, configuration or document exists at the inspected commit. It does not, by itself, prove that any test ran, or that it passed. A test case that exists is a claim about code, not about execution.

**B. VERIFIED — CI.** Only what the accessible CI record actually proves. A job that concluded `success` proves the aggregate job succeeded. A step named in the run's job record that concluded `success` proves that step's command exited zero. Neither converts into a claim that every named test passed individually unless the accessible evidence supports that claim. Where per-test output is not accessible, per-test pass is not claimed.

**C. VERIFIED — LOCAL EVIDENCE ONLY.** Evidence produced by a local run that has not been reproduced by an independent party and is not visible in CI. It is real evidence at the level it was produced, and it is not CI evidence.

**D. DOCUMENTED — NOT INDEPENDENTLY VERIFIED.** A record exists in the repository asserting the fact, and this investigation did not independently reproduce it.

**E. NOT VERIFIED.** The evidence is unavailable or insufficient to support the claim. This is a positive finding about the evidence, not an absence of a question.

**F. NOT FOUND IN REPO.** A search of the repository at the baseline produced no match. It states what the repository contains, not what exists elsewhere.

**G. CONFLICTING EVIDENCE.** Two or more records in the repository disagree. Both are recorded with their locations and dates. Neither is selected silently.

### 2.3 The distinction the rest of this document depends on

| Level | Establishes | Does not establish |
|---|---|---|
| Test code present in the repository | The cases exist, and what each case asserts | That any of them ran, or that any passed |
| Test step inside a CI job | That the step's command exited zero at that commit | Which individual test cases executed, or that each named case was collected and passed |
| Aggregate job conclusion | That every step in the job succeeded, so no test failure occurred in that job | Per-test records; a named test's individual result |
| Job skipped by path-aware gating | Nothing about tests | It is never evidence that a suite ran. A skipped job is not an executed suite. |
| Local run | What the operator observed on their machine | CI execution, or independent reproduction |

### 2.4 The record kept for every CI reference in this document

Commit SHA, workflow and job name, run identifier, event type, date and time with timezone, the relevant step name and conclusion where visible, what the CI evidence proves, and what it does not prove.

---

## 3. G-16 evidence record (XSS defenses, STM-22)

Gate definition: spec section 22.1, row G-16. Level P1. Blocks "enabling catalog and branding content". Required evidence in the gate table: "Encoding and URL tests passed". Test definition: spec section 8.8, STM-22, level "API + Unit".

G-16 must remain in its current official state, which is **OPEN**. Nothing in this section changes it.

### 3.1 What implementation exists in the repository

| Item | Location at the baseline | Classification |
|---|---|---|
| Per-field validators and policies | `api/src/common/validation/field-policies.ts` (4,433 bytes): `assertUuidValue` (line 32), `assertPlainText` (43), `assertHexColor` (51), `assertPhoneNumber` (58), `assertEmailAddress` (65), `assertContactDetails` (85) | VERIFIED — REPOSITORY |
| Inert storage of merchant-editable text | Enforced by the validators above plus DTO whitelisting; exercised end to end by the RLS suite in 3.2 | VERIFIED — REPOSITORY |
| Public read returns JSON, never HTML | `api/src/modules/catalog/presentation/public-catalog.controller.ts`, `api/src/modules/branding/presentation/public-branding.controller.ts` (both `@Controller('t/:tenantCode')`, JSON responses, no HTML templating anywhere in the API) | VERIFIED — REPOSITORY |
| Bad URL scheme rejection | Per-field, because no branding or contact field accepts a URL: `javascript:` shaped values fail the UUID, phone, email and plain-text policies | VERIFIED — REPOSITORY |
| Admin surface (context only, not part of G-16) | `find api/src -iname '*admin*'` returns nothing | VERIFIED — REPOSITORY |

### 3.2 What the reported tests actually cover, after recounting

#### Current inventory, recounted from the files at the baseline

| File | Jest project | Test cases at the baseline |
|---|---|---|
| `api/test/unit/field-policies.spec.ts` | `unit` | **18** |
| `api/test/rls/stm22.rls.spec.ts` | `rls` | **6** |
| **Total across the two identified files** | | **24** |

**The historical count of 19 is stale.** It is 13 unit plus 6 API/RLS, which was accurate when the IP-6 evidence was written at commit `d333f3b` (2026-11-29), and it stays readable here as the historical record. The current inventory is 24 across the same two files.

**Why the number moved.** Commit `b3846a7ac953a23242c2999903b9d5b15f5bb011` ("test(api): prove contact GET and full-replacement PATCH semantics (tests only)", 2026-12-03 16:59:18 +0200) added five unit cases, in the describe block `contact_details full-replacement contract (IP-7 M6 documentation tests)`. Those five cover the IP-7 M6 `contact_details` full-replacement contract. 13 plus 5 gives 18 unit cases, and 18 plus 6 RLS cases gives 24.

**What the 24 are, and what they are not.** Not all 24 are STM-22-specific tests, and the 13 + 5 split is a statement of provenance, not of purpose. Of the 18 unit cases, 13 originated in IP-6 and 5 originated in IP-7 M6 `contact_details`: the M6 cases exercise the same `field-policies.ts` validators that STM-22 depends on, but they are not STM-22 security tests. Saying that 13 originated in IP-6 states where they came from; it does not claim that all 13 are specifically XSS tests, and several of them assert ordinary field behaviour such as length boundaries, colour format and null handling rather than an XSS payload. The 6 RLS cases are the STM-22 API boundary. The STM-22 set, as originally counted, is therefore 19 cases inside a current inventory of 24 across the two files. The five M6 cases are not additional STM-22 security coverage, and this document does not present them as such.

Recount method: `grep -cE '^\s*(it|test)(\.each)?\s*\('` on each file at the baseline, cross-checked against the full list of `describe`/`it` lines, with a search for `.skip`, `.only` and `.todo` (none present in any of the three files). No `it.each` or `test.each` table expansion exists in these files, so the case count equals the `it(` count.

#### Unit cases, `api/test/unit/field-policies.spec.ts` (18)

| # | Line | Case |
|---|---|---|
| 1 | 55 | stores script payloads byte-identical as inert text |
| 2 | 61 | keeps ordinary text unchanged |
| 3 | 66 | rejects non-strings, empty and over-length values |
| 4 | 75 | accepts only #RRGGBB |
| 5 | 80 | rejects every URL scheme payload and malformed color |
| 6 | 98 | accepts digit-only numbers with optional + |
| 7 | 103 | rejects every URL scheme payload, tel: prefix and malformed numbers |
| 8 | 121 | accepts a plain address |
| 9 | 125 | rejects every URL scheme payload, mailto: prefix and malformed addresses |
| 10 | 141 | accepts only the approved channels, each validated by its own policy |
| 11 | 153 | rejects unknown channels and non-objects |
| 12 | 163 | rejects URL payloads inside any channel |
| 13 | 173 | accepts UUIDs and rejects schemes, paths and malformed ids |
| 14 | 185 | returns only the keys that arrive: an omitted key is absent, never null |
| 15 | 192 | rejects null for every channel (null is not a way to clear) |
| 16 | 197 | rejects the empty string for phone, whatsapp and email |
| 17 | 202 | phone boundaries: 7 and 16 digits rejected, 8 and 15 accepted, + optional |
| 18 | 211 | email boundaries: 254 characters accepted, 255 rejected, no normalization |

Cases 1 to 13 are the IP-6 STM-22 set. Cases 14 to 18 are the five added by `b3846a7` for the IP-7 M6 contact contract.

#### API/RLS cases, `api/test/rls/stm22.rls.spec.ts` (6)

| # | Line | Case |
|---|---|---|
| 1 | 74 | category name with `<script>` is stored byte-identical and returned verbatim |
| 2 | 98 | product name and description with XSS payloads are stored byte-identical |
| 3 | 117 | public read returns the stored payload as JSON data, not HTML |
| 4 | 137 | rejects unknown body fields (5.4 whitelist) |
| 5 | 147 | rejects over-length names with a validation error, no SQL reached |
| 6 | 158 | non-UUID path ids get 404, never a SQL cast error |

These six run over real HTTP against real PostgreSQL with RLS on. The file's own header states the intent: payloads are stored byte-identical as inert plain text and returned as JSON data, never executable HTML; malformed ids never reach SQL; unknown body fields and over-length values are rejected (5.4, 8.6, 8.8 STM-22; D6).

#### What the cases cover, in scope terms

- Inert storage of script payloads in merchant-editable text, asserted in the stored row and in the public response.
- Output as JSON data rather than HTML, on the API boundary.
- URL-scheme rejection per field (`javascript:`, `tel:`, `mailto:` and other scheme payloads), because no field accepts a URL.
- Field boundaries and shape rules: length, allowed characters, null and omission semantics, channel whitelist.
- Body whitelist enforcement and malformed id handling at the API edge.

#### What they do not cover

- No client-side or DOM rendering test for the output boundary. See 3.8 and 3.10.
- No rich HTML path, which is consistent with D6 (plain text only in Phase 1), so no test is missing for an enabled feature.
- No test that asserts an HTTP `Content-Type` or a browser-parsing behaviour, because the API returns JSON only.

### 3.3 Which Jest projects include these tests

`api/jest.config.js` at the baseline defines two projects:

| Project | `displayName` | `testMatch` | Timeout |
|---|---|---|---|
| 1 | `unit` | `<rootDir>/test/unit/**/*.spec.ts` | default |
| 2 | `rls` | `<rootDir>/test/rls/**/*.rls.spec.ts` | 30,000 ms |

`api/test/unit/field-policies.spec.ts` matches the `unit` project. `api/test/rls/stm22.rls.spec.ts` and `api/test/rls/public-catalog-rate-limit.rls.spec.ts` match the `rls` project (both end in `.rls.spec.ts`). Classification: VERIFIED — REPOSITORY.

### 3.4 Whether the current API CI workflow executes the relevant test projects

`.github/workflows/api.yml` at the baseline runs, in the `api` job, the step `Unit, isolation and RLS tests with coverage gate` with the command `npm run test:all` (line 75). In `api/package.json`, `test:all` is:

```
node --experimental-vm-modules node_modules/jest/bin/jest.js --runInBand --coverage
```

That command runs **both** projects, because it passes no `--selectProjects` filter. The narrower scripts are `test` (`--selectProjects unit`) and `test:rls` (`--selectProjects rls --runInBand`), and CI does not use them. The `api` job also starts a `postgres:16` service container and sets `PGHOST`/`PGPORT`/`PGUSER`/`PGPASSWORD`/`PGDATABASE`, which is the real PostgreSQL the `rls` project needs. Classification: VERIFIED — REPOSITORY.

Consequence, stated precisely: both STM-22 suites are inside the projects that the API workflow runs, so they are collected by CI on every run of that job. It does not follow that a per-test record exists.

### 3.5 The exact CI run and commit evidence available

| Field | Value |
|---|---|
| Commit SHA | `fade5c690f48bda09c5b82c1e7afc6d530ac99f2` |
| Workflow | `api` (`.github/workflows/api.yml`) |
| Run ID | `48060364609` |
| Event | `push` to `main` |
| Created | 2026-12-08T12:30:39Z (2026-12-08 14:30:39 +02:00) |
| Job `changes` | `skipped` (by design on `push`: the job is gated on `github.event_name == 'pull_request'`) |
| Job `api` | `success`, started 2026-12-08T12:30:42Z, completed 2026-12-08T12:32:43Z |
| Relevant step | step 12, `Unit, isolation and RLS tests with coverage gate`, conclusion `success` |
| Environment | GitHub-hosted `ubuntu-latest`, Node 24, `postgres:16` service container |
| URL | https://github.com/eng-hanysabry/multistore/actions/runs/48060364609 |

| Field | Value |
|---|---|
| Workflow | `app` (`.github/workflows/app.yml`) |
| Run ID | `48060364545`, event `push`, created 2026-12-08T12:30:39Z |
| Jobs | `changes` skipped, `app` success |
| URL | https://github.com/eng-hanysabry/multistore/actions/runs/48060364545 |

| Field | Value |
|---|---|
| Workflow | `outbox-sweep` (`.github/workflows/outbox-sweep.yml`) |
| Run ID | `48062573256`, event `schedule`, created 2026-12-08T12:43:26Z, conclusion `success` |
| URL | https://github.com/eng-hanysabry/multistore/actions/runs/48062573256 |

These three are the only runs recorded against the baseline SHA.

**What this CI evidence proves.** At the baseline commit, the `api` job ran, and the step that executes `jest --runInBand --coverage` across the `unit` and `rls` projects concluded successfully. Because Jest exits non-zero on any failing test, and because the coverage gate (global thresholds 80/80/80/70 in `api/jest.config.js`) is enforced by the same command, the step's success proves that no test in either project failed and that the coverage thresholds held in that run. How that evidence is recorded in the proposed register row, and why the row still reads `Executed: No`, is set out in 6.4.

**What it does not prove.** It does not produce a per-test record. It cannot show, from the accessible evidence, that each of the 24 named cases across the two files was individually collected and individually passed, only that the aggregate run in those two projects passed. It is not evidence about any test outside those two projects.

### 3.6 Whether the relevant CI test step is individually visible and successful

Yes. The run's job record lists the step by name (`Unit, isolation and RLS tests with coverage gate`, step 12 of the job's 16 steps) with conclusion `success`. Classification: VERIFIED — CI at step granularity.

### 3.7 Whether individual per-test results are available

No. Three independent reasons, all checked at the baseline:

1. Run logs are not accessible: `GET /repos/eng-hanysabry/multistore/actions/runs/48060364609/logs` returns HTTP **403** to an unauthenticated read, and the same for run `48062573256`. No credential was used to change that.
2. Even with the log, the command runs without `--verbose`, so Jest's default reporter prints a per-suite `PASS`/`FAIL` line and the aggregate `Tests:` count, not a line per test case. Failure detail only appears for failing tests, and there were none.
3. The repository's own saved CI logs confirm the granularity that is available. `docs/evidence/ci_logs/api_main_45643767866.txt` (run `45643767866`, 2026-11-25, an earlier commit, not the baseline) contains four suite-level `PASS` lines, at log lines 339 to 342: `matrix.rls.spec.ts`, `redact.spec.ts`, `migration-lints.spec.ts` and `import-boundaries.spec.ts`. What it does not contain is a line per test case. It also records the aggregate `Test Suites: 4 passed, 4 total` and `Tests: 49 passed, 49 total`. Suite-level PASS is the granularity the log carries; the per-test lines are what is missing.

Classification: per-test pass for the named STM-22 cases is **NOT VERIFIED**. Job-level and step-level success is VERIFIED — CI.

### 3.8 What remains unverified for G-16

| Item | Status |
|---|---|
| A section 23 register entry recording this test evidence | NOT VERIFIED: no such entry exists. Section 23.1 still shows STM-22 as Implemented: No, Executed: No, Passed: No, Evidence: None. A proposal is in section 6 of this file and is not applied. |
| A named reviewer sign-off for the intended G-16 evidence review | NOT VERIFIED: none is recorded anywhere in the repository, and none is invented here. |
| Per-test CI results for the 24 named cases across the two files | NOT VERIFIED: see 3.7. |
| A client-side or DOM rendering test for the output boundary | NOT FOUND IN REPO as a DOM test. See 3.10 for what does exist, and for why the boundary is narrower than "DOM". |
| Whether the `rls` project executed the STM-22 suite specifically in run `48060364609` | NOT VERIFIED: the project ran (step success), the specific suite's collection is not recorded in accessible evidence. |
| Current branch-protection enforcement of the `api` and `app` checks | NOT VERIFIED: `/branches/main/protection` returns HTTP 401 unauthenticated. |

### 3.9 Recheck of the four gaps the prior investigation identified

| Prior gap | Recheck result at the baseline |
|---|---|
| No current section 23 entry recording the relevant test evidence | Confirmed. Section 23.1 row STM-22 reads Specified: Yes, Implemented: No, Executed: No, Passed: No, Evidence: None, and the section's totals line still says Implemented: 0, Executed: 0, Passed: 0. |
| No named reviewer sign-off recorded for the intended G-16 evidence review | Confirmed. No name, signature, timestamp or acceptance exists in the repository for a G-16 evidence review. |
| Per-test CI results not available from the accessible logs | Confirmed, and now explained at three levels: 403 on the logs endpoint, no `--verbose` in the command, and aggregate-only output in the repository's own saved logs. |
| No client-side/DOM rendering test identified for the relevant output boundary | Confirmed for a DOM test. Refined in 3.10: the Flutter client has no HTML rendering surface at all, and it carries three app-level tests that assert `javascript:` payloads do not become navigable links. |

### 3.10 Adjacent app-level evidence, recorded precisely and not counted as STM-22

A search of the Flutter app for HTML rendering found no `WebView`, no `Html(` widget and no `flutter_html` usage in `app/lib`. The client therefore has no HTML surface in which merchant content could execute, which is the architectural reason a DOM test does not exist.

Three app-level tests do assert that `javascript:` payloads do not become navigable links:

| File | Line | Payload |
|---|---|---|
| `app/test/features/branding/domain/contact_links_test.dart` | 42 | `javascript:alert(1)` |
| `app/test/features/merchant_contact/domain/merchant_contact_domain_test.dart` | 54 | `javascript:alert(1)//@x.co` |
| `app/test/features/merchant_access/merchant_routing_test.dart` | 28 | `javascript:alert(1)` |

Classification: VERIFIED — REPOSITORY (the tests exist). They are app-level domain tests, not the STM-22 API + Unit boundary, and they are not counted in the 24. Their CI execution at the baseline is VERIFIED — CI only at job level through the `app` job's `flutter test --coverage` step, which is the same aggregate granularity limitation described in 3.7.

---

## 4. G-12 evidence record (rate limiting, STM-24), partial implementation

Gate definition: spec section 22.1, row G-12. Level P1. Blocks "Enabling auth and public endpoints". Required evidence in the gate table: "Threshold tests passed". Test definition: spec section 8.8, STM-24, level "API": brute force login, verification, resend, reset, discovery, search, admin endpoints; thresholds trigger per-IP and per-account; no permanent lockout; 429 with `Retry-After`; a later legitimate attempt succeeds; no lockout flag persists.

G-12 is **OPEN** and stays OPEN. This section records the partial implementation accurately and does not close it.

### 4.1 Evidence present in the repository

| Item | Location at the baseline | Classification |
|---|---|---|
| Throttler wiring | `api/src/modules/catalog/catalog.module.ts:24-38`: `ThrottlerModule.forRootAsync` with a single unnamed throttler, `ttl: cfg.publicRateLimit.ttlMs`, `limit: cfg.publicRateLimit.limit`. In-memory storage. No global `APP_GUARD`. | VERIFIED — REPOSITORY |
| Guard implementation | `api/src/common/http/public-throttler.guard.ts:46-66`: `PublicCatalogThrottlerGuard extends ThrottlerGuard`; `getTracker` uses the socket IP, or the leftmost `x-vercel-forwarded-for` value when `trustedProxy === 'vercel'`; `x-forwarded-for` is never read; IPv6 is normalized to its /64; the library `generateKey` embeds controller and handler names so each endpoint has an independent counter per client. | VERIFIED — REPOSITORY |
| Guard applied to the public catalog | `api/src/modules/catalog/presentation/public-catalog.controller.ts:46` (`@UseGuards(PublicCatalogThrottlerGuard)`), with `ThrottlerErrorFilter` at line 45 and a documented 429 envelope (`code`, `message`, `requestId`) and `Retry-After` header at lines 47-64 | VERIFIED — REPOSITORY |
| Guard applied to public branding | `api/src/modules/branding/presentation/public-branding.controller.ts:31`, same guard and filter, same documented 429 response | VERIFIED — REPOSITORY |
| 429 shape | `api/src/common/http/throttler-error.filter.ts:15-17` catches `ThrottlerException` | VERIFIED — REPOSITORY |
| Configuration | `api/src/common/config/app-config.ts:177-184`: `PUBLIC_CATALOG_RATE_LIMIT` (default 60), `PUBLIC_CATALOG_RATE_LIMIT_TTL_MS` (default 60000), both validated as positive integers; plus the trusted-proxy setting used by the guard | VERIFIED — REPOSITORY |
| Tests | `api/test/rls/public-catalog-rate-limit.rls.spec.ts`, 8 cases, real HTTP, both trusted-proxy modes | VERIFIED — REPOSITORY |
| Prior acceptance record | `docs/ip5/IP5_step9_notes.md`: "G-12 stays OPEN pending her independent review and acceptance. G-21 stays OPEN. DI-1 Deferred." | VERIFIED — REPOSITORY |

### 4.2 Evidence that is absent

| Item | Finding | Classification |
|---|---|---|
| Throttling on Auth endpoints | Not implemented. `api/src/modules/auth/auth.module.ts:27-32` states it directly in the module comment: "No passport, no throttler dependency (approved dependency list)." The module imports only `MailModule`; no guard, no decorator, no throttler provider. Login, verification, resend and reset are unthrottled. | NOT FOUND IN REPO |
| Per-account thresholds | Not implemented. The tracker is an IP value only (`getTracker`), with no account, user or session dimension anywhere in the guard or its configuration. | NOT FOUND IN REPO |
| Discovery, search and admin endpoint throttling | Not implemented. The guard is applied only on the two public controllers; the guard's own comment records that merchant, customer-authenticated, auth, media and health routes are unaffected. | NOT FOUND IN REPO |
| Distributed counters | Not implemented. Storage is the throttler's in-memory store, so counters are per application instance and never shared. On a serverless host this makes the effective limit per instance, not per deployment. | VERIFIED — REPOSITORY (as a limitation) |
| Lockout semantics | No lockout flag exists anywhere, so the STM-24 "no permanent lockout" and "no lockout flag persists" conditions hold trivially today; there is no test that names them. | DOCUMENTED — NOT INDEPENDENTLY VERIFIED |

### 4.3 The eight public-catalog rate-limit tests, recounted from the current file

`api/test/rls/public-catalog-rate-limit.rls.spec.ts`, 226 lines, Jest project `rls`, 2 describe blocks, **8** cases, no `.skip`, `.only`, `.todo` or `.each`:

| # | Line | Case |
|---|---|---|
| 1 | 103 | under-limit requests pass with rate-limit headers; over-limit is 429 with Retry-After and the safe envelope |
| 2 | 114 | an over-limit endpoint does not block a different endpoint (independent counters) |
| 3 | 123 | spoofed forwarded headers do not mint a fresh counter in none mode |
| 4 | 135 | merchant and health routes are not throttled |
| 5 | 153 | different client IPs get independent counters; the same IP reuses its counter |
| 6 | 175 | the leftmost value of a multi-IP chain is the client; x-forwarded-for is ignored |
| 7 | 191 | IPv6 clients are normalized to their /64 subnet; another /64 is independent |
| 8 | 215 | malformed or missing headers fall back to the socket IP and cannot mint fresh counters |

The prior report's figure of 8 is confirmed at the baseline.

**What they cover.** Per-IP thresholds on the public catalog (and public branding) routes, the 429 envelope and `Retry-After`, independent counters per endpoint, spoof resistance in `none` mode, IPv6 /64 normalization, and the fail-closed fallback.

**What they do not cover.** No Auth endpoint (login, verification, resend, reset), so the STM-24 brute-force cases are untested because they are unimplemented. No per-account counter, because none exists. No distributed or multi-instance behaviour, because the storage is in-memory. `::ffff:` mapped address forms are verified at library level only, not over HTTP, as `docs/evidence/ip5/IP5_acceptance_evidence.md` already records.

### 4.4 STM-24 requirement by requirement

| STM-24 requirement | Evidence at the baseline | Classification |
|---|---|---|
| Brute force login is throttled per IP and per account | Not implemented: no guard on Auth routes, no account dimension | NOT FOUND IN REPO |
| Verification, resend and reset are throttled | Not implemented, same reason | NOT FOUND IN REPO |
| Discovery, search and admin endpoints are throttled | Not implemented for search, discovery or admin; the public catalog browse and search endpoints are throttled as part of the two public controllers | NOT FOUND IN REPO for the STM-24 list; VERIFIED — REPOSITORY for the public catalog subset |
| Thresholds trigger per IP | Implemented and tested on the public controllers only | VERIFIED — REPOSITORY |
| Thresholds trigger per account | Not implemented | NOT FOUND IN REPO |
| 429 with `Retry-After` | Implemented and tested on the public controllers | VERIFIED — REPOSITORY |
| No permanent lockout; a later legitimate attempt succeeds | No lockout mechanism exists; the 429 path is time-windowed by `ttl`. No test names this condition. | DOCUMENTED — NOT INDEPENDENTLY VERIFIED |
| No lockout flag persists | No lockout flag exists in the schema or code | VERIFIED — REPOSITORY |

### 4.5 CI evidence for the eight tests

The suite lives in the `rls` project, so it is inside the command that run `48060364609` executed at the baseline (section 3.5). The same granularity limits apply: step 12 concluded `success`, which proves no failure in the `rls` project, and it does not produce a per-test record. Per-test pass for these 8 cases is **NOT VERIFIED**. The prior local record of `PASS 8/8` in `docs/evidence/ip5/IP5_acceptance_evidence.md` is VERIFIED — LOCAL EVIDENCE ONLY.

### 4.6 What remains unverified for G-12

| Item | Status |
|---|---|
| Auth endpoint throttling | NOT FOUND IN REPO. Implementation is explicitly out of scope for this authorization and was not started. |
| Per-account thresholds | NOT FOUND IN REPO |
| Per-test CI results for the 8 cases | NOT VERIFIED |
| Behaviour under more than one application instance | NOT VERIFIED, and the in-memory storage design means counters do not aggregate across instances |
| A named reviewer sign-off for G-12 | NOT VERIFIED, and none is invented |
| Section 23 register entry | Does not exist. A proposal is in section 6 and is not applied. |

---

## 5. STM-22 classification preservation and chronology

### 5.1 The classification is unchanged

STM-22 is recorded in this document, and must remain, exactly as:

**VERIFIED — LOCAL EVIDENCE ONLY**

Nothing in this file upgrades it, and nothing in this file presents CI evidence as an upgrade of it. The classification is preserved even though section 3.5 records a green CI run at the baseline, because a green aggregate job is not the independent, per-test, named-reviewer evidence that an upgrade would require.

### 5.2 Chronology of the classification, without rewriting any record

| Date | Record | What it says | Classification recorded there |
|---|---|---|---|
| IP-5 acceptance | `docs/evidence/ip5/IP5_acceptance_evidence.md:60` | No IP-5 test references STM-22, XSS or URL-scheme rejection; spec state remains "test specified" | **NOT VERIFIED** |
| 2026-11-29 | `docs/evidence/ip6/IP6_minibatch_evidence.md`, section 1 | "VERIFIED — local test evidence accepted (approved by Hany, message 34156253 §4)"; scope stated as 19 tests, 13 unit and 6 API/RLS; everything ran locally only, HEAD `85033ece` | VERIFIED — LOCAL EVIDENCE ONLY |
| 2026-12-05 | `docs/ip6/IP6_plan.md:130` | Correction note: STM-22 is VERIFIED - Local Evidence Only per the IP-6 evidence file (19 tests: 13 unit + 6 RLS, approved); the earlier NOT VERIFIED wording is the point-in-time record; not production verification; closes no gate; G-16 stays OPEN | VERIFIED — LOCAL EVIDENCE ONLY |
| IP-7 M8 | `docs/ip7/IP7_M8_closure.md`, section 7 | "STM-22 VERIFIED — Local Evidence Only (IP6_plan wording corrected; no gate closed)" | VERIFIED — LOCAL EVIDENCE ONLY |
| DI-2 | `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md:§13.4.5` | Debt and gate identifiers unchanged | unchanged |
| 2026-12-08 | this file | Recount: 18 unit + 6 RLS at the baseline; classification unchanged | VERIFIED — LOCAL EVIDENCE ONLY |

### 5.3 Wording variance, recorded and not corrected

`docs/ip7/IP7_M8_closure.md:§7` writes "VERIFIED — Local Evidence Only", with different capitalisation from the canonical string in `docs/evidence/ip6/IP6_minibatch_evidence.md:§1`. The meaning is the same and the difference is cosmetic. It is recorded here because the exact string matters to her, and the historical record is not rewritten.

### 5.4 Count discrepancy, recorded and not corrected

Three documents state 19 tests (13 unit plus 6 RLS): `docs/evidence/ip6/IP6_minibatch_evidence.md` (section 1 table), `docs/evidence/ip5/IP5_acceptance_evidence.md:136-137`, and `docs/ip6/IP6_plan.md:130`. At the baseline the unit file contains 18 cases, because five IP-7 M6 cases were added on 2026-12-03 in commit `b3846a7`. The count in those three documents is therefore stale, not wrong when written. CONFLICTING EVIDENCE, recorded with its date and commit. No document was edited to fix it.

### 5.5 What would strengthen STM-22, and whether it is available now

| Strengthening step | Availability |
|---|---|
| A section 23 row with commit, run identifier, environment and date | Available as a documentation step. Proposed in section 6, NOT APPLIED. |
| Per-test CI records | NOT available: logs 403, no `--verbose`, aggregate-only saved logs. |
| A named reviewer sign-off | Requires her review. Not inventable. |
| A client-side or DOM rendering test | Not applicable as a DOM test: the Flutter client has no HTML rendering surface. Three app-level `javascript:` link tests exist (3.10). |
| Rich-HTML re-review | Not needed while D6 keeps plain text in Phase 1. |

---

## 6. Proposed section 23 register changes — NOT APPLIED

**Nothing in this section has been applied.** `docs/spec/MultiStore_Final_Technical_Document_v4.9.md` was not edited. The register still reads exactly as it did at the baseline.

### 6.1 The current register format, as inspected

Section 23 (spec lines 1947 to 2015, the last line of the file) has three parts and one totals line:

- Preamble: four separate facts per entry, **Specified**, **Implemented**, **Executed** and **Passed**, defined in 8.6; entries are "the status as of 25 Nov 2026"; the Evidence column is empty because there is none.
- Totals line: "**Totals as of v4.8:** Specified: all entries below. Implemented: 0. Executed: 0. Passed: 0."
- 23.1 Security test matrix, Table 1: 8 columns, `| ID | Threat | Level | Specified | Implemented | Executed | Passed | Evidence |`, one row per STM-01 to STM-30.
- 23.2 Suites and groups of tests specified elsewhere: 8 columns, `| Group | Where specified | Level | Specified | Implemented | Executed | Passed | Evidence |`, 17 rows.
- 23.3 How to update this register: five rules, including "Mark **Implemented** when the test code is in the repository. Mark **Executed** when it has run against real infrastructure and the result is recorded. Mark **Passed** only when it was executed and every assertion held." and "A gate in 22.1 can be PASSED only when every test it depends on shows Passed here."

### 6.2 The structural limitation

The current format cannot express the distinction her principles require, in two specific ways.

1. **No field separates repository presence from CI job-level execution from per-test execution.** `Implemented` covers repository presence, and `Executed` covers "has run against real infrastructure with the result recorded", but a green job-level step and a per-test record land in the same `Executed: Yes` cell. A reader cannot tell from the register which one was actually available.
2. **`Passed` has no qualifier for granularity.** Section 23.3 rule 5 ties gate closure to `Passed` in this register, so a job-level success recorded as `Passed: Yes` would read as stronger evidence than it is, and a `Passed: No` would hide that the job succeeded.

A third, smaller limitation: the register has one row per STM identifier, so a partially implemented item (STM-24, where the public catalog is throttled and Auth is not) cannot be recorded truthfully in a single row without either overstating or understating it.

### 6.3 Suggested format, inside this file only

Two changes, offered for her decision and not applied:

1. Keep all eight existing columns unchanged, and add a fixed-token prefix to the `Evidence` cell so the granularity travels with the row. The tokens are `REPO:`, `CI-JOB:`, `CI-STEP:`, `PER-TEST:`, `LOCAL:`, `REVIEWER:`, `NONE:`.
2. Add a section 23.4 "Evidence granularity key" that defines those tokens, and one sentence to 23.3 rule 2: "`Executed: Yes` states the granularity in the Evidence cell; a job-level success is recorded as `CI-JOB`, never as per-test."

If she prefers no new section, the same information can be carried entirely inside the `Evidence` cell using the tokens, which keeps the section 23 shape identical.

### 6.4 The decided form of the STM-22 row

Her decision of 2026-12-08 (Telegram message 79671324, section 2.2) settles the reading: `Executed: No`, `Passed: No`, with the run identifiers in the Evidence field.

| ID | Threat | Level | Specified | Implemented | Executed | Passed | Evidence |
|---|---|---|---|---|---|---|---|
| STM-22 | XSS | API + Unit | Yes | Yes | No | No | `REPO:` `api/test/unit/field-policies.spec.ts` (18 cases) and `api/test/rls/stm22.rls.spec.ts` (6 cases) exist at `fade5c690f48bda09c5b82c1e7afc6d530ac99f2`. `CI-STEP:` API run `48060364609`, workflow `api`, job `api`, step 12 `Unit, isolation and RLS tests with coverage gate`, event `push`, 2026-12-08T12:30:39Z, GitHub-hosted ubuntu-latest with postgres:16, conclusion success. `CI-JOB:` App run `48060364545`, job `app`, event `push`, 2026-12-08T12:30:39Z, conclusion success. `PER-TEST:` not available (logs 403; the command runs without `--verbose`; the saved logs are aggregate-only). `REVIEWER:` none recorded. Classification of the underlying evidence remains VERIFIED — LOCAL EVIDENCE ONLY. |

**How to read `Executed: No`.** It does not mean the CI job never ran. The aggregate API job did run and succeed at the baseline, and so did its test-and-coverage step. What the register is not claiming is independently verified per-test execution: no per-test result is accessible, so no individual case is recorded as executed and passed. Recording `No` with the run identifiers beside it keeps that distinction visible instead of collapsing it.

**The App run is not API evidence.** App run `48060364545` succeeded, and it says nothing about the API RLS tests. It is listed because it belongs to the CI record at the same commit, and it must not be read as corroboration that the STM-22 suites passed.

**Why `Passed: No`, and what the rationale rests on.** This is a conservative interpretation chosen on 2026-12-08, not a literal requirement of the register. Section 23.3 rule 2 says that `Executed` is marked when a test "has run against real infrastructure and the result is recorded", and on a literal reading a green `rls` run against real PostgreSQL would support `Executed: Yes`. This row does not claim otherwise. It records the narrower position, and the reasoning rests on the granularity limitation set out in 6.2: the only recorded result is aggregate, at job and step level, while section 23.3 rule 5 ties gate closure to `Passed` in this register. Recording `No` keeps the register from asserting more than the accessible evidence supports and leaves the stronger reading available to her. The CI facts are not lost: section 3.5 states exactly what the aggregate run proves, and the cell repeats the run identifiers.

The three distinctions this row depends on, stated together: the aggregate API job and its RLS test-and-coverage step did run and pass on the relevant `main` commit; the available evidence has no per-test granularity; and `Executed: No` is a register classification, not a claim that the job never ran.

### 6.5 The alternative that was considered and not adopted

Before her decision, the job-level reading was recorded as an alternative: `Executed: Yes`, `Passed: Yes (job level only)`, with the same Evidence cell plus the sentence "Per-test results for the 24 named cases are NOT VERIFIED; this row claims job-level execution only."

That alternative is not adopted. It stays here so the reasoning behind the decision remains readable. Neither reading changes G-16, which stays OPEN, and neither changes the STM-22 classification.

### 6.6 Proposed rows for STM-24 (partial implementation)

Because STM-24 is partly implemented, one row cannot state it truthfully. Two options are offered.

Option 1, single row with an explicit partial statement:

| ID | Threat | Level | Specified | Implemented | Executed | Passed | Evidence |
|---|---|---|---|---|---|---|---|
| STM-24 | Rate limiting | API | Yes | Partial | No | No | `REPO:` public catalog and public branding only: `public-catalog.controller.ts:46`, `public-branding.controller.ts:31`, guard `api/src/common/http/public-throttler.guard.ts:46-66`, wiring `catalog.module.ts:24-38`, config `app-config.ts:177-184`, tests `api/test/rls/public-catalog-rate-limit.rls.spec.ts` (8 cases). Auth endpoints are unthrottled (`auth.module.ts:27-32`), and no per-account counter exists. `CI-STEP:` run `48060364609`, step 12, success (job-level only). `PER-TEST:` not available. `REVIEWER:` none. G-12 stays OPEN. |

Option 2, split into two rows, which requires her approval because it changes the register's one-row-per-identifier shape:

| ID | Threat | Level | Specified | Implemented | Executed | Passed | Evidence |
|---|---|---|---|---|---|---|---|
| STM-24a | Rate limiting, public catalog and public branding | API | Yes | Yes | No | No | As Option 1 for the implemented subset, including the 8 named test cases and run `48060364609`. |
| STM-24b | Rate limiting, Auth endpoints (login, verification, resend, reset), discovery, search, admin; per-account thresholds | API | Yes | No | No | No | `NOT FOUND IN REPO` at `fade5c69`. No guard, decorator or configuration on Auth routes; no account dimension in the tracker. |

### 6.7 Other proposed register changes that follow from this document

| Proposal | Reason | Status |
|---|---|---|
| Replace the totals line with a dated line when any row changes | The current line says "as of v4.8", while the register body says 25 Nov 2026, and both now understate the repository | NOT APPLIED |
| Add a note under 23.3 that a skipped required check is not an executed suite | CI path-aware gating makes this distinction load-bearing for documentation-only changes | NOT APPLIED |

### 6.8 Non-application statement

No row above was written to the specification. No status changed. G-16 stays OPEN, G-12 stays OPEN, and STM-22 stays VERIFIED — LOCAL EVIDENCE ONLY. No reviewer name, signature, timestamp or acceptance is invented anywhere in this proposal.

---

## 7. DI-1 deferred operational follow-up (documented and monitored, not executed)

This section records the known operational evidence gap. It does not investigate the workflow beyond reading its definition and its public run metadata, and it executes nothing.

### 7.1 The workflow definition at the baseline

`.github/workflows/outbox-sweep.yml`:

| Item | Value |
|---|---|
| Triggers | `schedule` with cron `*/5 * * * *`, and `workflow_dispatch` |
| Permissions | `permissions: {}` (no token scope granted) |
| Concurrency | group `outbox-sweep`, `cancel-in-progress: false` |
| Job | `sweep`, `runs-on: ubuntu-latest`, `timeout-minutes: 3`, one step `Call the drain endpoint` |
| Call | `POST $API_BASE_URL/internal/outbox/drain` with `Authorization: Bearer $CRON_SECRET`, `--max-time 60`, then asserts the HTTP status is 200 |
| Unconfigured behaviour | Lines 22: if `API_BASE_URL` or `CRON_SECRET` is empty, print `sweep not configured` and `exit 0` |

Classification: VERIFIED — REPOSITORY.

### 7.2 The runs that can be verified

| Item | Value |
|---|---|
| Total runs of this workflow | 31 |
| Of which `schedule` events | **30** |
| Of which `workflow_dispatch` | 1 (run `45807200065`, 2026-11-26T11:04:30Z) |
| First scheduled run | `45886543166`, 2026-11-26T19:49:54Z |
| Last scheduled run | `48062573256`, 2026-12-08T12:43:26Z |
| Conclusions | all 31 `success` |

Classification: VERIFIED — CI (run metadata only).

### 7.3 Observed intervals between scheduled runs

Computed from the 30 `created_at` values of the `schedule` runs:

| Statistic | Value |
|---|---|
| Intervals measured | 29 |
| Shortest | 4.71 hours |
| Median | 8.73 hours |
| Mean | 9.69 hours |
| Longest | 25.98 hours |
| Intervals under one hour | 0 |

Representative intervals, with the run identifiers that bracket them: 2026-12-07T02:44:59Z (`47737681985`) to 2026-12-07T12:10:27Z (`47817321543`), 9.42 hours; 2026-12-07T12:10:27Z to 2026-12-08T01:55:50Z (`47966646239`), 13.76 hours; 2026-12-08T01:55:50Z to 2026-12-08T12:43:26Z (`48062573256`), 10.79 hours. The workflow requests every 5 minutes. The observed cadence is hours, so the outbox retry latency in practice is hours, not minutes.

`docs/deploy.md:22` still states that the workflow "runs every 5 minutes (GitHub may delay it)", and the workflow's own header comment says the same. Both remain in the repository, unmodified. CONFLICTING EVIDENCE between the documented cadence and the observed one; the observed one is recorded here and neither document was edited.

### 7.4 What a successful run proves, and what it does not

A `success` conclusion proves that the step's shell exited zero. It does **not** prove that a drain happened, for two independent reasons:

1. If either secret is absent, the script prints `sweep not configured` and exits 0 by design. A green run is therefore consistent with a completely unconfigured sweep.
2. Even when configured, the step only asserts an HTTP 200 from the drain endpoint. What the drain did with it is in the run output.

Run logs are not accessible: `GET /repos/eng-hanysabry/multistore/actions/runs/48062573256/logs` returns HTTP **403** unauthenticated. Whether the sweep is currently configured, and whether the drain is currently executing, is **NOT VERIFIED**.

### 7.5 Corrections to the prior report's DI-1 figures

| Prior figure | Recheck at the baseline |
|---|---|
| "31 scheduled runs" | 31 runs in total, of which 30 are `schedule` and 1 is `workflow_dispatch`. The scheduled count is 30. |
| "gaps approximately 5.3 to 13.8 hours" | Measured range is 4.71 to 25.98 hours, median 8.73. The prior range understated the longest gap. |

Both prior figures are corrected here on the strength of the run metadata. The direction of the finding, that the cadence is hours rather than minutes, is unchanged.

### 7.6 Status and what remains open

DI-1 remains DEFERRED. `docs/DEFERRED_ISSUES.md` row DI-1 still says "Zero `schedule` runs observed in about 2 hours after setup … Cause unknown", which the 30 scheduled runs now contradict. `docs/ip7/IP7_M8_release_requirements.md:28` (checklist item 7) still lists a "DI-1 recheck" as a pre-release item.

Open question, unchanged and unresolved: whether the drain currently runs. Resolving it needs a readable run log or one authorized dispatch, and this authorization permits neither. No dispatch was performed, no endpoint was called, no secret was read, and no cron was changed.

---

## 8. CI Hardening: observed behaviour and residual risks (documentation and risk tracking only)

No workflow, branch protection, required check name, ruleset or permission was modified. Nothing here recommends a change; both items are recorded as follow-ups.

### 8.1 A. Fail-closed detection, as it actually behaves

Both workflows share the same shape. In `.github/workflows/api.yml` (and identically in `app.yml`):

- `changes` job: `if: github.event_name == 'pull_request'`, so on `push` it is skipped by design.
- Detection step `id: filter` computes `git diff --name-only "refs/remotes/origin/<base>...HEAD"` and writes `relevant=true|false` to `GITHUB_OUTPUT`; the `if`/`else` always writes a value.
- Real job: `if: ${{ always() && (needs.changes.outputs.relevant == 'true' || needs.changes.result != 'success') }}`.

Runtime-confirmed at the baseline on `push`: run `48060364609`, job `changes` concluded `skipped`, and the `api` job still ran and concluded `success`. The same on run `48060364545` for `app`. The `always()` clause is doing real work there: without it, a skipped dependency would skip the real job. Classification: VERIFIED — CI (the fail-closed path) plus VERIFIED — REPOSITORY (the condition).

### 8.2 The residual edge, as static inspection only

The real job keys on `needs.changes.outputs.relevant == 'true'`. If the detection step were ever skipped, renamed, or made to emit nothing while its job still concluded `success`, the output would be empty, the first branch of the `||` would be false, and `needs.changes.result` would be `success`, so the real job would be skipped and the check would pass without running the suite. The detection step always writes a value today, so this is fragility in the design, not a current defect.

Evidence levels, kept separate as required: the condition is VERIFIED — REPOSITORY; the fail-closed behaviour is VERIFIED — CI on `push`; the failure mode itself is **NOT VERIFIED through an actual run**, because no synthetic workflow was created and no workflow was modified to test it.

### 8.3 B. Intentional path-aware skips, with the actual matching rules

| Workflow | `push` paths filter | `pull_request` paths filter | Detection regex |
|---|---|---|---|
| `api` | `api/**`, `contracts/**`, `.github/workflows/api.yml` | none (all PRs trigger the workflow) | `^(api/\|contracts/\|\.github/workflows/api\.yml$)` |
| `app` | `app/**`, `contracts/**`, `.github/workflows/app.yml` | none (all PRs trigger the workflow) | `^(app/\|contracts/\|\.github/workflows/app\.yml$)` |

Consequences, stated from the rules themselves:

- `contracts/**` is in **both** scopes, so a contracts-only change sets `relevant=true` for both workflows and runs both suites.
- A pull request that touches only root-level files, `docs/**`, `ops/**`, `.github/workflows/outbox-sweep.yml`, or any workflow other than `api.yml`/`app.yml`, produces `relevant=false` for both workflows. Both real jobs are then skipped by design.
- GitHub treats a skipped required check as satisfied. Where the `api` and `app` checks are the required ones, such a pull request is mergeable without either test suite running. This is the current path-aware design, not a defect introduced here, and it is not authorization to change it.
- Enforcement state (which check names are required, and at what enforcement level) is **NOT VERIFIED**: `/repos/eng-hanysabry/multistore/branches/main/protection` returns HTTP 401 unauthenticated. That part is her record, not this document's evidence.

**A skipped job is not an executed test suite. A successful skipped check is not evidence that the API or App tests ran.**

### 8.4 C. What this pull request itself does

This file lives at `docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-08.md`, which matches neither `^(api/|contracts/|.github/workflows/api.yml$)` nor the app equivalent. That was recorded here as a prediction from the workflow rules before the pull request existed. It is now observed:

| Commit | Workflow | Run ID | Event | Run created | Job `changes` | Real job |
|---|---|---|---|---|---|---|
| `447d4494b006e4c7c3ce826b200bf1e88aa6b757` | `api` | `48098070407` | `pull_request` | 2026-12-08T15:48:25Z | `success`, started 15:48:28Z | `api` **skipped** |
| `447d4494b006e4c7c3ce826b200bf1e88aa6b757` | `app` | `48098070417` | `pull_request` | 2026-12-08T15:48:25Z | `success`, started 15:48:28Z | `app` **skipped** |
| `3fa4f6ffd397c6dd8fd90ebbea34b93a46a016ec` | `api` | `48100739934` | `pull_request` | 2026-12-08T16:01:32Z | `success`, started 16:01:36Z | `api` **skipped** |
| `3fa4f6ffd397c6dd8fd90ebbea34b93a46a016ec` | `app` | `48100740022` | `pull_request` | 2026-12-08T16:01:32Z | `success`, started 16:01:36Z | `app` **skipped** |

Classification: VERIFIED — CI at check level. The pull request was created 2026-12-08T15:48:17Z. The first pair of runs belongs to commit `447d4494b006e4c7c3ce826b200bf1e88aa6b757` and was created at 15:48:25Z, with the `changes` job starting at 15:48:28Z. The second pair belongs to commit `3fa4f6ffd397c6dd8fd90ebbea34b93a46a016ec` and was created at 16:01:32Z, with the `changes` job starting at 16:01:36Z. The creation time of a run is not the start time of its `changes` job, and neither is a test result.

**Scope of this table.** It is a bounded record of the first two pull request commit revisions, `447d4494b006e4c7c3ce826b200bf1e88aa6b757` and `3fa4f6ffd397c6dd8fd90ebbea34b93a46a016ec`. It is not an exhaustive run history for every later documentation commit on this branch. The runs for the two later revisions were checked separately, in the final read-only audit of 2026-12-08, and are not rows in this table: `cb8dfe0e0831d736b1f33b05149138ca23c2dba8` had `api` run `48108385024` and `app` run `48108385101`, and `947c46c0957c6a5b0940661cae41a5b7aa7046a1` had `api` run `48108908998` and `app` run `48108908950`. All four were `pull_request` runs on their own head commit, each concluded `success` at run level because its `changes` job concluded `success`, and each of the four real jobs is `skipped`. No API or App test executed on those documentation-only revisions, and a skipped job is not a test pass.

**Skipped is neither execution nor success.** The `api` and `app` jobs did not run, so neither suite ran, and neither job's outcome says anything about the tests. A skipped required check counts as satisfied for GitHub's mergeability, which is exactly the residual risk described in 8.3, and it is not a test result.

**Change detection succeeding is not a test run.** Both `changes` jobs concluded `success`, which means the detection step computed `relevant=false` correctly for a docs-only change. That is a fact about path matching, not about the API or App suites, and it is not evidence that any test ran or passed.

### 8.5 D. Restrictions honoured

`.github/workflows/api.yml`, `.github/workflows/app.yml` and `.github/workflows/outbox-sweep.yml` were not modified. Branch protection, required check names, rulesets and permissions were not read beyond the anonymous attempt described above, and were not changed. No workflow trigger, path filter or job was broadened or added. No synthetic workflow was created. No `workflow_dispatch` was executed.

---

## 9. Historical and documentation conflicts — NOT MODIFIED

Every item below is a documentation observation. Nothing was fixed, rewritten, backdated, deleted, closed, merged or otherwise modified. Where the current record is stale, the stale text stays and the conflict is recorded here.

### 9.1 A. The DI-2 row in the deferred-issues register is stale

`docs/DEFERRED_ISSUES.md` row DI-2 still reads: "**IMPLEMENTED — PENDING INDEPENDENT REVIEW AND MERGE.** Code, tests and documentation are on `wip/di2-branding-logo-lifecycle`; not merged, not reviewed, no gate closed."

Against that, at the baseline:

| Fact | Evidence | Classification |
|---|---|---|
| PR #10 merged | `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md:§13.4.1` records the merge commit `a2fc2132ddfe6d76f2e7836280cebe81efd30ce6`, parents `3cb839cfe38d0763a92e10e61437ad691c9ae4ba` and `0ba246d63a8865d97586fbdeffc1f63d52cf50ae` | VERIFIED — REPOSITORY |
| PR #10 merged at 2026-12-08T10:44:49Z | GitHub pull request list | VERIFIED — CI (public API) |
| A post-merge record was merged as PR #11 at 2026-12-08T11:41:06Z | GitHub pull request list; branch `docs/di2-post-merge-record` exists at `c72149e` | VERIFIED — CI (public API) |
| The branch the row names no longer exists | no `refs/heads/wip/di2-branding-logo-lifecycle` in the remote ref list | VERIFIED — REPOSITORY |

CONFLICTING EVIDENCE. The remediation document and the merge commit are the more current record. The stale row is identified, not edited.

### 9.2 B. PR #9 and the legacy branding debt

| Fact | Evidence | Classification |
|---|---|---|
| PR #9 is open, Draft, head `wip/backend-legacy-branding-debt`, base `main`, created 2026-12-07T14:08:29Z, never merged | GitHub pull request record | VERIFIED — CI (public API) |
| The branch tip is `5357db4521b429979fa27604421308740d37cb60` | remote ref list | VERIFIED — REPOSITORY |
| Both DI-2 documents are on `main`, not only on the branch | `docs/backend/BACKEND_LEGACY_BRANDING_DEBT.md` (175 lines) and `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md` exist at the baseline | VERIFIED — REPOSITORY |
| The branch version of `BACKEND_LEGACY_BRANDING_DEBT.md` is older than `main`'s | `git diff --numstat` from the baseline to the branch: 1 insertion, 21 deletions (`+1/−21`), so `main` is 21 lines ahead; the single line present only on the branch is `| Fix authorized | **No** |`, which `main` has since replaced | VERIFIED — REPOSITORY |
| The remediation document does not exist on the branch at all | `git cat-file` on the branch path fails | VERIFIED — REPOSITORY |

So PR #9 is fully superseded: nothing exists only on that branch that `main` lacks, apart from one superseded table row. Its closure and the branch deletion are GitHub writes that this authorization excludes, and neither was performed.

### 9.3 C. Two different meanings of D7 inside one file

`docs/ip7/IP7_plan.md`, section 2:

- Line 31: "D7/D8/D9/D11: no dashboard summary API, no reordering, no main image, no stock, no SKU, no bulk operations, no server-side search or paging." This is the Part 1 decision register numbering (decisions 7 to 11).
- Line 35: "… D7 Customer Profile DEFERRED."

The canonical D7 is Customer Profile, recorded in `docs/ip6/IP6_plan.md:86` ("D7 Customer Profile | Deferred. No `/me` or profile endpoints or profile UI now.") and restated in the IP-7 closures. The collision is naming only, and it means D7 must not be counted twice. CONFLICTING EVIDENCE (naming). Neither line was edited, and no D7 work was started.

### 9.4 D. The section 22 and section 23 snapshot against current evidence

The section 22.1 gate table and the whole section 23 register are dated 25 Nov 2026. Section 23's totals line reads "Implemented: 0. Executed: 0. Passed: 0", and every STM row reads Implemented: No, Executed: No, Passed: No, Evidence: None.

At the baseline, the API suite contains 49 spec files under `api/test` and the `api` job runs them on every push to `main` (section 3.5). The register is therefore stale as a description of the repository. CONFLICTING EVIDENCE (register versus repository and CI). The register was not edited; the proposal in section 6 is not applied.

### 9.5 E. Section 19 status text against sections 17.1 and 17.2

| Record | Text | Classification |
|---|---|---|
| Spec section 19 header | "**Status of this section: PROPOSED (P-2).** … Nothing here is approved" | VERIFIED — REPOSITORY |
| Spec section 19.3 table header | "Step-up (D3, OPEN)" | VERIFIED — REPOSITORY |
| Spec section 17.1, row D3 | "**DECIDED**", option A, fresh password re-entry, 5-minute window, "Built in IP-8" | VERIFIED — REPOSITORY |
| Spec section 17.2, row P-2 | "**DECIDED**", option B, guarded Super Admin area in the Flutter app | VERIFIED — REPOSITORY |

Both decisions are recorded as DECIDED in section 17 while section 19 still describes itself as unapproved and its column as open. CONFLICTING EVIDENCE inside one document. The decisions are real; the section text was never reconciled. Recorded only; no IP-8 work was started and no IP-8 plan was written.

### 9.6 F. The IP-9 deliverable line against the hosting amendment

Spec section 21.2, IP-9 deliverables, includes "load check on Render Free". Section 10.6a, "Hosting amendment A-IP3 (26 Nov 2026): Vercel Hobby plus GitHub Actions (supersedes the Render Free choice for the pilot)", replaces that host, and the section 22.1 G-02 row already records "host changed to Vercel Hobby, 10.6a". CONFLICTING EVIDENCE. The stale line was not edited.

### 9.7 G. M7 risk acceptance and the M8 stop state against the merged history

| Record | Text or fact | Classification |
|---|---|---|
| `docs/ip7/IP7_M7_closure.md:49-51` | M7-R-01, M7-R-02 and M7-R-06 "ACCEPTED for this merge … NOT fixed here" | VERIFIED — REPOSITORY |
| `docs/backend/BACKEND_MEDIA_LIFECYCLE_INTEGRITY.md:§16.3` | the same three risks marked "FIXED - LOCAL POSTGRESQL INTEGRATION EVIDENCE" (PostgreSQL 17.5), and the file states that CI-level evidence is not claimed there | VERIFIED — REPOSITORY |
| PR #8 merged | 2026-12-07T13:43:35Z, head `wip/backend-media-lifecycle-integrity` | VERIFIED — CI (public API) |
| `docs/ip7/IP7_M8_closure.md:§9` | "Draft PR #7 open, not converted, not merged" | VERIFIED — REPOSITORY |
| PR #7 merged | 2026-12-05T20:50:58Z | VERIFIED — CI (public API) |

CONFLICTING EVIDENCE on both counts. The closures predate the merges; the fix evidence is local-PostgreSQL level, which is a lower level than CI. Recorded only.

### 9.8 H. Conflicts found during this bounded investigation

| Conflict | Detail | Classification |
|---|---|---|
| Test count for the STM-22 scope | Three documents state 19 (13 unit + 6 RLS); the baseline has 18 unit + 6 RLS, because commit `b3846a7` added five unit cases on 2026-12-03. See 5.4. | CONFLICTING EVIDENCE |
| DI-1 run count and cadence | `docs/DEFERRED_ISSUES.md` row DI-1 says zero scheduled runs were observed; 30 scheduled runs exist. The prior report said 31 scheduled runs and a 5.3 to 13.8 hour range; the metadata says 30 scheduled runs and a 4.71 to 25.98 hour range. See 7.5. | CONFLICTING EVIDENCE |
| Cadence wording | `docs/deploy.md:22` and the workflow header say "every 5 minutes"; observed intervals are 4.71 to 25.98 hours. See 7.3. | CONFLICTING EVIDENCE |
| STM-22 label capitalisation | `IP7_M8_closure.md:§7` writes "VERIFIED — Local Evidence Only"; the canonical record writes "VERIFIED — LOCAL EVIDENCE ONLY". See 5.3. | CONFLICTING EVIDENCE (wording only) |

None of these was corrected in any document.

---

## 10. Open evidence gaps and external dependencies

| # | Gap | Why it is unavailable | Consequence for this document | Classification |
|---|---|---|---|---|
| 1 | Per-test CI results for the 24 STM-22 cases and the 8 STM-24 cases | The logs endpoint returns 403 unauthenticated; the command runs without `--verbose`; the repository's own saved logs are aggregate-only | Per-test pass is not claimed anywhere; section 3 and section 4 state job-level and step-level evidence only | NOT VERIFIED |
| 2 | A named reviewer sign-off for G-16 or G-12 | Requires her review; no name, signature, timestamp or acceptance exists in the repository | No reviewer is named, and none is invented | NOT VERIFIED |
| 3 | Which check names are required, and the branch-protection enforcement level | `/branches/main/protection` returns 401 unauthenticated | The path-aware skip is described from the workflow rules, and its enforcement effect is not claimed | NOT VERIFIED |
| 4 | Whether the outbox sweep is currently configured, and whether the drain executes | Run logs 403; the job exits 0 when unconfigured | DI-1's central question stays open; a green run is explicitly not treated as proof of a drain | NOT VERIFIED |
| 5 | A client-side or DOM rendering test | The Flutter client has no HTML surface, so no DOM test exists to find | Recorded as NOT FOUND IN REPO as a DOM test, with the three app-level `javascript:` link tests recorded separately | NOT FOUND IN REPO / VERIFIED — REPOSITORY for the adjacent tests |
| 6 | Any independent reproduction of the local evidence | Local-only evidence by definition | STM-22 stays VERIFIED — LOCAL EVIDENCE ONLY | unchanged |
| 7 | G-21 backup restore rehearsal against a real second Supabase project, and G-22 secret rotation rehearsal | Requires a second project, deployment and rotations, all outside this authorization | Not attempted; no gate touched | NOT VERIFIED, external dependency |
| 8 | Production behaviour of any control | No production access permitted or attempted | Nothing in this document claims production verification | NOT VERIFIED |

Nothing in this document requires Production, Live Supabase, a second project, a deployment, or any secret.

---

## 11. Explicit non-closure and non-approval statement

1. **No gate was closed or changed.** G-16 stays **OPEN**. G-12 stays **OPEN**. G-21, G-22 and every other gate are untouched. No gate was moved to PASSED, IMPLEMENTED, CLOSED or any equivalent.
2. **No debt status changed.** DI-1 stays DEFERRED. DI-2's register row was not edited. D7's deferral was not touched.
3. **STM-22 is unchanged:** VERIFIED — LOCAL EVIDENCE ONLY. It was not upgraded, and the green CI run at the baseline was not used to upgrade it.
4. **No evidence was approved.** This document prepares evidence for a future review. It does not perform that review.
5. **No reviewer is named.** No signature, timestamp or acceptance was invented for anyone.
6. **No section 23 entry was applied.** The proposed rows in section 6 are marked NOT APPLIED and the specification file was not modified.
7. **No implementation was started.** No DI-1 investigation, no G-12 Auth throttling, no IP-8 plan or code, no IP-9 work, no M9 definition, no D7 change.
8. **No historical record was corrected.** Every conflict in section 9 is recorded with its evidence and left in place.
9. **Nothing was merged.** The pull request that carries this file is a Draft, it is not converted to Ready, and it is not merged.

---

## Appendix A. Evidence sources consulted

**Repository paths read at `fade5c690f48bda09c5b82c1e7afc6d530ac99f2`:**

- `.github/workflows/api.yml`, `.github/workflows/app.yml`, `.github/workflows/outbox-sweep.yml`
- `api/jest.config.js`, `api/package.json`
- `api/test/unit/field-policies.spec.ts`, `api/test/rls/stm22.rls.spec.ts`, `api/test/rls/public-catalog-rate-limit.rls.spec.ts`
- `api/src/common/validation/field-policies.ts`, `api/src/common/http/public-throttler.guard.ts`, `api/src/common/http/throttler-error.filter.ts`, `api/src/common/config/app-config.ts`
- `api/src/modules/catalog/catalog.module.ts`, `api/src/modules/catalog/presentation/public-catalog.controller.ts`, `api/src/modules/branding/presentation/public-branding.controller.ts`, `api/src/modules/auth/auth.module.ts`
- `app/test/features/branding/domain/contact_links_test.dart`, `app/test/features/merchant_contact/domain/merchant_contact_domain_test.dart`, `app/test/features/merchant_access/merchant_routing_test.dart`, and a search of `app/lib` for HTML rendering
- `docs/spec/MultiStore_Final_Technical_Document_v4.9.md` (sections 8.8 STM-22 and STM-24, 10.6a, 17.1, 17.2, 19, 19.2, 19.3, 21.2, 22.1, 23, 23.1, 23.2, 23.3)
- `docs/DEFERRED_ISSUES.md`, `docs/deploy.md`, `docs/ip6/IP6_plan.md`, `docs/ip7/IP7_plan.md`, `docs/ip7/IP7_M7_closure.md`, `docs/ip7/IP7_M8_closure.md`, `docs/ip7/IP7_M8_release_requirements.md`, `docs/ip5/IP5_step9_notes.md`
- `docs/evidence/ip5/IP5_acceptance_evidence.md`, `docs/evidence/ip6/IP6_minibatch_evidence.md`, `docs/evidence/ci_logs/api_main_45643767866.txt`
- `docs/backend/BACKEND_LEGACY_BRANDING_DEBT.md`, `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md`, `docs/backend/BACKEND_MEDIA_LIFECYCLE_INTEGRITY.md`

**Git history and refs:** `git ls-remote` (branches and pull request refs), `git log`/`git show` for `d333f3b5b5bdbbab178fd47cd391ef51edfbf0cf`, `b3846a7ac953a23242c2999903b9d5b15f5bb011`, `a2fc2132ddfe6d76f2e7836280cebe81efd30ce6`, and `git diff` of `origin/wip/backend-legacy-branding-debt` against the baseline.

**GitHub records read anonymously (no credential):**

- Runs on the baseline: `48060364609` (api), `48060364545` (app), `48062573256` (outbox-sweep)
- `outbox-sweep` workflow run list (31 runs, 2026-11-26 to 2026-12-08)
- Pull requests #1 to #12 states and merge times; PR #9 detail
- `.../actions/runs/{id}/logs` (403) and `/branches/main/protection` (401)

**Supporting context, level 5 of the hierarchy:** the prior roadmap review dated 2026-12-08, used only to identify what to recheck. Where it disagreed with the repository, the repository won and the difference is in Appendix B.

---

## Appendix B. Corrections to the prior roadmap review (2026-12-08)

The prior review is supporting context, not evidence. Every material claim was rechecked. Where it disagreed with the repository at the baseline, the repository wins.

| Prior claim | Recheck result | Correction |
|---|---|---|
| "19 tests: 13 unit + 6 API/RLS" for STM-22 | 18 unit + 6 RLS at the baseline | Corrected. The 13/6 split was accurate when the IP-6 evidence was written (commit `d333f3b`); `b3846a7` added five unit cases on 2026-12-03. |
| "31 scheduled runs" for outbox-sweep | 30 `schedule` runs plus 1 `workflow_dispatch` | Corrected. |
| "Observed gaps approximately 5.3 to 13.8 hours" | 4.71 to 25.98 hours, median 8.73 | Corrected. The longest gap was understated. |
| Public-catalog rate-limit tests: 8 | 8 | Confirmed. |
| `auth.module.ts` has no throttler dependency | Confirmed, module comment lines 27-32 | Confirmed. |
| Branch protection rule `87553946` not readable (401) | 401 confirmed | Confirmed as NOT VERIFIED. |
| PR #9 open, Draft, superseded | Open, Draft, and nothing unique on the branch except one superseded row | Confirmed, with the diff detail added. |
| Section 23 frozen at 25 Nov with "Implemented: 0" | Confirmed verbatim | Confirmed. |
| Section 19 still says PROPOSED and D3 OPEN while 17.1/17.2 decide both | Confirmed verbatim | Confirmed. |
| IP-9 "load check on Render Free" stale against 10.6a | Confirmed | Confirmed. |
| M9 not defined anywhere | Confirmed: the only occurrence is `IP7_M8_closure.md:54`, and the IP-7 plan ends at M8 | Confirmed as NOT FOUND IN REPO; no scope invented. |
| "No client-side/DOM rendering test identified" | No DOM test, and the client has no HTML surface; three app-level `javascript:` link tests do exist | Refined, with file paths and line numbers. |
| D7 has two meanings inside `IP7_plan.md` | Confirmed: line 31 (Part 1 decisions) and line 35 (Customer Profile) | Confirmed. |

The prior review's recommendations, rankings and proposed next authorizations are hers to weigh. This document does not adopt them.

---

## Appendix C. Method and reproducibility

**Test recount.**

```
grep -cE '^\s*(it|test)(\.each)?\s*\(' api/test/unit/field-policies.spec.ts            # 18
grep -cE '^\s*(it|test)(\.each)?\s*\(' api/test/rls/stm22.rls.spec.ts                  # 6
grep -cE '^\s*(it|test)(\.each)?\s*\(' api/test/rls/public-catalog-rate-limit.rls.spec.ts  # 8
grep -nE '\.(skip|only|todo)' <each file>                                             # no matches
git log --follow -- api/test/unit/field-policies.spec.ts                              # b3846a7, d333f3b
```

**CI metadata.**

```
curl -sS "https://api.github.com/repos/eng-hanysabry/multistore/actions/runs?head_sha=fade5c690f48bda09c5b82c1e7afc6d530ac99f2"
curl -sS "https://api.github.com/repos/eng-hanysabry/multistore/actions/workflows/outbox-sweep.yml/runs?per_page=100"
curl -sS "https://api.github.com/repos/eng-hanysabry/multistore/actions/runs/48060364609/jobs"
curl -sS -o /dev/null -w '%{http_code}' "https://api.github.com/repos/eng-hanysabry/multistore/actions/runs/48060364609/logs"   # 403
curl -sS -o /dev/null -w '%{http_code}' "https://api.github.com/repos/eng-hanysabry/multistore/branches/main/protection"        # 401
```

**Interval statistics.** The 29 intervals between the 30 scheduled `created_at` values, computed in Python from the run list above: minimum 4.71 h, median 8.73 h, mean 9.69 h, maximum 25.98 h.

**Everything else** was read directly from the files at the baseline commit with `git show <sha>:<path>` or from the checkout, and line numbers quoted in this document are line numbers in those files at that commit.

---

## Appendix D. Validation performed before creating the Draft pull request

Every check was run against the branch that carries this file, compared with the verified baseline `fade5c690f48bda09c5b82c1e7afc6d530ac99f2`.

| # | Check | Command used | Result |
|---|---|---|---|
| 1 | Inspect the complete diff | `git diff --stat fade5c69..HEAD`, `git diff --name-status fade5c69..HEAD` | One path, one status letter |
| 2 | Exactly one newly created file | `git diff --name-status` | `A docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-08.md` and nothing else |
| 3 | The file is under `docs/**` | path check | `docs/evidence/gates/…` |
| 4 | No existing file was modified | `git diff --name-status --diff-filter=M` | empty |
| 5 | No file outside `docs/**` changed | `git diff --name-only fade5c69..HEAD \| grep -vE '^docs/'` | 0 lines |
| 6 | No gate or debt status was changed | the diff contains only this new file; no register, closure, plan or debt file appears in it | confirmed |
| 7 | No code, test, workflow, contract, migration, configuration, lockfile or deployment file changed | same path check: `api/**`, `app/**`, `contracts/**`, `.github/**`, `ops/**` all absent from the diff | confirmed |
| 8 | The proposed section 23 entries are clearly marked NOT APPLIED | section 6 title and section 6.8 | confirmed, 6 lines containing NOT APPLIED (7 literal occurrences) in the file |
| 9 | STM-22 retains `VERIFIED — LOCAL EVIDENCE ONLY` | section 5.1 and section 11 item 3 | confirmed, exact string present |
| 10 | Every per-test result not supported by accessible evidence remains NOT VERIFIED | sections 3.7, 4.5, 10 | confirmed |
| 11 | No unsupported claim of gate closure or reviewer approval | sections 6.8, 11 items 1 to 5 | confirmed: no gate marked PASSED, no reviewer named |
| 12 | DI-1 and CI Hardening are documented as follow-ups only | sections 7 and 8 | confirmed: no dispatch, no workflow change, no recommendation applied |
| 13 | Historical conflicts are documented but not corrected | section 9 | confirmed: every item names its source and states that it was not edited |

No deployment workflow was run or triggered, and no production or external environment check was performed.

**On this pull request's own CI.** The only change is one file under `docs/`. Both workflows ran their `changes` job successfully and skipped the real job, on both commits: `api` run `48098070407` and `app` run `48098070417` on `447d4494`, then `api` run `48100739934` and `app` run `48100740022` on `3fa4f6ff`, all `pull_request`, with the `api` and `app` jobs `skipped`. Section 8.4 records the detail, including the run creation times. A skipped job is not a test execution result, and it is not evidence that either suite ran.

**Refinement commit (second commit on the same branch, 2026-12-08).** After her refinement authorization (Telegram 79671324 and 79671339), the same single file was updated again and committed to the same branch. Preflight before editing: branch `docs/gate-evidence-reconciliation` at `447d4494b006e4c7c3ce826b200bf1e88aa6b757`, based on `fade5c690f48bda09c5b82c1e7afc6d530ac99f2`, one commit ahead of it, working tree clean, pull request #13 still Draft and targeting `main`. Validation after editing: the diff of the refinement commit contains this one file only, no other path is modified, staged or included, and no gate, debt or STM-22 status changed.

**Review-fix commit (third commit on the same branch, 2026-12-08).** After the independent review and her authorization (Telegram 79862444 and 79862446), the same single file was updated once more to apply findings F-01 to F-11. Preflight before editing: branch `docs/gate-evidence-reconciliation` at `3fa4f6ffd397c6dd8fd90ebbea34b93a46a016ec`, based on `fade5c690f48bda09c5b82c1e7afc6d530ac99f2`, working tree clean, pull request #13 open, Draft, targeting `main`, not merged. Validation after editing: the diff of this commit contains this one file only, and no gate, debt or STM-22 status changed.

---

## Appendix E. Integrity and change-budget confirmation

| Statement | Result |
|---|---|
| Exactly one new documentation file was created | Confirmed: `docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-08.md` |
| No existing file was edited | Confirmed |
| No file outside `docs/**` was changed | Confirmed |
| No code, tests, workflows, contracts, migrations, configuration or lockfiles were modified | Confirmed |
| No gate or debt status was changed | Confirmed |
| No pull request was converted to Ready or merged | Confirmed: the pull request was created as a Draft and left as a Draft |
| No other pull request, issue, comment, branch or worktree was changed or deleted | Confirmed: no other write of any kind was made. PR #9 was read only. |
| No branch protection, GitHub permission or ruleset was changed | Confirmed: protection could not even be read (401), and nothing was written |
| No `workflow_dispatch` was executed | Confirmed |
| No Production, Live Supabase or second project was accessed | Confirmed |
| No secret, token, credential or private configuration value was requested, retrieved, printed or stored | Confirmed: every GitHub read was anonymous; no vault entry was read; no token was requested from anyone |
| No IP-8, IP-9, M9 or D7 work was started | Confirmed |
| DI-1 and G-12 implementation remain outside this authorization | Confirmed: neither was started |

The branch and the Draft pull request were created through her already signed-in GitHub session in the cloud browser, as she required. If any statement above could not be verified, it is labelled NOT VERIFIED rather than claimed as success; none of them had to be.
