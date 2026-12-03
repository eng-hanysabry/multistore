# IP-7 M4 notes (Product Media)

Status: implemented on the M4 branch (`wip/ip7-m4`); Draft PR #3, not merged. The final full HEAD SHA, CI run ID, artifact ID, size and digest, test counts and coverage are recorded in the PR description and the closure report, because a commit cannot contain its own SHA. Do not reuse CI results of an earlier SHA.

M4-H: NOT PRESENT IN THE REPOSITORY SPECIFICATION. No approved M4-H list exists in the repository, so no M4-H item was checked or invented. This is not a blocker for Product Media.

## Backend contract used (read from `api/src/modules/media`, no new endpoint)
- List: `GET /t/:tc/merchant/products/:pid/media`. It returns every status (ORPHANED and others too), so the app shows ACTIVE rows only.
- Upload: `POST` the same path, multipart field `file`, optional `Idempotency-Key`, 201.
- Replace: `POST .../:mediaId/replace`, 200. Delete: `DELETE .../:mediaId`, 204, optional `Idempotency-Key`.
- Image bytes: `GET /t/:tc/products/:pid/media/:mid/image?size=thumb`. The URL is built from route ids, never from a server string.
- Limits: 5 MB, 4000 px, JPEG/PNG/WebP. Errors: 400 VALIDATION/INVALID_IMAGE/DIMENSIONS_TOO_LARGE, 404, 409 MEDIA_ON_PUBLISHED_PRODUCT, 409 IDEMPOTENCY_CONFLICT, 413, 415, 500 STORAGE_FAILURE.

## Decisions
- Local checks before any request: size and magic bytes (the extension is not trusted). The backend stays authoritative.
- One Idempotency-Key per selection, kept after recoverable failures, dropped after a definitive answer.
- No success is shown before the backend answers. A selected file is kept after a recoverable failure and dropped after a file-refused failure.
- Uploads use a neutral name `product-image.<ext>`; no local path is stored, logged or sent.
- Publish is not blocked by the client; the backend decides (IMAGE_REQUIRED, 409). A hint shows when the list is empty.
- Defects fixed: a multipart request was not retried after a 401 refresh (FormData is single-use; the interceptor now clones it); a missing product (404) could reload in a loop.
- Error mapper: 413, 415 and 500 with code STORAGE_FAILURE become API errors; other 5xx stay unexpected.

