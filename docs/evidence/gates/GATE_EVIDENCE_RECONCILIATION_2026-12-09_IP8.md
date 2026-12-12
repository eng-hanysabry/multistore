# Gate evidence reconciliation, IP-8 pass (2026-12-09)

This addendum sits beside `GATE_EVIDENCE_RECONCILIATION_2026-12-08.md` and does not rewrite it.
It records what the IP-8 work on `feat/ip8-admin-foundation` adds to G-12, G-16 and G-23, what
it re-verified against the current tree, and what it deliberately does not close. The 2026-12-08
document stays the record of the earlier baseline.

Every figure below was recounted from source on 2026-12-09, and every executed result was run in
this environment (Node 24.24.0, PostgreSQL 16.16, RLS on). Where a historical figure and the
current tree disagree, both are shown.

## 1. G-12 (rate limiting, STM-24) — `AVAILABLE EVIDENCE — PENDING SIGN-OFF`

G-12 is **OPEN** in the spec's gate table and stays OPEN here. The historical report described
"approximately 80 tests: 31 policy, 30 guard, 19 HTTP and RLS". Recounted today:

| Group | File | Cases now | Historical | Executed |
| --- | --- | --- | --- | --- |
| Policy | `api/test/unit/auth-rate-limit-policy.spec.ts` | 31 | 31 | yes, in `npm test` |
| Guard | `api/test/unit/auth-throttler-guard.spec.ts` | **27** | 30 | yes, in `npm test` |
| HTTP and RLS | `api/test/rls/auth-http-rate-limit.rls.spec.ts` | 19 | 19 | yes, in `npm run test:rls` |
| **Total** | | **77** | ~80 | |

The guard group is 27, not 30. The three-case difference is a corrected count, not a regression:
no guard case was removed by IP-8, and the whole `unit` project passes (32 suites / 405 tests).

IP-8's contribution to G-12's scope is the admin endpoint half of STM-24: eight admin routes with
an explicit per-route policy, an identity bucket on the step-up route, a fail-closed fallback for
any admin route without a policy, and a live `429` with `Retry-After` that does not lock the
account. That detail is in `docs/ip8/IP8_STM24_evidence.md`.

Outstanding items the plan lists for G-12, each still open:

1. Section 23 register entry — not written.
2. User sign-off — none recorded, none invented.
3. Admin route coverage — **now available** (eight of eight routes, no exemptions).
4. The in-memory throttling limitation — documented, and the record states plainly that the
   limiter is per process and **not** a distributed or global limit across serverless instances.
5. Vercel proxy configuration and its assumptions — **not verified** in this pass.

CI: the `api` job provisions `postgres:16` and runs `npm run test:all` (both Jest projects), so
the RLS cases above do run in CI. On head `2c909f34b504786de4b0458d26f4e7af6e9dd6e7` the api job
succeeded: https://github.com/eng-hanysabry/multistore/actions/runs/48340287127

## 2. G-16 (XSS defenses, STM-22) — `AVAILABLE EVIDENCE — PENDING SIGN-OFF`

G-16 is **OPEN** and stays OPEN. The historical figures were "validators, 18 unit tests, 6 RLS
tests"; recounted today and unchanged:

| File | Cases | Executed |
| --- | --- | --- |
| `api/test/unit/field-policies.spec.ts` | 18 | yes, in `npm test` |
| `api/test/rls/stm22.rls.spec.ts` | 6 | yes, in `npm run test:rls` |

IP-8 does not change G-16's subject matter. What IP-8 adds that touches it: the admin audit view
never returns the stored `detail` payload, and the admin error envelope carries only
`{code, message, requestId}` with a stable reason instead of a server message, so no admin
response is a rendering vector. Those are related controls, not STM-22 evidence, and are not
counted as such.

Outstanding items the plan lists, each still open:

1. Section 23 register entry — not written.
2. Named test records — the case names are in the files; no signed record exists.
3. Per-test or sufficiently detailed CI evidence — CI is suite-level only.
4. User sign-off — none recorded.

## 3. G-23 (Super Admin step-up and admin boundaries) — `AVAILABLE EVIDENCE — PENDING SIGN-OFF`

G-23 is **OPEN** in the gate table and stays OPEN. The evidence record is
`docs/ip8/IP8_G23_evidence.md`: implemented functionality, code locations, test coverage per
ADM item, CI evidence, security controls, remaining limitations and the explicitly unverified
items. Summary of the ADM mapping:

- ADM-01, ADM-02, ADM-03, ADM-04, ADM-05 — evidenced, tests pass.
- ADM-06 — partial: the refusal after suspend is asserted, the 60-second bound is not measured.
- S7 is **not implemented** and is recorded as not implemented, not as done.

Two items G-23 needs and this pass cannot supply: a named reviewer sign-off and the section 23
register entry.

## 4. Other gates (plan 9.8) — statuses verified, none changed

Statuses read from the spec's gate table (section 22.1) on 2026-12-09. IP-8 closes none of them,
and nothing here is upgraded because IP-8's own tests pass.

