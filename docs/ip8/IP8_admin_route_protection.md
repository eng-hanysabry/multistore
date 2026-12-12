# IP-8 Phase 3 — mandatory admin route protection

Scope: the `/admin/*` surface of the API only (plan section 7). No Flutter work, no merge, nothing
converted out of Draft. This is the acceptance gate the plan calls mandatory: IP-8 backend is not
complete until every admin route has verified protection and automated coverage.

## The surface, as registered

Phase 1 estimated "approximately 34 admin routes". The implemented surface is **eight** routes,
because the approved surface is S1-S6 plus the D3 step-up endpoint, and S1-S5 collapse into one
handler per operation rather than one route per verb and resource. S7 (Gmail OAuth start) is an
accepted, documented out-of-scope deferral: on 10 December 2026 the user decided that the operator
script `scripts/gmail-authorize.ts` stays unchanged and that no server-side OAuth surface is added.
It therefore contributes no route.

| # | Method | Path | Controller.handler | Auth | Authorization | Step-up | Tenant/resource validation | Audit | Tests |
|---|---|---|---|---|---|---|---|---|---|
| 1 | GET | `/admin/tenants` | AdminTenantController.listTenants | JWT | SUPER_ADMIN, re-read per request | no | none | ADMIN_TENANT_LIST, ALLOWED/REJECTED | route sweep, admin-http S1 |
| 2 | POST | `/admin/tenants` | AdminTenantController.createTenant | JWT | SUPER_ADMIN, re-read per request | no | none | ADMIN_TENANT_CREATE, ALLOWED/REJECTED | route sweep, admin-http S2, duplicate 409, malformed 400 |
| 3 | PATCH | `/admin/tenants/:tenantId` | AdminTenantController.setTenantStatus | JWT | SUPER_ADMIN, re-read per request | **yes (D3)** | path UUID, row loaded on the admin connection, unknown id is 404 | ADMIN_TENANT_STATUS | route sweep, step-up missing/expired, unknown tenant, malformed id, admin-http S3 |
| 4 | POST | `/admin/tenants/:tenantId/memberships` | AdminMembershipController.grantMembership | JWT | SUPER_ADMIN, re-read per request | **yes (D3)** | path UUID; a `tenantId` in the body is rejected | ADMIN_MEMBERSHIP_GRANT | route sweep, admin-http S4 |
| 5 | DELETE | `/admin/tenants/:tenantId/memberships/:userId` | AdminMembershipController.revokeMembership | JWT | SUPER_ADMIN, re-read per request | **yes (D3)** | path UUIDs | ADMIN_MEMBERSHIP_REVOKE | route sweep, admin-http S4 |
| 6 | GET | `/admin/audit-log` | AdminAuditController.listAuditLog | JWT | SUPER_ADMIN, re-read per request | no | none | ADMIN_AUDIT_READ (the read is itself logged) | route sweep, admin-http S5 |
| 7 | GET | `/admin/status` | AdminStatusController.status | JWT | SUPER_ADMIN, re-read per request | no | none | not audited on success (spec 19.3); a refusal is recorded under `ADMIN_STATUS_READ` (19.4 rule 9) | route sweep, admin-http S6 |
| 8 | POST | `/admin/step-up` | AdminStepUpController.verify | JWT | SUPER_ADMIN, re-read per request | n/a (this is the step-up) | none | ADMIN_STEP_UP | route sweep, admin-http D3 |

Every row is also carried in code, in `src/modules/admin/domain/admin-route-inventory.ts`. That
file is the source of truth; this table is its documentation. A route that is not in the inventory
cannot boot.

## How protection is enforced, not assumed

Two mechanisms, because the plan explicitly forbids assuming a controller-level guard is enough:

1. **Per-controller guards, in a fixed order.** Each admin controller applies
   `@UseGuards(AdminThrottlerGuard, SuperAdminGuard)`, and the handlers the D3 plan puts behind
   step-up add `StepUpGuard`. The throttle runs first so a refused call cannot flood the audit
   table, and the Super Admin guard runs before any handler.
