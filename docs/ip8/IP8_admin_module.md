# IP-8 admin module: documentation (plan section 9.2)

Status: describes what exists on `feat/ip8-admin-foundation` at the head recorded in the
Phase 5 report. It records executed evidence and open gaps separately; nothing here closes a
gate. S7 (Gmail OAuth start) is **not implemented** and is recorded as such everywhere it
touches a gate or this documentation; the user has accepted it as a deferral (see section 11).

## 1. Module layout

`api/src/modules/admin/` follows the repository's three-layer rule:

| Layer | Path | Contains | Boundary rule |
| --- | --- | --- | --- |
| Domain | `domain/` | `admin-rules.ts` (validation, actions, step-up window), `admin-ports.ts` (ports and row types), `admin-route-inventory.ts` (the route inventory), `admin-rate-limit-policy.ts` | No `@nestjs/*`, no `@prisma/*` (import boundaries checked in review and by the module's own ports) |
| Application | `application/` | `admin-service.ts` (S1-S5), `admin-status-service.ts` (S6), `step-up-service.ts` (D3), `admin-audit-writer.ts` | No import of `presentation/` |
| Presentation | `presentation/` | five controllers, `super-admin.guard.ts`, `admin-throttler.guard.ts`, `admin-error.filter.ts`, `admin-route-protection.assertion.ts`, `admin-dto.ts` (Swagger shapes only) | Owns HTTP concerns |

`admin.module.ts` wires the providers. The admin Prisma client is created inside this module
tree only, so no other module can reach the privileged connection.

## 2. Admin Prisma service and the privileged connection

- The admin client is built from `ADMIN_DATABASE_URL` (`APP_CONFIG.adminDatabaseUrl`) and runs as
  the `multistore_admin` role. That role is separate from the application role and from the
  migration role, and it does not bypass RLS: it reaches other tenants through its own explicit
  policies (`tenants_admin_all`, `users_admin_read`, `memberships_admin_all`,
  `audit_admin_select`, and the step-up table's policy) plus narrow column grants. It has no
  grant on password hashes, tokens or codes (ADM-05).
- When `ADMIN_DATABASE_URL` is absent the module binds `UnavailableAdminDatabase`, which fails
  closed: every admin operation answers `503 UNAVAILABLE` rather than falling back to the
  application connection. This is deliberate; a fallback would silently widen the blast radius.
- The connection is a single pooled Prisma client owned by the module (`AdminPrismaDatabase`);
  there is no per-request client and no client exposed outside the module.

## 3. Super Admin guard

`SuperAdminGuard` runs on every admin route and re-reads the facts on every request:

1. The bearer token is verified and the session row is read. An ended or expired session is
   refused with `403 FORBIDDEN` (`session_not_active`), not 401: the token is valid, the session
   is not, and the refusal is audited like every other one. Only a missing or unverifiable token
   is answered `401` by the global auth guard, before the admin boundary is reached.
2. `users.is_super_admin`, the account status and the session row are re-read on this request.
   A cached client role is never trusted, and a role claim inside the token is never trusted.
3. A refusal writes one `REJECTED` audit row, then answers `403 FORBIDDEN`. A revoked session,
   a disabled account, a cleared flag and an unverifiable identity all answer 403; the reason
   (`session_not_active`, `account_not_active`, `flag_cleared`, `identity_unverifiable`) goes to
   the audit row, never to the caller.

There is deliberately no `@Roles` metadata on admin controllers: `RolesGuard` would reject a
non-admin token before `SuperAdminGuard` runs, and the refusal would then not be audited
(ADM-03). The role check lives in the guard that audits what it refuses.

## 4. Server-side authorization behaviour

- The API is the authorization boundary. The Flutter guard is a UX boundary only; every admin
  request is authorized again on the server, and an operation the app believes it may call is
  still refused server-side if the facts changed.
- Tenant isolation is enforced by RLS on the application path and by explicit tenant predicates
  inside the admin transactions. An admin operation never widens a merchant's visibility.
- A refused or failed admin call never leaks a driver message or an internal reason: the
  `AdminErrorFilter` maps everything to the `{code, message, requestId}` envelope, and the audit
  row stores the reason, not the operator-visible text.

## 5. Tenant validation

- The tenant in a path is validated as a UUID (`path-uuid` in the route inventory) and must
  exist; a missing tenant is `404 NOT_FOUND`, not a silent no-op.
- Bodies are parsed with an exact-key rule: an unknown field is a `VALIDATION` rejection, so a
  body carrying `tenantId` on a route whose tenant comes from the path is refused instead of
  half-honoured.
- `code` is bounded and normalized, `name` is length-bounded, status is limited to
  `ACTIVE`/`SUSPENDED`, membership `role` to `MERCHANT`, and a user id must be a UUID.

## 6. Audit writer and redaction

- One row per admin call, written inside the same transaction as the operation, with actor,
  action, tenant, target, outcome (`ALLOWED`/`REJECTED`/`FAILED`), request id and time.
- S6 (system status) is not audited on success: spec 19.3 marks it as not audited. That exception
  is recorded in the route inventory, and a refused S6 call is still recorded, under its own action
  `ADMIN_STATUS_READ`, so the refusal is on the record and the S5 filter can select it.
- `detail` is written through an allowlist (`admin-rules.ts`): only known keys with primitive,
  bounded values survive, and an empty result stores `null`. The audit read (S5) never returns
  `detail` at all, so the operator sees who/what/when/outcome and never a stored payload.

## 7. Step-up authentication (D3) and the five-minute window

- `POST /admin/step-up` verifies the signed-in account's password with the same Argon2id
  verifier the login flow uses. A wrong password and an unverifiable account produce the same
  generic `403`, so the route cannot be used as an account oracle.
- A successful verification opens a window of `STEP_UP_WINDOW_MS` (five minutes, 300 s) bound to
  the session row. The window is enforced in three places: the guard, the service transaction
  (re-read before the write), and a table `CHECK` on the step-up row.
- The password is never stored, logged, cached or echoed. The Flutter dialog holds it in a
  `TextEditingController` that is disposed with the dialog.
- The step-up route carries an identity bucket (5 per minute per account) in addition to the ip
  bucket (20 per minute), because it verifies a password.

## 8. S3 and S4 enforcement

- S3 (`PATCH /admin/tenants/:tenantId`) and both S4 directions
  (`POST`/`DELETE /admin/tenants/:tenantId/memberships`) are behind `StepUpGuard` and re-checked
  inside the write transaction, so a window that expires between the guard and the write still
  refuses.
- The app repeats the write once after a fresh password when the API answers `STEP_UP_REQUIRED`;
  a second refusal is reported, not retried in a loop.
- A revoke keeps the membership row and sets its status, so a later grant reuses the row instead
  of creating a duplicate.

## 9. Admin route protection

- `ADMIN_ROUTE_INVENTORY` lists all eight admin operations with method, path, controller,
  handler, operation, authorization, step-up requirement, tenant validation, audited action and
  the tests that cover it. There are no exemptions.
- `admin-route-protection.assertion.ts` runs at boot and fails startup when a registered
  `/admin/*` route is missing from the inventory, when a route's guard chain does not match the
  inventory (step-up present or absent), or when an inventory row has no test named.
- The API contract now documents the same eight operations (`contracts/openapi.json`,
  generated from the controllers, 41 paths / 42 operations in total).

## 10. Flutter admin navigation

- `/admin/login`, `/admin`, `/admin/tenants/new`, `/admin/tenants/:tenantId/memberships`,
  `/admin/audit`, `/admin/status` are declared in `admin_route_policy.dart` as pure Dart, with
  the guard decision kept out of the widget tree so it can be tested without a router.
- `appRouteRedirect` sends a guest to `/admin/login` keeping the destination, never redirects a
  still-restoring session, and shows Access Denied to an ordinary signed-in user instead of
  signing them out. A Super Admin at the login route goes to the area.
- The store entry screen shows an Administration button only for a session the API reported as
  `SUPER_ADMIN`. It is a convenience, not a control.
- Admin strings live in both ARB files; the parity check is part of the local gate.

## 11. Known limitations (stated, not papered over)

1. **S7 (Gmail OAuth start) is not implemented, and is now an accepted deferral.** There is no
   server callback route and no redirect allowlist in the code; today's one-time authorization is
   the operator script `scripts/gmail-authorize.ts`. A server-side S7 would need a redirect URI, a
   callback route with the account allowlist and a token destination the server can write.
   On 10 December 2026 the user decided Option 1: the existing operator script
`scripts/gmail-authorize.ts` stays unchanged, and no Super Admin endpoint, no OAuth callback,
no redirect allowlist and no new OAuth architecture are added. That makes S7 an accepted,
documented deferral outside IP-8's delivered scope, not an open decision (user message
90687306, relayed by the main agent).
   The delivered surface is S1-S6 plus D3.
   Verification status, stated as it is: S7 has no code, no test, no CI run and no deployed
   evidence, because it is out of scope by that decision. It is neither implemented nor passed,
   and nothing in this repository should be read as a partial S7. Adding it would need a product
   decision first, not more testing.
2. **The rate limiter is in-memory per process.** `AdminThrottlerGuard` extends the Nest
   throttler with a per-instance store. It does not provide a distributed or global limit
   across serverless instances, and this documentation does not claim one. On a
   multi-instance deployment the effective limit is per instance.
3. **No device run for the Flutter area.** The Flutter evidence is analyzer, unit and widget
   tests. There is no Android SDK and no device in this environment.
4. **The audit table's growth policy** is not addressed by IP-8: no retention job, no
   partitioning. Reading it is bounded (100 rows per page), writing it is not capped.
5. **ADM-06 (post-suspend access within 60 seconds)** is covered by the RLS suite's suspend
   path, but the 60-second propagation claim depends on cache behaviour that IP-8 does not
   change and does not re-verify end to end.

## 12. Operational requirements

- `ADMIN_DATABASE_URL` must be set and reachable in every environment where the admin area is
  enabled; without it the admin routes answer `503` (fail closed).
- The `multistore_admin` role and its grants must be provisioned before the migration that adds
  `admin_step_up` runs; the migration creates the table with RLS and its `CHECK` constraints.
- The API must be deployed behind a proxy that terminates TLS and forwards the client address in
  the header the throttler's `trustedProxy` setting names. The Vercel proxy configuration for
  that header is **not verified** in this pass; it is recorded as an open item for G-12.
- Admin responses carry `Cache-Control: no-store` (`PrivateNoStoreInterceptor`).
