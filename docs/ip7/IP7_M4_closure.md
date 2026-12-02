# IP-7 M4 notes (Product Media)

Status: implemented on the M4 branch; Draft PR, not merged. CI evidence is in the PR description.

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

## Gradle change (technical evidence)
First CI run on the M4 branch (run 46905687307, JDK 17) passed analyze, tests and coverage, then failed in `:image_picker_android:lintVitalAnalyzeRelease`: Android lint crashed with a NoSuchMethodError while parsing a Javadoc comment in the plugin's `ExifDataCopier.java` (identical file in 0.8.13+17, so pinning an older plugin does not help). `app/android/build.gradle.kts` now skips only that plugin's `lintVital` tasks. The app module's lint, workflows and Kotlin are unchanged.

## Not done
- No device test; the Android build is verified by the CI release build only.
- Camera capture is not offered (gallery only).
