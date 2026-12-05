# IP-7 M8 — Release APK Requirements

Status: documentation only. M8 is explicitly NOT authorized to implement signing, inject a production API URL, or publish anything. Every value below was re-verified against the final M8 source on 2026-12-05.

## 1. What the CI APK is today (verified against source)

The App CI workflow builds one APK per run as a build-verification artifact:

- Build command (`.github/workflows/app.yml`): `flutter build apk --release --dart-define=API_BASE_URL=https://api.example.invalid`.
- API URL: `https://api.example.invalid` — a placeholder that resolves nowhere.
- Signing: `app/android/app/build.gradle.kts` line 36 — the release build type uses `signingConfig = signingConfigs.getByName("debug")` (the Android debug key, with the stock TODO comment above it). There is no production keystore anywhere in the repo.
- applicationId: `com.multistore.multistore_app` (line 19).
- version: `0.0.1+1` (`app/pubspec.yaml` line 4; versionName/versionCode come from it).
- minSdk/targetSdk: Flutter tool defaults (`flutter.minSdkVersion` / `flutter.targetSdkVersion`), never verified against a device matrix.
- Artifact: `multistore-app-apk`, 14-day retention.
- The APK has never been installed on a device or smoke-tested by anyone.

**A CI APK build is not a signed production release.** It proves the release build compiles; it proves nothing else.

## 2. Production release prerequisites (deferred to IP-9, separate authorization)

1. Signing configuration and keystore ownership: who generates and owns the upload keystore; where it lives; a signing config that reads credentials from a secure source, never from the repo.
2. Secure signing credential handling: keystore, passwords and aliases as CI secrets or a signing service; never committed, never printed, never passed through chat.
3. Production API URL injection: the real API base URL via `--dart-define` (or equivalent) per environment, documented and reviewed.
4. Versioning and build-number policy: semantic version + monotonically increasing build code, and who bumps them when.
5. minSdk and supported-device verification: explicit minSdk decision and a verified supported-device matrix.
6. Actual device installation and smoke testing: install the signed APK on real devices, smoke the core journeys (guest browse, auth, favorites, merchant flows).
7. Pre-release security and configuration checklist: open release-blocking gates (spec gate register: every P0 gate and G-21 are OPEN), DI-1 recheck, placeholder-URL sweep, debug-key sweep.
8. Release approval and distribution procedure: who approves, where the APK/AAB is distributed, rollback plan.

None of these were implemented, requested or changed in M8.
