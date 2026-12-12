# G-23 reviewer package (evidence readiness)

**This is an evidence package, not an assessment.** It records what exists, where it is, and what is
missing. It contains no verdict, no recommendation to sign, and no signature. The assessment belongs
to the designated reviewer.

## 1. The gate, verbatim from the baseline

- Gate row: baseline section 22.1, line 1888 — *"G-23 | **New:** Super Admin step-up (D3) and admin
  boundaries, ADM-01 to ADM-06 | Enabling Super Admin sensitive operations | Tests passed after D3
  is decided | OPEN"*.
- Acceptance criteria: baseline section 19.5, lines 1729-1734 (ADM-01 to ADM-06), read with section
  19.3 (S1-S7, lines 1700-1706) and section 19.4 (boundaries, lines 1712-1723).
- Status as found: **OPEN / NOT PASSED / NOT SIGNED.** The register records Hany Sabry as the
  designated reviewer for a future review, with no review performed and no sign-off
  (`docs/evidence/gates/RELEASE_GATE_SIGNOFF_REGISTER.md:105-126`).

## 2. Status of the other things a reviewer will ask about

| Item | Status as found |
| --- | --- |
| G-16 | **SIGNED** (Hany Sabry, 2026-12-11) and **NOT PASSED**; the baseline row stays OPEN |
| PR #16 | open, Draft, unmerged, head `731667a0b80d0f862776c1e12f509661f2802aea` |
| Evidence head for code and tests | `728c3d9c62595eb52755cc9cab8f520a128eb8f3` |
| Evidence head for documentation | `a3289a7` (evidence alignment) and `731667a` (Flutter notes line) |
| Deployed evidence | none for any requirement |

A documentation-only head ran CI as well; that is not evidence about the documentation and is not
offered as any. CI did not run the code at `a3289a7` or `731667a` in any sense that changes the code
evidence, which belongs to `728c3d9`.

## 3. ADM-01 to ADM-06, per requirement

| Requirement | Verified, and where | Not verified or partial | Evidence head | CI run inspected | Deployed evidence | Known limitations |
| --- | --- | --- | --- | --- | --- | --- |
| ADM-01 (line 1729) — every S1-S7 operation rejects Guest, Customer, Merchant and a forged SUPER_ADMIN claim; 401 unauthenticated, 403 authenticated without database-backed authority | `api/test/rls/admin-route-protection.rls.spec.ts`: "refuses every route without a token, with a token that is not a Super Admin, and admits a Super Admin"; `api/test/rls/admin-http.rls.spec.ts`: "a verified non-admin token is 403 on every admin route, and each refusal is audited", plus the two ADM-01 access cases added in `3e10075` | No external or third-party token was exercised; the forged-claim case is the guard's database re-check | `728c3d9` | api `48963281761` (whole job success; suite-level visibility) | none | Case names are from the files, not re-derived line by line in this package |
| ADM-02 (1730) — tenant parameter validated server-side; ignored and rejected on non-admin routes | `admin-route-protection.rls.spec.ts`: "refuses an unknown tenant id with 404 and audits the refusal, rather than leaking another tenant"; "refuses a malformed tenant id as a validation error, not a 500, once step-up is satisfied" | Non-admin routes are covered by the wider isolation suites rather than one named case per route | `728c3d9` | same | none | 404 concealment is an 8.3 property and is evidenced there |
| ADM-03 (1731) — exactly one audit row per call, accepted or rejected, with actor, tenant, operation, time | `admin-http.rls.spec.ts`: "a malformed body is 400 and still audited as REJECTED (ADM-03)"; the FAILED-row and audit-failure cases; `admin-route-protection.rls.spec.ts`: "audits every refusal it made, and never writes an ALLOWED row for one"; `api/test/unit/admin-audit-writer.spec.ts` (4 cases) | "Exactly one" is asserted per scenario, not exhaustively across every route and body combination | `728c3d9` | same | none | Redaction of secrets in audit rows is asserted by unit cases, not by a deployed log inspection |
| ADM-04 (1732) — S3 and S4 refused without a fresh step-up | `admin-route-protection.rls.spec.ts`: "refuses a missing step-up and an expired step-up on the routes that require one"; `admin-http.rls.spec.ts`: "S3 needs step-up: 403 STEP_UP_REQUIRED, then the same call succeeds after the password"; "a step-up is bound to the session that earned it, not to the account" | Clock skew between instances is not modelled | `728c3d9` | same | none | The five-minute window is an implementation choice the baseline leaves open |
| ADM-05 (1733) — the admin role has no grant on password hashes, tokens, codes or credentials | Migration `api/prisma/migrations/20261209190000_ip8_admin_least_privilege`; `api/test/rls/admin-grants.rls.spec.ts` (5 cases, including `42501` on a refused delete and unreadable tables); `api/test/unit/credential-isolation.spec.ts` | Verified against the migration and the CI database, not against a deployed database's role | `728c3d9` | same | none | A deployed grants snapshot would be needed to close this in production |
| ADM-06 (1734) — 404 within 60,000 ms after a committed suspension, across instances, whatever the cache warm time; expired entries never served on failure | `api/test/rls/admin-tenant-cache.rls.spec.ts` (7 cases): immediate 404 on the serving instance for Guest and Customer, second instance bounded by the 30 s TTL (30,162.2 ms), refused suspension changes nothing, race settles at 404, reactivation immediate, cached negative does not outlive reactivation; `api/test/unit/tenant-resolver-cache.spec.ts` (24 cases) covering the bound, FIFO quotas, sweep, and the stale-write guard | **Deployed cross-instance behaviour is not verified.** Both instances run inside one CI job against one database, with no load balancer, no network latency and no second deployment. The failure-fallback sentence is verified by unit test, not by fault injection against a deployment | `728c3d9` | api `48963281761`; the ADM-06 suite itself logged "PASS rls test/rls/admin-tenant-cache.rls.spec.ts (32.789 s)" | **outstanding — the blocker** | The measurement is CI-local; the protocol for a real one is in `IP8_ADM06_DEPLOYED_VERIFICATION_PROTOCOL.md` |

