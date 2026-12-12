# Release Gate Sign-Off Register

Status: **initial register**. **G-16** and **G-23** are populated. G-16 carries a sign-off; G-23 carries a
designated reviewer and **no sign-off**. No other gate has been reviewed, assessed or signed off through this
file, and this file does not change any status recorded in the requirements baseline or in
`docs/DEFERRED_ISSUES.md`.

Prepared 11 December 2026 against branch `feat/ip8-admin-foundation`, evidence head
`0b17941c4741468778c42f0f0a28e8483b1bbe6b`.

Environment status, updated 2026-12-12 (documentation only; no entry, status or sign-off below
changes): the branch head at the time of this update is
`728c3d9c62595eb52755cc9cab8f520a128eb8f3`, and it is on the remote. The evidence heads named in
the G-16 and G-23 entries are unchanged and remain the heads their evidence was produced on. The
commits after those heads (`29dfb8a`, `4da2259`, `ef5d26d`, `728c3d9`) are recorded in
`docs/ip8/IP8_final_test_report.md` section 0 and in
`docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-09_IP8.md` section 6. Nothing in this
file has been verified in a deployed environment.

---

## 1. Purpose and authority

This register is the place where a named reviewer records a release-gate sign-off decision together
with the evidence that supports it.

It carries no authority of its own. The acceptance criteria for every gate live in the requirements
baseline, `docs/spec/MultiStore_Final_Technical_Document_v4.9.md`:

- **Section 22.1**, the gate table, states each gate's level, what it blocks and the evidence it
  requires.
- **Section 8.8** defines the STM test items that the gates refer to.
- **Section 23**, "Test status register", is the baseline's own register, including section 23.3 on
  how to update it.

This file **references** those sections. It does not replace them, restate their criteria as its own,
or move any gate to PASSED. Where this file and the baseline disagree, the baseline wins.

A gate is PASSED only when the evidence rule in section 22.1 (line 1860) is satisfied: the commit
identifier, the CI run identifier or report file, the environment, the date, and the person who
reviewed it, all recorded. Until a named reviewer signs, the gate's recorded status is whatever the
baseline records, which for the gates with evidence is OPEN with `AVAILABLE EVIDENCE — PENDING
SIGN-OFF`. G-16 is the one exception to that sentence today: it carries a named sign-off and still
reads NOT PASSED, because a sign-off is not a pass and the baseline's section 23 row is unchanged.

## 2. Relationship to the requirements baseline

| Item | Value |
| --- | --- |
| Baseline path | `docs/spec/MultiStore_Final_Technical_Document_v4.9.md` |
| Baseline state at the evidence head | Unmodified at the evidence head, as recorded when this register was created: blob `4435969c7888dd49b8ef1c8fae1332ff63ca0cc3`, 210,296 bytes, and not in the diff between the branch base `fd7ad50` and this register's head at that time. That statement is kept as the historical record and is no longer the current state of the branch: a later local, unpushed commit `b888b4bcf9ed785b9f598f6741b55e8df4644156` (11 December 2026, parent `8f4a3013e5a8337e6b0e556f49ff083c23bc82a5`) changes the section 23 STM-22 row, taking the file to blob `cbe704397d8924d91bef0c5d8cb608ce90e29014`, 210,664 bytes. That commit is local only and is not on the remote, where branch head `8f4a3013` still carries the baseline at blob `4435969c`. See the change log entry for 2026-12-11 |
| What this register adds | An independent record of gate evidence and sign-off decisions, kept outside the baseline so the baseline does not have to be edited to record a sign-off |
| What this register cannot do | Change a criterion, change a gate status in the baseline, or sign on anyone's behalf |

## 3. Status definitions

**Gate status.** The values used here are the baseline's.

| Value | Meaning |
| --- | --- |
| `OPEN` | The baseline's gate table records the gate as not passed. This is the baseline's current value for G-16. |
| `AVAILABLE EVIDENCE — PENDING SIGN-OFF` | Evidence exists in the repository and has been inspected, and a named reviewer has not yet signed it. It is not PASSED. |
| `PASSED` | Evidence recorded per section 22.1's rule, reviewed and signed by a named reviewer. Nothing in this register is PASSED. |

**Evidence classification.** Used per row, never merged.