| Gate | Table status today | What IP-8 changed about it |
| --- | --- | --- |
| G-01 | PASSED (IP-1, by the user's decision) | nothing |
| G-02, G-03 | OPEN | nothing |
| G-04 to G-11 (P0) | OPEN | nothing; IP-8 adds admin-side RLS tests but closes no P0 gate |
| G-12 | OPEN | admin half of STM-24 evidenced; still OPEN |
| G-13 to G-15 | OPEN | nothing |
| G-16 | OPEN | nothing (see section 2) |
| G-17 (CORS) | OPEN | nothing |
| G-18 (dependency audit and secrets scanning) | OPEN | nothing |
| G-19 (enumeration) | OPEN | nothing |
| G-20 (SSRF) | OPEN | nothing; no server-side fetch added by IP-8 |
| G-21 (second Supabase project, external restore) | OPEN | nothing; still a separate release blocker |
| G-22 (secret rotation rehearsal) | OPEN | nothing; still a separate release blocker |
| G-23 | OPEN | evidence assembled, pending sign-off |

S7's absence is recorded wherever it touches a gate: G-23's scope, the admin documentation
(`docs/ip8/IP8_admin_module.md`), the STM-24 route inventory and the PR body.

## 5. What this addendum does not do

It does not close a gate, does not invent a sign-off, does not claim a distributed rate limit,
and does not treat a skipped CI job as evidence. Where the record depends on local execution, it
says so.

## 6. Evidence added after this reconciliation (recorded 2026-12-12)

This reconciliation was written at the 2026-12-09 evidence head. Four commits have landed on the
branch since, and none of them is an acceptance event: they add implementation and tests, and no
gate status changes because of them.

| Commit | Scope actually delivered | Suites and cases touched | CI evidence |
| --- | --- | --- | --- |
| `29dfb8a` | C8 backend: `GET /me`, `PATCH /me`, migration `20261212120000_c8_profile_settings`, `ProfileController` rate-limit entries, STM-15/ADM-01 wording, STM-24 search correction, tenant-cache TTL documentation | `api/test/rls/profile-http.rls.spec.ts` (12 cases, new); `api/test/unit/auth-rate-limit-policy.spec.ts` expectations | api run `48955694914` success. The app run for this commit (`48955694906`) was still in progress at its last read and is superseded by the app run on `ef5d26d`. |
| `4da2259` | C8 Flutter half: `app/lib/features/profile/**`, `/t/:tenantCode/profile` route and guest guard, store-home entry point, 16 ARB keys in `en` and `ar`, 21 tests | `app/test/features/profile/{data,application,presentation}` | api run `48957399360` success; app run `48957399385` success |
| `ef5d26d` | Contract completeness: `ProfileController` and a stub `ProfileService` registered in `api/scripts/generate-openapi.ts`; `contracts/openapi.json` +112 lines, -0; new `api/test/unit/contract-profile-operations.spec.ts` (4 cases) | api unit project 810 tests in CI | api run `48960236441` success ("contract check: contracts/openapi.json is up to date"); app run `48960236422` success (1245 tests, coverage 92.15%) |
| `728c3d9` | Tenant-cache hardening: fixed quotas (7,500 / 2,500 / 10,000), FIFO eviction per category, sweep-on-write, epoch guard against a stale write; `CACHE_TTL_MS` unchanged at 30,000 | `api/test/unit/tenant-resolver-cache.spec.ts` 5 to 24 cases; `api/test/rls/admin-tenant-cache.rls.spec.ts` unchanged and green | api run `48963281761` success (63 suites / 829 tests, coverage 96.45%, ADM-06 RLS suite PASS); app run `48963281767` success |

What this changes for the gates above: nothing. G-12, G-16, G-21, G-22 and G-23 keep the statuses
recorded in section 4, and G-16 keeps its sign-off without becoming passed. ADM-06 gains the
two-instance measurement recorded in `docs/ip8/IP8_G23_evidence.md` section 8; that evidence is CI
and local, not deployed.

Evidence still missing, unchanged by these commits: a timed 60,000 ms ADM-06 check against a
deployed environment; G-18 scans, secrets scan, CORS, HTTPS and headers on a deployed host; G-21
restore rehearsal; G-22 secret rotation rehearsal; the G-23 review and sign-off; S7, which stays an
approved deferral under the 2026-12-10 decision.

Superseded references, marked rather than rewritten: the case counts in
`docs/ip8/IP8_final_test_report.md` sections 1 to 4 and in section 1 of this document describe the
2026-12-09 head. The current numbers are in section 0 of that report at head `728c3d9`.

Traceability limitation, recorded rather than filled: there is no consolidated authoritative IP-8
plan document in the repository. The test report, the admin module documentation and this
reconciliation cite "the plan" by section (9.2, 10, 12, and the DoD in section 12), but no such
file exists under `docs/ip8/`. The requirement set those sections refer to is the baseline,
`docs/spec/MultiStore_Final_Technical_Document_v4.9.md`, which is present and is what the gates are
assessed against. I did not reconstruct or invent the plan; the gap is recorded here as an
outstanding documentation limitation.
