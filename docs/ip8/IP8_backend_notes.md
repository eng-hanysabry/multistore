# IP-8 admin foundation — backend implementation notes

Scope: the backend half of IP-8 only (Phase 1 preflight and Phase 2 batches 1-4 of the approved
execution plan). The mandatory admin route protection and the Flutter admin area are separate
later phases and are not touched here. No Gate, Debt or STM status is changed by this document.

## What this adds

| Piece | Where |
| --- | --- |
| `SUPER_ADMIN` session role, `admin_step_up` table, `FAILED` audit outcome | `prisma/migrations/20261209170000_ip8_admin_foundation/migration.sql` |
| Admin domain rules, error vocabulary, audit redaction | `src/modules/admin/domain/admin-rules.ts` |
| Admin ports and injection tokens | `src/modules/admin/domain/admin-ports.ts` |
| Per-route rate-limit policy | `src/modules/admin/domain/admin-rate-limit-policy.ts` |
| Audit writer, `AdminService` (S1-S5), step-up service (D3), status service (S6) | `src/modules/admin/application/` |
| Privileged admin connection, repository, identity reader | `src/modules/admin/infrastructure/` |
| Guards, error filter, throttle guard, five controllers | `src/modules/admin/presentation/` |
| Module wiring | `src/modules/admin/admin.module.ts`, `src/app.module.ts` |
| Auth changes: role assignment at login, flag re-check on refresh | `src/modules/auth/` |

Operations: S1 list tenants, S2 create tenant, S3 set tenant status (step-up), S4 grant and
revoke a membership (step-up), S5 read the audit log, S6 system status. **S7 (Gmail OAuth start)
is not implemented**; see the last section.

## The four decisions worth knowing

1. **Parsing lives in the service, not only in a DTO.** The global `ValidationPipe` rejects a bad
   body before the handler runs, and a request that never reaches the handler cannot be audited.
   ADM-03 requires every admin call to leave an audit row, including refused ones, so the
   controllers take the raw body and query and the service parses them with exact key lists
   (unknown fields are rejected, not stripped). A malformed admin call is therefore one audited
   `REJECTED` row, and a caller cannot smuggle a `tenantId`, a role or an actor into an admin
   body.
2. **The role claim is a filter; the database is the authority.** `SuperAdminGuard` requires the
   token's role to be `SUPER_ADMIN`, then re-reads `users.is_super_admin`, `users.status` and the
   session row on every request through the ordinary application connection, so a revoked flag, a
   disabled account, a logged-out session or a deleted user stops working inside the access
   token's 15-minute lifetime. The admin connection is not touched for the check.
3. **Step-up is bound to the session, and checked twice.** `admin_step_up` holds one row per
   successful password re-entry with a table CHECK that the window is at most five minutes.
   `StepUpGuard` reads it before the handler and `AdminService` reads it again inside the write
   transaction, so neither an expired window nor a concurrent request can slip between the two.
   A step-up earned in one session does not authorise another session of the same account.
4. **`ADMIN_DATABASE_URL` is optional and fails closed.** When it is absent the API still boots
   and every tenant-facing route works; `UnavailableAdminDatabase` answers a safe 503 rather than
   letting an admin operation run on the application connection. `credential-isolation.spec.ts`
   now enforces that the admin credential is named only in `src/modules/admin/**` and the config
   parser, and that only the admin module tree imports the admin client.

## Findings recorded rather than papered over

- **An unauthenticated call to `/admin/*` writes no audit row.** The global `JwtAuthGuard`
  refuses it before any admin route guard runs. Every attributable refusal (wrong role, revoked
  flag, disabled account, revoked session, missing step-up, validation, conflict) is audited.
  Auditing anonymous 401s would turn `audit_log` into an unauthenticated write target, which is
  why the throttle guard sits first and why the limit is per origin.
- **An `ALLOWED` tenant-create row originally carried `tenant_id = NULL`**, so S5 could not
  filter a create by the tenant it created. The audit target is now refined with the created id.
- **A refused `POST /admin/step-up` was recorded under the generic route marker** because the
  handler had no action name. It is now named `ADMIN_STEP_UP`. S6 keeps the generic marker for
  refusals only: spec 19.3 marks S6 as not audited, so a successful status read writes nothing,
  while a refusal is still recorded.
- **A revoked session answers 403, not 401**, because the access token is still a valid JWT and
  the admin boundary's own session re-read is what refuses it. That is the boundary working; the
  status code difference is documented here so it is not read as a bug.

## Rate limits

The table is `ADMIN_RATE_LIMIT_POLICY`, one entry per controller method, with a fallback of 10
requests per origin per minute for any route that has no entry (so a new route is limited rather
than unlimited until its policy is added). Reads are 60 per origin per minute, writes 30, and
`POST /admin/step-up` also has an identity bucket of 5 per minute per account because it verifies
a password. Like the auth and public-catalog limiters these are per application instance and
in-memory: they bound abuse, and authorization never depends on them.

## S7 is not implemented

S7 is "start the one-time Gmail OAuth authorization" (spec 9.1.1 operator-only flow), audited,
with state and callback protection. The API has no OAuth callback route at all today: the one-time
authorization is `scripts/gmail-authorize.ts`, a loopback flow whose refresh token is copied into
the environment, and the 9.1.1 callback allowlist exists nowhere in the code. A server-side S7
means adding a redirect URI, a callback route with the account allowlist check and a token
destination the server can write, which is new integration architecture rather than a reuse of
what exists. It is left out and reported instead of invented. On 10 December 2026 the user decided Option 1: the existing operator script `scripts/gmail-authorize.ts` stays unchanged, and no Super Admin endpoint, no OAuth callback, no redirect allowlist and no new OAuth architecture are added. That makes S7 an accepted, documented deferral outside IP-8's delivered scope, not an open decision (user message 90687306, relayed by the main agent).
IP-8 is complete as delivered. S7 is an accepted, documented out-of-scope deferral, not open work and not a pending decision, and no gate is passed or closed by that.

## Tests

- `test/unit/admin-rules.spec.ts`: parsing and unknown-field rejection, page bounds, audit
  vocabulary, audit-detail redaction (a password, a token or a body can never be stored), throttle
  table coverage and the step-up identity bucket.
- `test/rls/admin-http.rls.spec.ts`: the real Nest app against real PostgreSQL with RLS on and
  `ADMIN_DATABASE_URL` as `multistore_admin` on the local test database. Covers 401 without a
  token, 403 and one audited refusal on every admin route for a Merchant token, S1/S2 allowed and
  audited, duplicate code 409, malformed body 400 with an audit row, flag/status/session
  revocation, S3/S4 step-up refusal and success, a step-up not reusable across sessions, the
  tenant id coming from the path, S5 filters and the absent `detail` column, and S6 without a
  Gmail call.
- `test/unit/credential-isolation.spec.ts` was updated, not deleted: the admin credential is
  allowed only inside the admin module tree and the config parser.