| Value | Meaning |
| --- | --- |
| `VERIFIED, LOCAL EVIDENCE ONLY` | The evidence was produced locally or in CI, was inspected, and is not production verification. |
| `CI PASS` | The named CI job executed and succeeded. |
| `PARTIAL` | Part of the claim holds and part does not; the split is stated. |
| `NOT RUN` | Not executed, with the reason. |
| `REPORTED — NOT INDEPENDENTLY VERIFIED` | Taken from a repository document or an earlier report and not re-derived. |

**CI job outcome.** Three outcomes, never collapsed.

| Value | Meaning |
| --- | --- |
| `EXECUTED — SUCCESS` | The job ran and concluded success. |
| `SKIPPED` | The job did not run, for example because a path filter found no relevant change. A skipped job is never reported as PASS. |
| `FAILED` | The job ran and failed. |

A missing piece of evidence is never classified PASS, and nothing in this register upgrades a PARTIAL
or a NOT RUN.

---

## 4. Register entries

| Field | G-16 |
| --- | --- |
| Gate ID | **G-16** |
| Gate title | P1 XSS defenses, STM-22 |
| Recorded status | **NOT PASSED**. The baseline gate table records the gate as `OPEN`. Evidence is available, and a formal sign-off limited to local and CI evidence was given on 2026-12-11 by Hany Sabry. The gate is still not PASSED, because the baseline's own rules for PASSED are not yet satisfied: see the sign-off status below and section 23.3 rule 5 |
| Acceptance criteria reference | Baseline section 22.1, gate table row G-16 (line 1881): level P1, blocks "Enabling catalog and branding content", required evidence "Encoding and URL tests passed". Test definition: baseline section 8.8, STM-22 (line 1131). Priority restatement: section 8.9 (line 1179), which also requires re-review if rich HTML is ever allowed. Decision D6 (line 1596) fixed plain text only for Phase 1, which keeps STM-22 as written |
| Evidence commit SHA | `0b17941c4741468778c42f0f0a28e8483b1bbe6b` (branch `feat/ip8-admin-foundation`) |
| CI workflow / run | Workflow `api` (`.github/workflows/api.yml`), run `48836013170`, event `pull_request`, conclusion `success`, started 2026-12-11T17:25:07Z, completed 2026-12-11T17:28:24Z |
| CI job result | Job `api`: `EXECUTED — SUCCESS`, 16 steps, 0 failed. Job `changes`: `EXECUTED — SUCCESS`, 5 steps, 0 failed |
| Relevant step evidence | Job `api`, step 12, "Unit, isolation and RLS tests with coverage gate": `success`. That step runs `npm run test:all`, which is the step that executes both Jest projects, `unit` and `rls` |
| Environment | GitHub Actions, `ubuntu-latest`, Node 24, PostgreSQL 16 service container. Not a production environment and not a deployed instance |
| Verification date | Evidence run 2026-12-11. Evidence records dated 2026-11-29, 2026-12-08 and 2026-12-09. Register prepared 2026-12-11 |
| Evidence file references | `api/test/unit/field-policies.spec.ts` (18 cases); `api/test/rls/stm22.rls.spec.ts` (6 cases); `docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-08.md` section 3, the G-16 evidence record; `docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-09_IP8.md` section 2, the recounted inventory; `docs/evidence/ip6/IP6_minibatch_evidence.md` section 1 and line 110, which record STM-22 as verified on local test evidence within its stated scope |
| Named reviewer | **Hany Sabry**, named by the user in her sign-off authorisation of 2026-12-11 |
| Sign-off status | **SIGNED** on 2026-12-11, scope limited to local and CI evidence. The gate status is deliberately left at NOT PASSED: the baseline's own rules for PASSED were not satisfied when the sign-off was given. At that time section 23's STM-22 row recorded Implemented: No, Executed: No, Passed: No, and that is still the state of the remote at commit `8f4a3013e5a8337e6b0e556f49ff083c23bc82a5`; section 23.3 rule 5 says a gate in 22.1 can be PASSED only when every test it depends on shows Passed there. Recording that entry meant editing the requirements baseline, which the sign-off batch did not do. After the sign-off, the local, unpushed commit `b888b4bcf9ed785b9f598f6741b55e8df4644156` changed that row to Implemented, Executed and Passed: Yes, and an uncommitted Phase 1 clarification then added the reflected-payload limitation to its Evidence cell. Neither changes this sign-off decision or the gate status, and neither is on the remote |
| Sign-off date | 2026-12-11 |
| Accepted limitations | Plain text only for Phase 1 (D6). No rich-HTML surface exists, so no HTML sanitizer is in scope, and STM-22 is assessed as written |
| Remaining limitations | Local and CI evidence only, never production-verified. CI exposes job and step results, not per-case results, so the 24 individual case outcomes are repository-reported rather than independently re-derived. If rich HTML is ever allowed, section 8.9 requires a re-review |