## 4. What the reviewer also needs, and where it is

- The ADM-06 measurement record with its numbers: `docs/ip8/IP8_G23_evidence.md` sections 8 and 9.
- The per-requirement baseline mapping with evidence classes:
  `docs/ip8/IP8_TRACEABILITY_MATRIX.md`.
- The implementation description: `docs/ip8/IP8_admin_module.md` (module layout, guard, audit,
  step-up, route protection, known limitations).
- The route inventory and its enforcement: `docs/ip8/IP8_admin_route_protection.md`, and the source
  of truth `api/src/modules/admin/domain/admin-route-inventory.ts`.
- The independent review and the resolution of every finding: `docs/ip8/IP8_security_review.md`.
- The STM-24 rate-limit evidence: `docs/ip8/IP8_STM24_evidence.md`.
- The test history: `docs/ip8/IP8_final_test_report.md` (section 0 is current, sections 1-8 are
  history at `fe9272c4`).

## 5. S7 in this package

S7 (Gmail OAuth start) is an **approved deferral** under the user's 2026-12-10 decision (message
90687306), recorded in `IP8_admin_module.md` section 11.1. It is not implemented, not partially
implemented, not tested and not passed, and it is not a pending decision. Its limits: there is no
callback route, no redirect allowlist and no Super Admin endpoint for it; the one-time authorisation
remains the operator script `scripts/gmail-authorize.ts`. A reviewer should treat S7 as a scope
carve-out recorded in the acceptance material, not as a criterion to assess.

## 6. Known limitations a reviewer should weigh

1. **Deployed ADM-06 verification is outstanding.** This is the one requirement whose evidence
   class is short of what the gate implies. CI cannot substitute for it.
2. Anonymous traffic to `/admin/*` is not throttled by the application; it is bounded only by what
   the deployment puts in front of the API (LOW-4, recorded as a documentation-only fix).
3. The admin rate limiter is in-memory per process, so limits are per instance, not global.
4. Cache invalidation after a suspension is local to the instance that served the change; every
   other instance is bounded by the 30 s TTL.
5. ADM-03 and ADM-05 are asserted per scenario and against the migration; neither has a deployed
   counterpart.

## 7. What this package does not do

It does not assess, grade, recommend, pre-fill or sign anything. It records statuses as found and
separates technical evidence from reviewer judgment. Missing deployed ADM-06 verification is stated
as an outstanding blocker; the decision to review, and any decision to sign, belong to the
designated reviewer.
