# IP-7 M6 notes (Merchant Contact)

## M5 merge result
PR #4 (Merchant Branding) was merged into `main` with a merge commit after the exact approved HEAD `9244150ad5fad472a8c486227ba994c4fd3a64e9` was verified (check `app` run 47074698614 success). Merge commit `7055ad99c61ceea7401870ea9aea4b11e299f240`, merged 2026-12-03 14:38:00 UTC. Post-merge CI on `main` (run 47128911887) succeeded before M6 started. The PR was ready-for-review for the merge only; the M5 branch was not deleted.

Process note: M5 did not run the external Flutter Playbook reading sequence (it had been looked for as a file inside this repo and the separate playbook repository was not found). This is recorded as a fact. It is not claimed retroactively and M5 was not changed.

## Scope
Read the store contact, edit phone, WhatsApp and email, clear each one independently, save to the backend, and show the result in the public store view. AR and EN, tenant isolation. Routes used: `GET` and `PATCH /t/{tenantCode}/merchant/store/contact`. No new endpoint and no backend behavior change.

## Backend contract (read from `api/src/modules/branding`, no behavior change)
- `GET` returns `{phone?, whatsapp?, email?}`; `{}` when nothing is stored.
- `PATCH` is a FULL OBJECT REPLACEMENT, not a merge. Only the keys that arrive are stored (`JSON.stringify(details)` into `tenants.contact_details`). A key left out of the body is cleared, and `{}` clears everything.
- `null` and `""` are NOT valid values and are rejected (400). They are not a way to clear a field.
- Unknown keys are rejected. Merchant guard: Guest gets 401, Customer 403, another tenant's merchant 403 or 404.
- Phone and WhatsApp: one optional leading `+`, 8 to 15 digits, no spaces or dashes. Email: one address, at most 254 characters, no scheme or URL, using the backend regex. No normalization.

## Save rule (Flutter)
The app builds the full final state from what the three fields hold, sends every field the user keeps (edited or not), omits only the cleared keys, never sends `null` or `""`, and never sends a single-field PATCH while other fields exist. Empty text means cleared. Validation matches the backend; the client adds no rule and no default. The client does NOT trim or otherwise normalize: the value is kept as typed. A truly empty field (or one emptied with its Clear button) is a cleared field and its key is omitted. Spaces alone, or spaces before or after a phone or email, are not a clear: validation fails and nothing is sent (review correction 2026-12-04; the first M6 revision trimmed, which contradicted this note).

## Flutter architecture (`features/merchant_contact`)
- `domain/` (pure Dart): `MerchantContact`, validation, `ContactFailure`, repository interface.
- `data/`: API over the shared `ApiClient`, DTO parsing (unknown key or wrong type is an invalid-data error), body builder, repository.
- `application/`: a notifier keyed by tenant code (epoch, load generation, F-1 resolving counter, shared `handleTenantRequestFailure`). Success is shown only after the backend's 2xx; a failure keeps what the user typed.
- `presentation/`: screen and form; phone and email fields are left-to-right in both languages; per-field clear buttons; Loading and Saving states; double submit ignored.
- No new dependency, no own HTTP client, no token storage. Route `/m/:tenantCode/contact`; the Contact tile in the shell is enabled.

## Public refresh and tenant isolation
After a confirmed PATCH the notifier bumps the M5 per-store revision (`core/branding/branding_revision.dart`), which `storeProfileProvider` already watches. Only that store's public profile is fetched again. No second cache. With no contact the public Contact Store keeps its empty fallback. Customer and Guest contact links were not changed. The notifier is rebuilt when the shared tenant list or the session changes, a save that ends after that is cancelled and applies nothing, Guest and Customer sessions send no request, and a failed tenant-list reload on the network is not read as lost access (F-1).

## Tests
- Flutter: domain (validation rules and parity with the public Contact Store rules), data (DTO parsing, request serialization with no cleared keys, repository), notifier (load, save, preserve unchanged fields, clear one or all, double tap, errors, stale load, tenant access loss, sign-out), widgets (EN and AR, RTL and LTR, the scenarios in the M6 order), public view after save, shell tile.
- Backend (tests only): unit tests for the policy and the service, and HTTP/RLS tests for GET, the replacement semantics, null and empty rejection, boundaries, Guest and Customer, another tenant, and the public profile. The RLS tests need PostgreSQL and run in the `api` CI workflow.

## Unchanged
Gates G-12, G-16 and G-21 stay OPEN. STM-22 stays VERIFIED with local evidence only. DI-1 and D7 stay DEFERRED. The M4 media idempotency and storage-cleanup debt stays documented and is not part of M6. The APK is a CI build-verification output: unsigned for production, placeholder API URL, not device-tested. No live backend test and no device test was run for M6.

## Known limitations and deferred
- The OpenAPI schemas for the merchant branding and contact routes are empty. Filling them is a backend contract change and is out of scope. The schemas are not claimed to be complete.
- If a stored value is one the validation would now reject, the form blocks saving until it is fixed or cleared (no silent change).
- Last PATCH wins when two devices edit at once (the backend defines this).
- M7 (logo) is not started.

## Review correction (2026-12-04)
Removed the `.trim()` on phone, WhatsApp and email before validation and before the PATCH. Seven widget tests plus domain tests cover leading and trailing spaces (not sent), local failure (no PATCH, no key dropped), Clear (key omitted), keeping the other fields, and `{}` for clear-all. No regex or backend change. Backend API run 47133138794 (HEAD 197bfd7) stays the evidence for the unchanged backend. Local after the correction: 1044 Flutter tests passed, overall coverage 92.5% (5488/5933), merchant_contact 95.43% (334/350). The final SHA and the new app CI run are in the PR body. The Flutter Playbook registration for `multistore` remains Blocked / Local Only (local commit d478763 on project/multistore; not published; no token requested).