**Evidence commits and register commits are different things.** `0b17941c4741468778c42f0f0a28e8483b1bbe6b`
is the commit the G-16 evidence was produced on, and it is the only evidence commit cited in this
entry. The commits that create and update this register record this file; they are not evidence
commits, they change no test and no code, and they revalidate nothing.

### G-23 entry (added 2026-12-12, no sign-off)

| Field | G-23 |
| --- | --- |
| Gate ID | **G-23** |
| Gate title | Super Admin step-up (D3) and admin boundaries, ADM-01 to ADM-06 |
| Recorded status | **OPEN, NOT PASSED.** The baseline gate table records the gate as `OPEN` (section 22.1, line 1888). No sign-off exists. Hany Sabry is designated below as the reviewer for a future review, and a designation is not a review. The gate cannot pass while ADM-06 remains PARTIAL in section 23.2 (line 2006) and while the environment-dependent checks under Remaining limitations are outstanding |
| Acceptance criteria reference | Baseline section 22.1 row G-23 (line 1888): level P1, blocks "Enabling Super Admin sensitive operations", required evidence "Tests passed after D3 is decided". Test definitions: section 19.5, ADM-01 to ADM-06 (lines 1729-1734). Decision D3 (line 1593): fresh password re-entry in a 5-minute window, built in IP-8 |
| Evidence branch and head | Branch `feat/ip8-admin-foundation`. The evidence head for the CI runs below is `8f4a3013e5a8337e6b0e556f49ff083c23bc82a5`. The local branch head when this entry was written is `48929f55c6c45de3a05bb9e5f5d8639139af3c35`, which is not on the remote |
| CI workflow and runs | Workflow `api`, run `48876883022`, event `pull_request`, conclusion `success`, head `8f4a3013`, created 2026-12-11T21:13:05Z. Workflow `app`, run `48876883066`, conclusion `success`, same head |
| CI job result | Job `api`: `EXECUTED — SUCCESS`, including the unit, isolation and RLS tests with the coverage gate. Suite-level only: CI exposes no per-case results |
| Environment | GitHub Actions `ubuntu-latest`, Node 24, PostgreSQL 16 service container. Local re-execution on 2026-12-12 with Node 24.24.0 and PostgreSQL 16.16: unit 33 suites / 409 tests and rls 27 suites / 368 tests, all passing. No deployed or production environment was exercised |
| Supplemental local verification (2026-12-12) | Added 2026-12-12, kept separate from the historical result in the row above and not replacing it. Node 24.24.0, PostgreSQL 16.16, one environment for every run, from `api/` with `--selectProjects rls --runInBand`: `admin-http.rls.spec.ts` 15 of 15 passing (it includes the two ADM-01 cases added that day); the five Admin and rate-limit suites (`admin-http`, `admin-route-protection`, `admin-grants`, `auth-http-rate-limit`, `public-catalog-rate-limit`) 56 of 56 passing; `admin-tenant-cache.rls.spec.ts` 1 of 1 passing in 66.4 s, the 61-second wait case. The remaining RLS suites passed in separate invocations (`public-catalog.rls.spec.ts` and `tenancy-runner.rls.spec.ts`, 2 suites, 12 tests). The full RLS project did not complete in a single invocation because of the 115-second command time cap: 24 of 27 suites had passed with no failure when the run was stopped, and no single full-project total is claimed here. These are local runs, not CI, and not a deployed environment |
| Evidence file references | `docs/ip8/IP8_G23_evidence.md`; `docs/ip8/IP8_admin_module.md`; `docs/ip8/IP8_admin_route_protection.md`; `docs/ip8/IP8_STM24_evidence.md`; `docs/ip8/IP8_final_test_report.md` sections 1-4 and 7-8; `docs/ip8/IP8_security_review.md`. Tests: `api/test/unit/admin-audit-writer.spec.ts` (4 cases), `admin-route-protection.spec.ts` (11), `admin-rules.spec.ts` (10), `credential-isolation.spec.ts` (4), `api/test/rls/admin-grants.rls.spec.ts` (5), `admin-http.rls.spec.ts` (15), `admin-route-protection.rls.spec.ts` (9), `admin-tenant-cache.rls.spec.ts` (1) |
| Designated reviewer | **Hany Sabry**, designated on 2026-12-12 as the reviewer for a future G-23 review. Designation only: no review has been performed, and no name, signature or timestamp in this entry may be read as one |
| Sign-off status | **NOT SIGNED.** No reviewer has signed G-23 |
| Sign-off date | None |
| Accepted limitations | S7 (Gmail OAuth start) is an accepted, documented out-of-scope deferral under the user's decision of 10 December 2026: the operator script `scripts/gmail-authorize.ts` stays unchanged, and no Super Admin endpoint, OAuth callback, redirect allowlist or new OAuth architecture is added |
| Remaining limitations | ADM-06 is **PARTIAL**: the local case observes the stale response before the wait and a 404 after a 61-second wait, which shows the cache clears but does not establish the 60-second bound the requirement names, and it was not run against a deployed environment. The admin rate limiter is in-memory per process, not distributed. The proxy client-address header is unverified. No Flutter device or emulator run exists. Audit retention and partitioning are not addressed. CI is suite-level, so per-case outcomes are repository-reported rather than independently re-derived. Nothing here is production-verified |