2. **A boot-time check over what Nest actually registered.**
   `AdminRouteProtectionAssertion` reads the controller and handler metadata from the module
   container, builds the effective guard list per route (controller plus handler, in Nest's order),
   and throws during `onModuleInit` if any `/admin/*` route is missing from the inventory, is
   missing either guard, has them in the wrong order, or carries the step-up guard when the
   inventory does not say it should (or lacks it when it does). An unprotected admin route is a
   startup failure, which is the last moment it is cheap to stop.

The pure rule lives in `domain/admin-route-protection-rules.ts` with the guard identities passed
in, so it can be driven by tests with exactly the mistakes it exists to catch: a route with no
inventory row, an inventory row with no route, a missing throttle guard, a missing Super Admin
guard, the wrong guard order, a missing step-up guard, and a step-up guard on a route that must not
have one.

## Negative coverage (plan 7.3)

Every item the plan lists, and where it is proven in
`test/rls/admin-route-protection.rls.spec.ts` unless noted:

| Required case | Result |
|---|---|
| Unauthenticated access | 401 `UNAUTHENTICATED` from the global auth guard, for every inventoried route |
| Authenticated ordinary user | 403 `FORBIDDEN` for every inventoried route, one REJECTED audit row each |
| User without Super Admin permission | the same case as above; the role claim is a filter, the database row is the authority |
| Revoked Super Admin | 403 on the next request after `is_super_admin` is cleared, disabled status, or a revoked session (proven in `admin-http.rls.spec.ts`) |
| Missing step-up | 403 `STEP_UP_REQUIRED` on S3 and S4 |
| Expired step-up | 403 `STEP_UP_REQUIRED` with a row whose five-minute window has closed (the table CHECK allows the row, so this is a real expiry) |
| Cross-tenant access | a Super Admin has no per-tenant ownership by design; the tenant is an explicit, validated parameter, an unknown id is 404, and the refusal is audited with that tenant id |
| Invalid resource access | unknown tenant 404, malformed tenant id 400 `VALIDATION` (and 403 before step-up, so a caller without a fresh password learns nothing about the resource) |
| Unauthorized methods or route variants | `DELETE /admin/tenants`, `PUT /admin/status`, `POST /admin/audit-log`, `PATCH /admin/step-up`, `GET /admin/tenants/:id/memberships` all 404 |
| Explicitly exempt routes | none. `ADMIN_ROUTE_EXEMPTIONS` is empty, because the specification justifies no exemption |

## Audit coverage (plan 7.4)

- Every admin operation except S6 is audited on success (spec 19.3), and every refusal on every
  admin route is audited as `REJECTED`, including a validation failure, a conflict and a missing
  step-up.
- A failure inside the write transaction is audited as `FAILED` outside that transaction, so a
  rolled-back operation still leaves a record.
- No admin route bypasses the shared architecture: the audit writer is the only thing that writes
  `audit_log`, and it is injected into the guards and the service, not into a controller.
- S6 is the one deliberate exception: a successful status read writes nothing, because spec 19.3
  marks it unaudited. A refused S6 call is still recorded, under its own action
  `ADMIN_STATUS_READ`, because a refusal is a security event and dropping it would leave a hole in
  the trail. The name is in `ADMIN_ACTIONS`, so S5 can filter on it. Rows written before
  2026-12-12 carry `ADMIN_UNRECOGNIZED_ROUTE` and are legacy: they are neither rewritten nor
  backfilled.

## STM-24 evidence (plan 7.5)

STM-24 is rate limiting: thresholds must trigger per IP and per account, the response must be 429
with `Retry-After`, and no permanent lockout may persist. For the admin surface:

- Policy table `ADMIN_RATE_LIMIT_POLICY`: reads 60 per origin per minute, writes 30, and
  `POST /admin/step-up` additionally 5 per minute per account (it verifies a password) with 20 per
  origin. A route with no entry falls back to 10 per origin and fails the coverage audit in
  `test/unit/admin-rules.spec.ts`.
- Proven behaviour: after the read limit is exceeded, `GET /admin/tenants` answers 429 with a
  `Retry-After` header, while a different admin route still answers 200 for the same Super Admin.
  The block is a per-origin bucket on one route, not a lockout of the account, and it clears when
  the one-minute window closes (in-memory timer, per application instance).
- The limiter is not a security boundary: authorization never depends on it. It exists so an
  unauthenticated or authenticated caller cannot turn the audit table into an unbounded write
  target.

## Regression

Non-admin endpoints are unaffected: `/health/live` still answers 200, `/auth/login` still answers
401 with `INVALID_CREDENTIALS` for a wrong password, and a Merchant token still works on non-admin
routes. The full existing suites were run with these changes and stay green.

## Known limits

- The boot check reads Nest's module container. A route mounted directly on the Express adapter,
  bypassing Nest's routing, would not be seen; nothing in this codebase does that, and the check is
  the only place that assumption lives.
- The throttle counters are per instance and in memory, so the 429 evidence is about one instance.
- S7 (Gmail OAuth start) is an accepted, documented out-of-scope deferral, so it contributes no
  route and there is no route protection of its own to verify.
