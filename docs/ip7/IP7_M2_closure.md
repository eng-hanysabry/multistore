# IP-7 M2 (Merchant Categories): closure and baseline

Written 1 Dec 2026 from public git and the public GitHub API plus local re-runs. Status vocabulary for CI: PASSED, FAILED, IN PROGRESS, NOT VERIFIABLE, always per SHA. A pass on one SHA is not a pass on another.

## 1. Git state

| Item | Value |
|---|---|
| Repository | https://github.com/eng-hanysabry/multistore |
| origin/main | 4afc6438c02ccdb6bb6153befcd0fb39fbb80301 ("Merge pull request #1 from eng-hanysabry/wip/ip7-m2") |
| M2 status | MERGED (proven: PR #1 merged flag true, merge commit 4afc643, merged 2026-12-01T15:26:27Z by account eng-hanysabry) |
| Source branch | wip/ip7-m2 (deleted from the remote after the merge, 15:27:10Z; refs/pull/1/head = 4005efc) |
| Target branch | main |
| PR | #1, 5 commits, 29 files, +3930/-14 |
| Last M2 commit | 4005efc9e3dd188112d92522bc8ada6e5d11a31c (F-1 fix) |
| Tree of 4afc643 vs 4005efc | identical (git diff reports no change) |
| M1 base | c1750ef42509268bb6c2f00a916b99a1737a4895 |

PR #1 events: ready_for_review at 15:25:54Z, merged 15:26:27Z. The ready_for_review event shows the PR was a draft until then. The draft flag was not observed directly at creation; it is inferred from that event.

## 2. Test and static baseline (local re-run on main 4afc643, Flutter 3.50.1, Dart 3.14.0)

| Check | Result |
|---|---|
| flutter test --coverage | 573 total, 573 passed, 0 failed, 0 skipped |
| Line coverage (CI formula) | 91.5% (2751/3008) |
| Merchant Categories coverage (non-generated files) | 96.3% (527/547) |
| flutter analyze --fatal-warnings --fatal-infos | no issues |
| dart format --set-exit-if-changed | 147 files, 0 changed |
| dart run tool/check_boundaries.dart | 93 files, 0 violations |
| flutter gen-l10n | no diff |

These are local results. They are not GitHub results.

## 3. CI status per SHA (GitHub Actions, public API)

| SHA | Workflow run | Event | Status | Notes |
|---|---|---|---|---|
| 4005efc | app #18 (46673483327) | pull_request | PASSED | every step passed, including coverage gate, release APK build and artifact upload |
| 4afc643 | app #19 (46679099813) | push to main | FAILED | failing step: "Build downloadable APK (release...)". Earlier steps passed (pub get, gen-l10n, format, analyze, boundaries, tests, coverage gate). Upload step skipped. |

Cause of run #19: NOT VERIFIABLE from the public API (job logs need authentication; the public annotation says only "Process completed with exit code 1"). The project owner supplied an error excerpt that was relayed to the implementation agent; the original excerpt was not independently verified at the time: Gradle could not resolve kotlin plugin artifacts (version 2.3.20) from plugins.gradle.org at settings.gradle.kts line 20, BUILD FAILED. Nothing was re-run or changed.

## 4. APK status

| Question | Answer |
|---|---|
| Artifact exists | yes: multistore-app-apk, id 15501339689, 25,004,714 bytes, not expired, API digest sha256:91311aab3236f35d9d1182dbd640f4074b376d350fa1d3b97b8d2ea4a526f41b, from run #18 (SHA 4005efc), created 2026-12-01T15:04:36Z |
| Artifact for main SHA 4afc643 | no (upload step skipped in run #19) |
| Downloaded | by the user, per her own statement (the one built with the PR, run #18); not observed by us |
| Inspected | no |
| Tested (install or run) | no |

The release build is not shown to pass on the merged SHA 4afc643.

## 5. Security gates (unchanged)

G-12 OPEN. G-16 OPEN. G-21 OPEN. STM-22 VERIFIED (local evidence only). DI-1 DEFERRED. D7 Customer Profile DEFERRED. M2 closes no gate.

## 6. Findings kept open (not fixed, not part of M3)

| ID | Level | Finding | Plan |
|---|---|---|---|
| F-2 | LOW | Idempotency keys survive a manual refresh inside one screen visit (merchant_categories_providers.dart, _keys). A rare republish or recreate can replay a stale result; the reload then shows the true state. | deferred, not in M3 |
| F-4 | INFO | _goRevoked is called inside build, so rebuilds can queue several identical navigations. | deferred, not in M3 |
| F-6 | deferred | Access Denied flash on the new route. | M8 |

F-1 (MEDIUM) is fixed in 4005efc and verified by 13 regression tests.

## 7. Local state of this document

Local doc update only. A patch was prepared. Not committed, not pushed.

Clarification (2026-12-05, M8 reconciliation): the statement above was true when written; the document was subsequently committed in 18f7cf01f19df7bb6bfad2acf2953b627658b524 (2026-12-01, verified via git history) and is on main.