**What this entry does not claim.** It does not claim G-23 is PASSED, closed or reviewed. It records
existing test evidence and outstanding environment-dependent verification, and it keeps the two
apart: the executed suites are evidence; the ADM-06 timing, the device run and the proxy header are
not.

---

## 5. G-16 evidence detail

### 5.1 Test inventory, verified by inspection

Counted at `0b17941c` by reading the two files and counting their test declarations.

| File | Cases | Size |
| --- | --- | --- |
| `api/test/unit/field-policies.spec.ts` | 18 | 8,263 bytes |
| `api/test/rls/stm22.rls.spec.ts` | 6 | 6,398 bytes |
| **Total** | **24** | |

Classification: `VERIFIED, LOCAL EVIDENCE ONLY`. The inventory is verified; the pass or fail of each
individual case is not, because CI reports at job and step level.

### 5.2 CI outcome, verified from the CI evidence

Workflow `api`, run `48836013170`, on `0b17941c`: `success`. Job `api`: 16 steps, 0 failed, including
step 12 "Unit, isolation and RLS tests with coverage gate". Job `changes`: 5 steps, 0 failed.

Classification: `CI PASS` for the job and step outcome. This is a job-level and step-level fact. It
is not a per-case result.

### 5.3 Repository-reported and not independently re-derived

The following come from the repository's own records and were not re-derived here:

- That each of the 24 cases passes, and the exact per-case outcome.
- The implementation claims in `docs/evidence/gates/GATE_EVIDENCE_RECONCILIATION_2026-12-08.md`
  section 3: per-field validators in `api/src/common/validation/field-policies.ts`, inert storage of
  merchant-editable text, JSON-only responses with no HTML templating, and rejection of bad URL
  schemes.

Classification: `REPORTED — NOT INDEPENDENTLY VERIFIED`.

### 5.4 What this entry does not claim

- It does not claim G-16 is PASSED or closed. The formal sign-off is recorded in the entry above as
  SIGNED on 2026-12-11, and a sign-off is not the same thing as the gate passing: the gate reads
  NOT PASSED, and when this was written the baseline's section 23 row had not been updated. That is still
  the state of the remote at `8f4a3013`; the local commit `b888b4b` and the uncommitted Phase 1 Evidence
  clarification that followed it are not on the remote.
- It does not claim the tests were re-run or revalidated by the documentation commit that adds this
  register. That commit changes a Markdown file under `docs/` and does not alter `api/**`, so it
  cannot revalidate API tests; any CI that runs after it is a separate result and is reported
  separately.
- It does not claim production verification of any kind.

### 5.5 Evidence basis, stated plainly

- The evidence rests on **local evidence and one successful CI run**: api workflow run
  `48836013170` on `0b17941c`.
- The **API CI job executed successfully** on that run: job `api`, 16 steps, 0 failed, including
  step 12 "Unit, isolation and RLS tests with coverage gate".
- The **inventory is 24 cases**: 18 in `api/test/unit/field-policies.spec.ts` and 6 in
  `api/test/rls/stm22.rls.spec.ts`, counted by inspection at the evidence head.
