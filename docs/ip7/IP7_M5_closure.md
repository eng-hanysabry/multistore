# IP-7 M5 notes (Merchant Branding)

Status: implemented on the M5 branch (`wip/ip7-m5-merchant-branding`), based on `main` at `ebcd412b58f7bbd71769f827bf5b509ee2aa4a9a` (M4 merge commit). Draft PR only: not merged, not marked Ready. The final HEAD SHA, CI run ID, artifact ID, size and digest, test counts and coverage are recorded in the PR description and the closure report, because a commit cannot contain its own SHA. Do not reuse CI results of an earlier SHA.

## Scope
Read the store branding, edit the store name, the primary color and the secondary color, save with a PATCH, and show the saved values in the public store view. Nothing else: no contact (M6), no logo upload (M7), no IP-8, no admin, no sub-roles.

## Backend contract used (read from `api/src/modules/branding`, no backend change)
- `GET /t/:tenantCode/merchant/branding` returns `{displayName, primaryColor, secondaryColor|null, logoMediaId|null, updatedAt}`, or an EMPTY 200 body when the store has no branding row yet. The client reads an empty body as "no branding yet" (`ApiClient.getJsonOrNull`), not as an error.
- `PATCH` the same path replaces the WHOLE record: body `displayName` (required), `primaryColor` (required), `secondaryColor` (optional, null clears), `logoMediaId` (optional, null clears). Response: the saved record. An unknown body field gives a plain 400.
- Rules (`field-policies.ts`): name is a string of 1..200 characters with no trimming and no content rule; a color is exactly `#RRGGBB` (hex digits, either case); the secondary color may be null. The client applies exactly these rules and no others, and invents no default color or name.
- Only MERCHANT with a store membership may call it. The tenant code is only a path segment. No tenant id, user id or tenant header is sent.
- `contracts/openapi.json` has empty schemas for these two operations, so the shapes come from the backend code (hand-written DTOs, as in M2 to M4).
- Because PATCH replaces the whole record, the client sends back the `logoMediaId` it read, so saving the name or colors never removes a logo. The logo is edited only in M7.

## Decisions
- The colour input is a text field (`#RRGGBB`) plus a swatch preview and a fixed palette of 12 picker choices. The palette is a UI aid; any valid `#RRGGBB` can be typed. A contrast hint compares each color with a white page (WCAG ratio, 3:1 threshold) and is informational: it never blocks a save.
- The success message appears only after the backend's own 2xx answer. On any failure the typed values stay and nothing is shown as saved. A network failure says the outcome is unknown and offers Reload.
- A second tap while a save runs sends nothing.
- Access loss uses the shared tenant helper and the F-1 rule from M2 (a failed tenant-list reload is never read as a loss). Guest and Customer get no Merchant screen and no request.
- Public view: the existing `storeProfileProvider` (M4 of IP-6) already applies the name and colors with the default fallback. A confirmed save bumps a per-store counter (`core/branding/branding_revision.dart`) that the provider watches, so only that store's profile is fetched again. The counter lives in `core/` because Merchant and Customer features may not import each other. No public screen was redesigned.
- Route `/m/:tenantCode/branding`; the Branding tile in the Merchant shell is enabled.
- No new dependency.

## Unchanged
Gates G-12, G-16 and G-21 stay OPEN. STM-22 stays VERIFIED with local evidence only. DI-1 and D7 stay DEFERRED. The M4 media idempotency and storage-cleanup debt stays documented and is not part of M5. The APK is a CI build-verification output: unsigned for production, placeholder API URL, not device-tested.

## Deferred (found, out of scope)
- The OpenAPI schemas for merchant branding are empty. Filling them is a backend contract change and is not part of M5.
- M6 (contact), M7 (logo upload and removal) and a Reload-on-conflict flow for two devices editing at once (the last PATCH wins, as the backend defines).
