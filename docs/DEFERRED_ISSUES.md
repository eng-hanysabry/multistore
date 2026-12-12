# Deferred issues

| ID | Issue | Status | Evidence kept (not counted as success) | Return to |
|---|---|---|---|---|
| DI-1 | GitHub Scheduled Retry (automatic outbox retry about every 5 minutes) | **Pending / Deferred**. NOT verified, NOT completed. (Superseded in part — see "Reconciliation 2026-12-09", item 1.) | Secrets API_BASE_URL and CRON_SECRET set 26 Nov 2026. One manual run succeeded (status 200, {"sent":0,"passes":1}): https://github.com/eng-hanysabry/multistore/actions/runs/45807200065. Zero `schedule` runs observed in about 2 hours after setup (checked 3:09 PM Cairo). Cause unknown. | Recheck about 6 PM Cairo 26 Nov, then before IP-9. Alternatives (external cron) need the user's explicit approval; none added. |
| DI-2 | Legacy branding update bypasses merchant logo lifecycle protection. `PATCH /t/{tenantCode}/merchant/branding` writes `store_branding.logo_media_id` directly (`api/src/modules/branding/infrastructure/prisma-branding-repository.ts:78-88`): a request without `logoMediaId` clears the pointer without coordinating the `STORE_LOGO` media row or its storage objects, and outside the lock added for upload and removal (merge `3cb839c`). Pre-existing code outside that PR, not a regression. | **MERGED** (PR #10, merged 2026-12-09 — see "Reconciliation 2026-12-09", item 2). Originally: IMPLEMENTED — PENDING INDEPENDENT REVIEW AND MERGE. Code, tests and documentation are on `wip/di2-branding-logo-lifecycle`; not merged, not reviewed, no gate closed. Previously: open, documented, pending separate remediation authorization. | `docs/backend/BACKEND_LEGACY_BRANDING_DEBT.md` holds the entry, the two write paths side by side, and the six investigation answers with file and line references. Pointer write bypass: `prisma-branding-repository.ts:78-88`. Coordinated path: `media-service.ts:386-468` with `prisma-media-repository.ts:132-146`. Not reproduced: this environment has no PostgreSQL server, so the concurrent upload and removal interleavings are code-level only. | CI PostgreSQL evidence: Backend workflow run `47858993641` on `51c1afc`, PostgreSQL 16, 49 suites / 623 tests passing including both DI-2 suites. Draft PR #10. Original entry and findings: `docs/backend/BACKEND_LEGACY_BRANDING_DEBT.md`. Remediation design, evidence and remaining limitations: `docs/backend/DI-2_BRANDING_LOGO_LIFECYCLE_REMEDIATION.md`. The two open questions were answered by the 7 Dec 2026 authorization: omission preserves the logo and only an explicit null removes it, and the endpoint is a behavioural correction rather than full backward compatibility. |

Decision source: DI-1 — user message relayed by main, Telegram 21297475, 26 Nov 2026.
Decision source: DI-2 — user message relayed by main, Telegram 73523635, 7 Dec 2026.

## Reconciliation 2026-12-09 (IP-8 pass)

Each item below was inspected against the current repository and the live GitHub state on
2026-12-09. Only what the evidence proves is changed; historical text above is kept.

1. **DI-1 (scheduled outbox retry) — the reason for the deferral no longer holds; the decision
   is not mine to make.** The workflow now has a `schedule` trigger (`cron: '*/5 * * * *'`,
   `.github/workflows/outbox-sweep.yml`) and scheduled runs are observed and succeeding: 33 runs
   total for that workflow, the five most recent are all `event: schedule`, all `success`, the
   newest at 2026-12-09T07:59:48Z. The row's statement "zero `schedule` runs observed in about 2
   hours after setup (checked 3:09 PM Cairo)" was true at the time it was written and is
   superseded. What this does **not** prove: that the retry path itself is correct, or that any
   pass actually sent something. Closing DI-1 is the user's call, so the status above is left
   as Pending/Deferred with this evidence attached.
2. **DI-2 (branding logo lifecycle) — merged.** PR #10, "DI-2: route the merchant branding logo
   through the logo lifecycle", is `closed` with `merged: true`. The row's "PENDING INDEPENDENT
   REVIEW AND MERGE" is superseded. The code, tests and documentation references in the row
   remain accurate.
3. **Audit table with no writer — resolved.** The earlier investigation recorded an audit table
   without a corresponding writer. `api/src/modules/admin/application/admin-audit-writer.ts` now
   writes one row per admin call (actor, action, tenant, target, outcome, request id, time), and
   `api/test/rls/admin-http.rls.spec.ts` asserts the row for allowed and refused calls. The
   deferred item is closed by that evidence; nothing else in the audit trail changed.
4. **README milestone status — stale.** `README.md` line 5 still reads "Status: IP-2
   (Foundation). No feature code yet." The repository contains IP-3 through IP-8 work on
   feature branches. The line was updated in this pass to state the current position without
   claiming any gate or milestone is closed.
5. **Render references in IP-9 and elsewhere — verified, not reconciled.** 53 mentions of
   "Render" remain across `README.md` and `docs/**`. The deployment architecture in use is
   Vercel (spec 10.6a), so those references are historical. Reconciling them is a documentation
   decision with its own review; it is recorded here as open rather than rewritten in an IP-8
   pass.
6. **M8 stale PR reference, M7 accepted risk, section 23 register, section 19 inconsistencies,
   M8 scenarios that may not exist, STM records not reconciled — inspected, not changed.** Each
   needs the section-level review the plan defers to the documentation phase proper. Nothing was
   rewritten on the strength of a partial read, and no approval, test or CI record was invented.

Recorded by the IP-8 task on 2026-12-09. This section adds evidence; it does not close a gate or
a deferred item on its own authority.