- This **establishes no production verification**. Nothing was run against a deployed instance.
- It **claims no independent case-by-case verification**. CI reports at job and step level, so the
  outcome of each of the 24 cases is repository-reported, not independently re-derived.
- The **Phase 1 plain-text-only limitation stays documented**: D6 decided plain text only, no
  rich-HTML surface exists, so no HTML sanitizer is in scope, and a re-review is required if rich
  HTML is ever allowed.

The sign-off itself is recorded in the entry above: SIGNED on 2026-12-11 by Hany Sabry. The gate reads
NOT PASSED. When this was written the baseline's section 23 STM-22 row had not yet been updated; the remote
at `8f4a3013` still shows it unchanged, while the local, unpushed commit `b888b4b` records it as Implemented,
Executed and Passed: Yes, with the reflected-payload limitation added by the uncommitted Phase 1
clarification that followed it.

---

## 6. Scope of this batch

- G-16 and G-23 are populated. G-23 has an entry with a designated reviewer and **no** sign-off: it has
  not been reviewed, assessed or signed off. G-12, G-21, G-22, DI-1 and DI-2 are **not** reviewed, assessed or signed off
  here, and nothing in this file should be read as evidence about them.
- The requirements baseline is not modified by this register.
- `docs/DEFERRED_ISSUES.md` is not modified by this register.
- No gate status in the baseline changes because this file exists.

---

## 7. Change log

| Date | Change |
| --- | --- |
| 2026-12-11 | Register created in commit `1c75ae17869f162f4384f53ddd6732a7814bb4ac` ("docs: add release gate sign-off register for G-16"), parent `0b17941c4741468778c42f0f0a28e8483b1bbe6b`, one file added. The G-16 entry prepared. No sign-off recorded; reviewer fields left empty pending the user's review |
| 2026-12-11 | Change log updated to record the register creation commit for traceability, and section 5.5 added to state the evidence basis explicitly. The evidence commit `0b17941c` and the CI run `48836013170` reference are unchanged, and G-16 remains `AVAILABLE EVIDENCE — PENDING SIGN-OFF` |
| 2026-12-11 | G-16 formal sign-off recorded, and the status cell's stale "no sign-off exists yet" wording replaced. Reviewer: Hany Sabry. Date: 2026-12-11. Sign-off status: SIGNED, scope limited to local and CI evidence. Gate status: **NOT PASSED**, pending the section 23 requirements. Evidence commit `0b17941c4741468778c42f0f0a28e8483b1bbe6b` and CI run `48836013170` unchanged |
| 2026-12-11 | Two stale statements corrected so the file speaks with one voice: section 5.4 no longer says the register does not claim a sign-off, and section 5.5 no longer says none of the evidence is a sign-off. Status is now stated consistently: sign-off **SIGNED**, gate **NOT PASSED**, baseline section 23 row not yet updated. Evidence commit and CI run unchanged |
| 2026-12-11 | Historical wording corrected without erasing it. The section 2 row said the baseline was "not in the diff"; that was true when this register was created and is no longer the current branch state, because a later local, unpushed commit `b888b4bcf9ed785b9f598f6741b55e8df4644156` changes the section 23 STM-22 row (baseline blob `4435969c` to `cbe70439`, 210,296 to 210,664 bytes). The row now records both the historical fact and the current local state. The sign-off decision, the gate status and every other field are unchanged; nothing was committed or pushed |
| 2026-12-12 | Three statements qualified so the file distinguishes the remote from the local working tree: the sign-off status row (section 4), the section 5.4 bullet and the section 5.5 closing each now say that the section 23 STM-22 row reading No describes the remote at `8f4a3013`, and record that the local, unpushed commit `b888b4bcf9ed785b9f598f6741b55e8df4644156` changed it to Implemented, Executed and Passed: Yes, followed by an uncommitted Phase 1 clarification of its Evidence cell. Historical meaning and chronology are preserved: the SIGNED decision of 2026-12-11 and the NOT PASSED gate status are unchanged, and nothing was committed or pushed |
| 2026-12-12 | G-23 entry added, with Hany Sabry designated as the reviewer for a future review and **no** sign-off recorded. Recorded status OPEN / NOT PASSED, because ADM-06 remains PARTIAL (the deployed 60-second measurement is outstanding) and the environment-dependent checks are open. The header status and the section 6 scope line were updated to match. The G-16 entry, its sign-off and its historical evidence are unchanged; nothing was pushed and no remote operation was performed |
