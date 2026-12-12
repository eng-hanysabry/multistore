# STM-24 evidence: complete admin route protection

Status: evidence record only. STM-24 is one of the test rows G-12 depends on, and G-12 remains
**OPEN** with `AVAILABLE EVIDENCE — PENDING SIGN-OFF`. Nothing here closes it.

STM-24 (spec 8.8) requires rate limiting on auth endpoints, discovery, search and admin
endpoints: thresholds trigger per IP and per account, there is no permanent lockout, a limited
caller gets `429` with `Retry-After`, a later legitimate attempt succeeds, and no lockout flag
persists.

## 1. Route inventory

Eight admin operations, from `api/src/modules/admin/domain/admin-route-inventory.ts` (the same
list the boot assertion checks against the live router). There are no exemptions.

| # | Method | Path | Controller.handler | Operation | Step-up | Tenant validation | Audited action | Rate limit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | GET | `/admin/tenants` | `AdminTenantController.listTenants` | S1 | no | none | `ADMIN_TENANT_LIST` | 60/min per ip |
| 2 | POST | `/admin/tenants` | `AdminTenantController.createTenant` | S2 | no | none | `ADMIN_TENANT_CREATE` | 30/min per ip |
| 3 | PATCH | `/admin/tenants/:tenantId` | `AdminTenantController.setTenantStatus` | S3 | **yes** | path-uuid | `ADMIN_TENANT_STATUS` | 30/min per ip |
| 4 | POST | `/admin/tenants/:tenantId/memberships` | `AdminMembershipController.grantMembership` | S4 | **yes** | path-uuid | `ADMIN_MEMBERSHIP_GRANT` | 30/min per ip |
| 5 | DELETE | `/admin/tenants/:tenantId/memberships/:userId` | `AdminMembershipController.revokeMembership` | S4 | **yes** | path-uuid | `ADMIN_MEMBERSHIP_REVOKE` | 30/min per ip |
| 6 | GET | `/admin/audit-log` | `AdminAuditController.listAuditLog` | S5 | no | none | `ADMIN_AUDIT_READ` | 60/min per ip |
| 7 | GET | `/admin/status` | `AdminStatusController.status` | S6 | no | none | not audited (spec 19.3) | 60/min per ip |
| 8 | POST | `/admin/step-up` | `AdminStepUpController.verify` | D3 | n/a | none | `ADMIN_STEP_UP` | 5/min per account **and** 20/min per ip |

A route with no policy entry is limited by the fail-closed fallback (10/min per ip) and the
coverage audit fails until its real policy is added, so a new admin route cannot ship unlimited.

S7 (Gmail OAuth start) has no route, so it has no inventory row. It is not implemented, and the
user has accepted it as a deferral: the operator script stays and no server-side OAuth surface is
added (user message 90687306). The inventory's completeness claim is completeness over what exists.

## 2. Authorization matrix

Every row carries the same authorization (`jwt + super_admin`, `ADMIN_AUTHORIZATION`). The
columns record what the negative sweep actually asserts.

| # | Guest | Customer | Merchant | Super Admin without step-up | Super Admin with step-up | Forged `SUPER_ADMIN` claim |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 401 | 403 | 403 | 200 | n/a | 403 |
| 2 | 401 | 403 | 403 | 201 | n/a | 403 |
| 3 | 401 | 403 | 403 | 403 `STEP_UP_REQUIRED` | 200 | 403 |
| 4 | 401 | 403 | 403 | 403 `STEP_UP_REQUIRED` | 200 | 403 |
| 5 | 401 | 403 | 403 | 403 `STEP_UP_REQUIRED` | 204 | 403 |
| 6 | 401 | 403 | 403 | 200 | n/a | 403 |
| 7 | 401 | 403 | 403 | 200 | n/a | 403 |
| 8 | 401 | 403 | 403 | 200 (this is the step-up) | n/a | 403 |

A refusal is `403` and an absent session is `401`; a forged role claim never reaches an admin
handler because the guard re-reads `users.is_super_admin` on every request.

## 3. Negative test results

`api/test/rls/admin-route-protection.rls.spec.ts` (9 cases) and
`api/test/rls/admin-http.rls.spec.ts` (11 cases) were executed locally on 2026-12-09 against
PostgreSQL 16.16 with RLS on, as part of `npm run test:rls` (24 suites / 346 tests, all
passing). They cover:

- a route-by-route sweep over the inventory asserting each route exists, is protected, and
  carries step-up exactly where the inventory says;
- the boot assertion failing when a route is removed from the inventory or when its guard chain
  loses step-up (assertion unit tests);
- Guest, Customer and Merchant refusals with the audit row written for each refusal;
- a forged `SUPER_ADMIN` claim refused;
- tenant validation: missing tenant → `404`, malformed path tenant → `400`, a body carrying
  `tenantId` on a path-tenant route → `400`;
- an unknown query key on S1/S5 → `400`.

## 4. Step-up test results

- S3, S4 grant and S4 revoke without a window → `403 STEP_UP_REQUIRED`, no write, one `REJECTED`
  audit row.
- With a fresh window → the write lands, one `ALLOWED` audit row.
- With an expired window → refused, and the app asks for the password once more (widget test
  `admin_flows_test.dart`, "an expired five-minute window asks for the password again").
- A wrong password → the same generic `403` as an unverifiable account; no write; audited.
- The in-transaction re-check is covered by the service tests (a window that expires between the
  guard and the write still refuses).

## 5. Audit coverage

| Route | Audited | Refusal audited | Failure audited |
| --- | --- | --- | --- |
| 1-6, 8 | yes | yes | yes (`FAILED`) |
| 7 (S6) | no, by specification (19.3) | yes | n/a |

The S5 read is itself audited, so reading the audit log cannot bypass the trail it exposes. The
`detail` column is allowlisted on write and never returned on read.

## 6. Justified exemptions

None. The inventory has no `exemptReason` on any row, and the boot assertion fails on an
unprotected `/admin/*` route rather than warning.

## 7. Remaining limitations

1. **The limiter is in-memory per process.** The thresholds above hold per instance. Nothing in
   this record claims a distributed or global limit across serverless instances, and G-12 stays
   open partly because of that.
2. **The proxy hop is not verified.** The throttler's client address depends on the proxy
   forwarding the header its `trustedProxy` setting names; the Vercel configuration for that was
   not inspected in this pass.
3. **STM-24's auth-endpoint half is outside IP-8.** The auth, discovery and search buckets are
   G-12's existing scope; this record covers the admin endpoints only.
4. **Per-test visibility in CI** is suite-level, not per case.
