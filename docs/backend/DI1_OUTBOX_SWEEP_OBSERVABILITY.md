# Backend — DI-1: Outbox Sweep Observability

| Field | Value |
|---|---|
| Canonical debt ID | **DI-1** |
| Title | GitHub Scheduled Retry (automatic outbox retry) — run observability |
| Base | `main` at `fd7ad5017668d94f4a440502657cf9538b3e0f9d` (merge of PR #14) |
| Branch | `wip/di1-outbox-sweep-observability` |
| Authorization | Implementation, tests, documentation, one Draft PR. No merge, no deploy, no production change, no IP-8 work in this change. |
| Status at time of writing | Implemented and tested locally; Draft PR open; awaiting review. |

Evidence tags, as elsewhere in `docs/`:

- **Fact from Code**: read from the source at the base commit.
- **Observed**: a value a system returned during this work.
- **Engineering Inference**: a conclusion drawn from the code, not observed in a run.
- **Not Run**: no execution evidence exists for the item.

---

## 1. What was wrong (Fact from Code)

`.github/workflows/outbox-sweep.yml` at the base commit had a single step:

```yaml
if [ -z "$API_BASE_URL" ] || [ -z "$CRON_SECRET" ]; then echo "sweep not configured"; exit 0; fi
code=$(curl -sS -o /tmp/out.json -w '%{http_code}' --max-time 60 -X POST \
  -H "Authorization: Bearer $CRON_SECRET" "$API_BASE_URL/internal/outbox/drain")
echo "status $code"; cat /tmp/out.json; echo
[ "$code" = "200" ]
```

Three problems:

1. **The raw response body was printed.** The drain endpoint answers with counts only (`{sent, passes}`), so nothing sensitive is in it today. The step printed whatever came back regardless of who answered: a proxy error page, an HTML gateway page, or any field the endpoint might add later. It had no way to tell a valid answer from an invalid one.
2. **`NOT_CONFIGURED` looked exactly like a successful drain.** The missing-configuration path echoed one line and exited 0. A list of green ticks could not distinguish "secrets are missing, nothing was ever called" from "the endpoint answered 200".
3. **The counts were only in the log**, and the job logs are not readable anonymously (section 7). A reviewer opening the run saw the step name and nothing else.

DI-1 was recorded on 26 Nov 2026 for the same gap from the other direction: a successful workflow run had not been shown to mean the endpoint was called or that mail was delivered.

## 2. Verified behaviour before the change (Fact from Code)

- Workflow: `cron: '*/5 * * * *'`, `workflow_dispatch: {}`, `permissions: {}`, `concurrency: {group: outbox-sweep, cancel-in-progress: false}`, `timeout-minutes: 3`, one step, no `actions/checkout`, no third-party action.
- Endpoint `POST /internal/outbox/drain` (`api/src/modules/mail/presentation/outbox-drain.controller.ts`): 404 when `CRON_SECRET` is unset; 401 for a missing or wrong bearer; the comparison is `timingSafeEqual` behind a length check; it loops `OutboxWorker.tick()` until a tick returns 0 or `DRAIN_BUDGET_MS` (45 s) is spent; the response is `{sent, passes}` and carries no message data.
- Config (`api/src/common/config/app-config.ts`): `OUTBOX_MODE=sweep` requires a `CRON_SECRET` of at least 32 characters.
- Existing tests (`api/test/unit/outbox-sweep.spec.ts`): loop versus sweep mode, the 404 and 401 paths, passes until empty, counts only.
- `docs/deploy.md` said the workflow "runs every 5 minutes", and so did the workflow header. Both were wrong about the real cadence (section 7).

## 3. What changed (Fact from Code)

One step, same name, same position; the shell now classifies the run and writes a job summary.

| State | When | Drain executed | Run result |
|---|---|---|---|
| `NOT_CONFIGURED` | `API_BASE_URL` or `CRON_SECRET` is empty; the missing names are listed | no | success, with a notice annotation |
| `SUCCEEDED` | HTTP 200 and the body carried integer `sent` and `passes` | yes | success |
| `INVALID_RESPONSE` | HTTP 200 and the body carried no usable counts | yes | success, with a warning annotation |
| `FAILED` | any non-200 HTTP status | yes | failure |
| `REQUEST_FAILED` | curl exited non-zero (DNS, TLS, timeout) | no | failure |

The summary is a table: state, whether the drain request was executed, HTTP status, messages sent, worker passes, and one sanitized detail line. The same facts go to the log as one greppable record, for example
`state=SUCCEEDED drain_executed=true status=200 sent=7 passes=3`.

## 4. Preserved contract (Fact from Code)

- Schedule `*/5 * * * *`, `workflow_dispatch`, `permissions: {}`, the concurrency group, `timeout-minutes: 3`, the step name.
- No `uses:` step: still one HTTPS call from a shell, no checkout, no third-party action, no credential other than `CRON_SECRET`.
- `POST $API_BASE_URL/internal/outbox/drain`, `Authorization: Bearer $CRON_SECRET`, `--max-time 60`, no request body, no redirect following.
- A non-200 still fails the workflow. A missing configuration still exits 0.
- One deliberate non-change: a 200 whose body cannot be read still exits 0. Making that fail would turn a run GitHub reported as successful into a failure for a reason the endpoint never promised, so the summary flags it as `INVALID_RESPONSE` and section 8 keeps it as an open limitation.

## 5. Security (Fact from Code)

Never printed, in the log or the summary: `CRON_SECRET`, the `Authorization` header, `API_BASE_URL`, the raw response body, and curl's own error text. What is printed: the state, the HTTP status, two integers, curl's exit code, and the names of missing secrets.

- The body is capped at 4 KiB and only the two integers are extracted (`"sent":<digits>`, `"passes":<digits>`). The rest is discarded, so no field the endpoint might add later can reach the log.
- A body whose values are not integers yields `INVALID_RESPONSE` rather than a guess.
- curl's stderr goes to a temporary file that is deleted; only its exit code is reported.
- The tests assert that the secret, the word `Bearer`, the stub's response body and curl's error text appear in neither stdout, stderr nor the summary (section 6).

## 6. Tests (Observed)

New file `api/test/unit/outbox-sweep-workflow.spec.ts` (jest, unit project). It reads the workflow YAML, extracts the step's `run: |` block, and executes that block with `bash` against a stub `curl` on `PATH` that replays a canned status, body and exit code and records the arguments it was called with. The tests therefore run the shell the runner will run, not a copy of it.

14 tests in three groups:

1. **Contract preserved (3):** schedule, dispatch, permissions, concurrency and timeout; exactly one step, no `uses:` or `with:`, `-X POST`, `--max-time 60`, the bearer header and the endpoint path; both values come from `secrets`.
2. **Configuration (4):** `API_BASE_URL` missing, `CRON_SECRET` missing, both missing (each: exit 0, `NOT_CONFIGURED`, the missing names listed, curl never called), and a skipped run never reported as `SUCCEEDED`.
3. **Executed drain (7):** 200 with counts (`sent=7 passes=3`, summary values, bearer header actually sent); 200 with extra fields; 503 with a body containing an address (exit 1, body not echoed); curl exit 7 (exit 1, `curl_exit=7`, curl's message not echoed); 200 with an HTML body (exit 0, `INVALID_RESPONSE`); 200 with string counts (`INVALID_RESPONSE`); empty 200 body (`INVALID_RESPONSE`).

Commands and results, Node 24.24.0 and PostgreSQL 16.16 on this machine:

| Command | Result |
|---|---|
| `npx jest --selectProjects unit --testPathPatterns outbox-sweep-workflow` | 0: 14 tests passed |
| `npm run format:check` | 0 |
| `npm run lint` | 0 |
| `npm run typecheck` | 0 |
| `npm run build` | 0 |
| `npm run lint:migrations` | 0: 6 SQL files, 131 source files, 0 violations |
| `npm run contract:check` | 0: `contracts/openapi.json` is up to date (no API change) |
| `NODE_OPTIONS=--max-old-space-size=1400 npm run test:all` | 0: 53 suites, 723 tests, lines 95.82%, branches 89.84% |

Mutation check: with the pre-DI-1 workflow file restored, the same run gives 11 failed and 3 passed. The three that still pass are the contract-preservation tests, which is what they are for.

## 7. Actions evidence (Observed, 9 Dec 2026)

Read through the public GitHub API, no credentials:

- 33 runs in total: 32 `schedule`, 1 `workflow_dispatch`, every one `success`. The dispatch run is `45807200065` (26 Nov 2026, 11:04:30 UTC) and its body was recorded as `{"sent":0,"passes":1}`.
- 31 gaps between scheduled runs: shortest 4.71 h, longest 25.98 h, median 8.73 h. The first scheduled run came about 8.75 h after setup.
- The last run before this work is `48256752264` (9 Dec 2026, 07:59:48 UTC, `4d15f7f`).
- Job logs are not readable anonymously (403), so log content cannot be re-checked from outside.

This replaces the two stale statements in the register and the runbook. The cron is unchanged: the queue-time attempt after `queue()` is the real delivery path, and the sweep is the retry net.

## 8. What remains dependent on a real Actions run (Not Run)

- The new step has never run on GitHub. Its first real execution is the next scheduled fire after merge, or a manual dispatch.
- The PR's own `api` workflow run does not execute `outbox-sweep.yml`, which is schedule and dispatch only. The PR shows the tests, not the step.
- The job summary is asserted as markdown text here, not as a rendered page.
- The `::notice::`, `::warning::` and `::error::` annotations are asserted as emitted lines, not as annotations in the Actions UI.
- The local default for a missing `GITHUB_STEP_SUMMARY` is `/dev/null`; GitHub's own behaviour there is not exercised.

## 9. Remaining limitations

1. **A green run still does not prove delivery.** `sent` counts rows the worker handed to Gmail. A run can be `SUCCEEDED` with `sent=0` while mail waits for the next queue-time attempt. Delivery evidence stays the outbox table and `/health/ready`.
2. **`INVALID_RESPONSE` is a success.** Preserved deliberately (section 4). If that is not wanted, the change is one line and it is a separate decision.
3. **The real cadence is far from the cron.** Median 8.73 h, not 5 minutes (section 7). GitHub throttles scheduled workflows; nothing here changes that.
4. **No notification on `FAILED`.** A failing run shows in the run list and nobody is told. Out of scope for DI-1.
5. **The secrets were set on 26 Nov 2026** according to the register. This work cannot confirm they are still set; that needs a run or the repository settings page.
6. **Logs are unreadable anonymously.** The summary is the artefact a reviewer can rely on.

## 10. Status

`IMPLEMENTED — PENDING REVIEW AND MERGE`. Draft PR on `wip/di1-outbox-sweep-observability`; the PR link is in the DI-1 row of `docs/DEFERRED_ISSUES.md`. Not merged. No production change, no deploy, no infrastructure change.