## Android lost-data recovery
Android may kill the app while the gallery is open. On startup (`App` initState, Android only, once per process) `LostPickRecovery.recoverOnce` calls `ImagePicker.retrieveLostData()` through `ProductImageSource.recoverLostPick`.
- Before the gallery opens, `pick()` saves a small record in the existing secure storage (`RecordStorage` over flutter_secure_storage): tenant code, product id, replace target (if any), start time. No path, no bytes, no token. It is removed when the gallery answers, and always removed by the recovery run (one time). It expires after 30 minutes.
- Results: empty or nothing lost, nothing happens; image, the same 5 MB and magic-byte checks as a normal pick; an exception or an unusable file, a notice and no image. No failure blocks startup.
- The recovered image is held in memory only, bound to one store and product. It becomes the PENDING image only when that product screen loads with the store confirmed (tenant still in the user's list), nothing else is pending, and the replace target still exists. It is never uploaded automatically; the user presses Upload. If the store is not listed any more, the session ended, the record is missing or expired, or the target is gone, the file is dropped with a generic notice. It is never shown in another store or product.
- The shell shows one notice with an "Open product" action; nothing navigates by itself.
- Decision for the owner: none was needed, because this design cannot lose the image silently or show it in the wrong store. Alternative not chosen: auto-navigating to the product on startup (risk: wrong store while the list is still loading).
- Dependency: `image_picker_platform_interface` (dev only, already in the lock as a transitive package) lets the tests fake the real plugin adapter. No runtime dependency was added.
- Not tested on a device.

## Recovery edge-case fixes (pre-merge audit)
1. Session race. A recovered pick (or its notice) is held only for a Merchant session. `LostPickRecovery` now checks the session state when recovery finishes, not only on later changes: Guest or Customer already resolved, drop; still restoring, keep (a Merchant may follow), and the final Guest or Customer state drops it; Merchant keeps it subject to the existing tenant, product and replace-target checks. One-time semantics are unchanged and nothing but the existing context record (ids and time) is ever stored. Tests (`lost_pick_recovery_test.dart`, group "session state at the moment recovery finishes"): finishes after Guest; finishes while restoring then Guest; then Merchant; Customer; Customer while restoring; Merchant already restored; no bytes in storage. They fail on the previous code.
2. Shell notice when recovery already exists. The app starts at `/`, so recovery can finish before the Merchant shell is built. The shell now also handles an already-pending notice on its first build (and the listener still handles later changes); the current state is read at show time so only one notice appears. Tenant matching, no automatic navigation and "Open product" are unchanged. Test (`media_recovery_widget_test.dart`): start at `/`, session and recovery finish, pending before any shell, go to `/m/acme`, exactly one notice, no second one after a provider refresh, Open product reaches the exact product with the image pending, no upload until Upload is pressed. The direct `/m/acme` test is kept. A Guest start at `/` holds nothing.
Not device-tested.

## Tests of the real gallery adapter
`gallery_image_source_test.dart` runs the real `ImagePicker` over a fake platform: success (JPEG, PNG, WebP), cancel, PlatformException, over 5 MB, invalid bytes, lost data with an image, empty, with an exception, no file, video, oversized, one-time behavior, and unsupported platforms. `lost_pick_recovery_test.dart` and `media_recovery_widget_test.dart` cover the context record, expiry, missing context, tenant no longer valid, sign-out, matching product only, replace target, the shell notice and the startup hook.

## Retry and idempotency (per operation)
There is no generic "safe retry". Read from `api/src/modules/media/application/media-service.ts`:
- Upload: the client reuses one Idempotency-Key per selection, so a retry never creates a second DB row. The backend stores the objects BEFORE the idempotency lookup and does not compensate on a replay, so a replay can leave stray storage objects with no DB row. This is the known Deferred storage debt (`IP7_plan.md` section 7, item 5). It is NOT solved by M4; it needs a backend fix and a proof.
- Replace: the endpoint takes no Idempotency-Key and the client sends none. A retry after a lost answer is convergent, not idempotent: the final state is one ACTIVE row with the latest content, but each attempt stores new objects and deletes the previous ones; a failed delete leaves an ORPHANED row. A published product answers 409.
- Delete: key-protected. The client reuses the same key for a retry and drops it after a definitive answer. A replay returns the stored 204.
- Orphan risk: stray objects (upload replay) and ORPHANED rows (replace) remain until a backend change. A minimal backend design, out of M4 scope and needing the owner's decision: accept an Idempotency-Key on replace (action `media.replace`, payload hash of product id, media id and bytes) and do the lookup before storing; for upload, move the lookup before storing or delete the new objects when a replay is detected.
- Regression tests: `merchant_media_notifier_test.dart`, group "retry semantics per operation".

## Gradle change (technical evidence, temporary workaround)
First CI run on the M4 branch (run 46905687307, JDK 17) passed analyze, tests and coverage, then failed in `:image_picker_android:lintVitalAnalyzeRelease`: Android lint crashed with a NoSuchMethodError while parsing a Javadoc comment in the plugin's `ExifDataCopier.java` (identical file in 0.8.13+17, so pinning an older plugin does not help). `app/android/build.gradle.kts` now disables exactly that one task. The plugin's lint was bypassed for that task, not proven clean. The app module's lint, versions, workflows and Kotlin are unchanged. Removal condition: the lint tool bug is fixed or `image_picker_android` moves to a version lint can parse.

## Not done
- No device test; the Android build is verified by the CI release build only.
- Camera capture is not offered (gallery only).
- No real backend or production testing; the backend is faked in tests. The Release APK is a CI build-verification output (debug key, placeholder API URL), not production-signed.
- Gates G-12, G-16, G-21 stay OPEN; STM-22 is verified with local evidence only; DI-1 and D7 are Deferred.
