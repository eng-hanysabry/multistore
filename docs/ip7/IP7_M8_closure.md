# IP-7 M8 — Integration and Regression Closure

Date: 2026-12-05. Branch: wip/ip7-m8-integration-regression. Draft PR: #7 (never converted, never merged). Base: bd17ceab9310298fb49afb96e3b977720b703fff (M7 merge, verified against origin/main at execution start and again before push).

## 1. What was implemented

Four batches, four commits, each independently reviewable and revertible:

| Batch | Commit | Content |
|---|---|---|
| M8-1 Session, tenant isolation, F-6 | 39115b9 | F-6 fix (restoring guard on entry/stores/shell), 8 deterministic no-flash/real-denial tests, two-tenant isolation tests for branding/contact/categories, 2 session-expiry-during-operation tests |
| M8-2 RTL/LTR & localization | a39aae0 | Favorites Arabic/RTL test; ARB parity checker (keys + placeholder names/types) with fixtures; 4 real Arabic placeholder-metadata gaps fixed |
| M8-3 Regression map & boundaries | eed132e | Test Import Boundaries + Dependency Guard with positive/negative fixtures; 16 pre-existing test imports brought into barrel compliance; regression map doc |
| M8-4 CI, release requirements, docs | d818adf | App CI gate 80% → 91.5% (exact LH/LF); ARB parity + dependency guard CI steps; release requirements doc; plan/IP-6 plan/M2 closure reconciliation |

## 2. Test evidence (local, final HEAD d818adf)

- Full suite: **1125 tests, all passing** (1093 M7 baseline + 32 new). No skips, no failures.
- New tests: 8 F-6 (access_denied_flash_test.dart), 2 session-expiry-during-operation (merchant_flow_test.dart), 5 two-tenant isolation (branding 2, categories 2, contact 1), 1 favorites Arabic, 6 ARB parity fixtures + real-file, 6 dependency-guard fixtures + real-file, 4 test-import-boundary fixtures.
- Coverage: **LH=5884, LF=6371 → 92.36%** ≥ 91.5% gate. M7 baseline was 92.31% (5869/6358): the denominator grew with the new code and the ratio improved.
- `dart format --set-exit-if-changed .` clean; `flutter analyze --fatal-warnings --fatal-infos` clean.
- Boundary checker: 245 files, **0 violations** (159 lib + 86 test). All pre-existing rules intact; no rule weakened.
- Dependency guard: 14 declared, 0 unapproved; inventory derived from pubspec.yaml at the base commit; pubspec.yaml and pubspec.lock untouched (verified by diff).
- ARB parity: 342 keys, 0 mismatches (key count equality alone was not used; placeholder names/types compared per key).

## 3. F-6 evidence

Root cause: MerchantEntryScreen, StoreSelectionScreen and MerchantShellScreen lacked the `SessionStatus.restoring` guard the other merchant screens had; during restoration the tenants provider reports `denied`, so these screens rendered Access Denied until restoration resolved. Fix: all three show a neutral loading scaffold while restoring; a resolved non-merchant session is still denied (no unconditional hiding; no parallel authorization state; no guard-logic duplication). Deterministic tests gate the storage read with a Completer: authorized routes never render Access Denied during restoration (the /m/acme case was verified to fail pre-fix and pass post-fix); customers are denied only after resolution; guests resolve to /m/login; a resolved denial never flips back to loading. No sleeps or timing-dependent assertions.

## 4. CI evidence

- App CI run **47561187591** on PR head **d818adf7d0917e3798f33e2094fc732297483406** (pull_request event): SUCCESS. Every gate step green: format, analyze, check_boundaries, check_dependencies, check_l10n_parity, flutter test --coverage, Coverage gate (91.5%), APK build, artifact upload.
- A docs-only closure commit follows this run; its own App CI run on the final PR revision is recorded in the closure report (path filter evaluates the whole PR diff, so it triggers).
- API CI: NOT TRIGGERED — path-filter consequence (M8 changes no api/** or contracts/**). Not a pass, not a failure.

## 5. Regression map and source conflict

docs/ip7/IP7_M8_regression_map.md maps every verifiable scenario: 9 IP-6 regression categories (R-1..R-9) and 7 threat scenarios (T-1..T-7) to real test files and names, distinguishing existing tests from M8 additions and indirect coverage (T-2/T-6 server-side, T-7 a manual code property). **Conflict reported:** the plan §K reference to "the 18 scenarios in her 16.3" cannot be enumerated — no document in the repo contains a section 16.3 or an 18-scenario list. Only verifiable scenarios were mapped; nothing was invented to reach a count.

## 6. Release APK

The CI APK is a build-verification artifact only: debug signing key (build.gradle.kts line 36), placeholder API URL (https://api.example.invalid), version 0.0.1+1, applicationId com.multistore.multistore_app, never installed on a device. Production prerequisites (8 items) documented in docs/ip7/IP7_M8_release_requirements.md and deferred to IP-9. No signing work, no keystore, no production URL, no deployment in M8.

## 7. Gates, deferred work, inherited risks (all unchanged)

G-12 OPEN, G-16 OPEN, G-21 OPEN. STM-22 VERIFIED — Local Evidence Only (IP6_plan wording corrected; no gate closed). DI-1 DEFERRED, D7 DEFERRED. M7-R-01, M7-R-02, M7-R-06 ACCEPTED — NOT FIXED. M4 media idempotency/storage debt unchanged. M8 closes no gate and fixes no backend risk.

## 8. Verification levels

- Implemented: yes. Tested locally: yes (1125/1125). CI verified: yes (run 47561187591 on d818adf + final-revision run recorded in the closure report). Runtime/device verified: NO. Production verified: NO. No live backend or Supabase was ever touched.

## 9. Stop state

Draft PR #7 open, not converted, not merged, branch not deleted. Awaiting her separate authorization for whatever comes next. No IP-8, IP-9, M9 or backend remediation started.
