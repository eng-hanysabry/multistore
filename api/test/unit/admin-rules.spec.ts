import {
  ADMIN_ACTIONS,
  ADMIN_ACTION_NAMES,
  AUDIT_DETAIL_KEYS,
  AUDIT_OUTCOMES,
  AdminError,
  DEFAULT_PAGE_SIZE,
  MAX_PAGE_SIZE,
  STEP_UP_WINDOW_MS,
  isUuid,
  parseAuditQuery,
  parseListQuery,
  parseMembershipGrant,
  parseStepUp,
  parseTenantCreate,
  parseTenantStatus,
  sanitizeAuditDetail,
} from '../../src/modules/admin/domain/admin-rules';
import {
  ADMIN_RATE_LIMIT_FALLBACK,
  ADMIN_RATE_LIMIT_POLICY,
  adminPolicyFor,
  auditAdminRoutes,
} from '../../src/modules/admin/domain/admin-rate-limit-policy';

/**
 * IP-8 batch 1-2 domain rules (spec 19.1-19.5, ADM-01..06). These are the pure functions the
 * controllers, the guards and the service share, so a mistake here is a mistake in the admin
 * authorization surface itself: unknown fields must be rejected (5.4), page size bounded, and
 * the audit detail must never be able to carry a secret (6.8, ADM-03).
 */

const expectReason = (fn: () => unknown, reason: string): void => {
  try {
    fn();
  } catch (err) {
    expect(err).toBeInstanceOf(AdminError);
    expect((err as AdminError).code).toBe('VALIDATION');
    expect((err as AdminError).reason).toBe(reason);
    return;
  }
  throw new Error(`expected AdminError ${reason}`);
};

describe('IP-8 admin domain rules', () => {
  it('the audit vocabulary matches the audit_log CHECK and has one name per operation', () => {
    expect(AUDIT_OUTCOMES).toEqual(['ALLOWED', 'REJECTED', 'FAILED']);
    expect(new Set(ADMIN_ACTION_NAMES).size).toBe(ADMIN_ACTION_NAMES.length);
    expect(ADMIN_ACTION_NAMES).toContain(ADMIN_ACTIONS.tenantList);
    expect(ADMIN_ACTION_NAMES).toContain(ADMIN_ACTIONS.stepUp);
    // S6 is not audited on success (spec 19.3), but a refused S6 call has its own action name so
    // the S5 filter can select it (19.4 rule 9).
    expect(ADMIN_ACTION_NAMES).toContain(ADMIN_ACTIONS.statusRead);
    expect(ADMIN_ACTIONS.statusRead).toBe('ADMIN_STATUS_READ');
    expect(ADMIN_ACTION_NAMES.some((n) => n === 'ADMIN_UNRECOGNIZED_ROUTE')).toBe(false);
    expect(STEP_UP_WINDOW_MS).toBe(5 * 60_000);
  });

  it('S2 rejects an unknown field instead of stripping it, and validates the code shape', () => {
    expect(parseTenantCreate({ code: 'acme', name: 'Acme' })).toEqual({
      code: 'acme',
      name: 'Acme',
    });
    expectReason(
      () => parseTenantCreate({ code: 'acme', name: 'Acme', tenantId: 'x' }),
      'body_unknown_field',
    );
    expectReason(() => parseTenantCreate({ code: 'Acme', name: 'Acme' }), 'code_shape');
    expectReason(() => parseTenantCreate({ code: 'acme' }), 'name_required');
    expectReason(() => parseTenantCreate({ code: 'acme', name: '   ' }), 'name_empty');
    expectReason(() => parseTenantCreate('nope'), 'body_not_object');
  });

  it('S3 only accepts the two settable states; DELETED is never a request value', () => {
    expect(parseTenantStatus({ status: 'SUSPENDED' })).toEqual({ status: 'SUSPENDED' });
    expectReason(() => parseTenantStatus({ status: 'DELETED' }), 'status_value');
    expectReason(
      () => parseTenantStatus({ status: 'ACTIVE', tenantId: 'x' }),
      'body_unknown_field',
    );
  });

  it('S4 takes the tenant from the path and never from the body', () => {
    const userId = '00000000-0000-4000-8000-000000000001';
    expect(parseMembershipGrant({ userId })).toEqual({ userId, role: 'MERCHANT' });
    expectReason(() => parseMembershipGrant({ userId, tenantId: userId }), 'body_unknown_field');
    expectReason(() => parseMembershipGrant({ userId: 'not-a-uuid' }), 'userId_not_uuid');
    expectReason(() => parseMembershipGrant({ userId, role: 'OWNER' }), 'role_value');
  });

  it('D3 accepts exactly one password field and nothing else', () => {
    expect(parseStepUp({ password: 'pw' })).toEqual({ password: 'pw' });
    expectReason(() => parseStepUp({ password: '' }), 'password_shape');
    expectReason(() => parseStepUp({ password: 'pw', mode: 'MERCHANT' }), 'body_unknown_field');
    expectReason(() => parseStepUp({}), 'password_shape');
  });

  it('pagination is bounded and defaults to one page of at most 100 rows', () => {
    expect(parseListQuery({})).toEqual({ limit: DEFAULT_PAGE_SIZE });
    expect(MAX_PAGE_SIZE).toBe(100);
    expect(parseListQuery({ limit: '10' }).limit).toBe(10);
    expectReason(() => parseListQuery({ limit: '1000' }), 'limit_range');
    expectReason(() => parseListQuery({ limit: '0' }), 'limit_range');
    expectReason(() => parseListQuery({ limit: '10', tenantId: 'x' }), 'query_unknown_field');
  });

  it('S5 only allows the known actions, known outcomes and a non-inverted range', () => {
    expect(parseAuditQuery({})).toEqual({ limit: DEFAULT_PAGE_SIZE });
    expect(parseAuditQuery({ action: ADMIN_ACTIONS.tenantCreate }).action).toBe(
      ADMIN_ACTIONS.tenantCreate,
    );
    expectReason(() => parseAuditQuery({ action: 'SELECT * FROM audit_log' }), 'action_unknown');
    expectReason(() => parseAuditQuery({ outcome: 'MAYBE' }), 'outcome_value');
    expectReason(
      () =>
        parseAuditQuery({
          from: '2026-12-09T10:00:00.000Z',
          to: '2026-12-09T09:00:00.000Z',
        }),
      'range_inverted',
    );
    expectReason(() => parseAuditQuery({ from: '2026-12-09' }), 'from_shape');
  });

  it('audit detail drops everything outside the allowlist, so a secret cannot be stored', () => {
    expect(
      sanitizeAuditDetail({
        reason: 'step_up_required',
        tenantStatus: 'ACTIVE',
        password: 'hunter2',
        token: 'jwt',
        authorization: 'Bearer x',
        body: { password: 'hunter2' },
        headers: { cookie: 'a=b' },
      }),
    ).toEqual({ reason: 'step_up_required', tenantStatus: 'ACTIVE' });

    // Bounded: a long value is truncated rather than stored whole.
    const long = 'x'.repeat(500);
    const out = sanitizeAuditDetail({ reason: long });
    expect(out).not.toBeNull();
    expect((out as Record<string, string | undefined>)['reason']?.length).toBe(120);

    // Nested objects and non-finite numbers are dropped even under an allowed key.
    expect(sanitizeAuditDetail({ reason: { nested: true } as never })).toBeNull();
    expect(sanitizeAuditDetail({ pageSize: Number.NaN })).toBeNull();
    expect(sanitizeAuditDetail({})).toBeNull();
    expect(sanitizeAuditDetail(undefined)).toBeNull();
    expect(AUDIT_DETAIL_KEYS).not.toContain('password');
  });

  it('isUuid is strict about the shape it accepts', () => {
    expect(isUuid('00000000-0000-4000-8000-000000000001')).toBe(true);
    expect(isUuid('00000000-0000-4000-8000-00000000001')).toBe(false);
    expect(isUuid("' OR 1=1 --")).toBe(false);
    expect(isUuid(7)).toBe(false);
  });

  it('every admin route has a throttle policy, and the write routes are the tighter ones', () => {
    const policy = ADMIN_RATE_LIMIT_POLICY;
    const keys = Object.keys(policy);
    expect(keys.length).toBe(8);
    for (const key of keys) {
      expect(policy[key]?.ip).toBeGreaterThan(0);
      expect([
        'AdminTenantController',
        'AdminAuditController',
        'AdminStatusController',
        'AdminMembershipController',
        'AdminStepUpController',
      ]).toContain(key.split('.')[0]);
    }
    // A route with no entry is limited by the fallback instead of being left unlimited.
    expect(adminPolicyFor({ controller: 'AdminTenantController', method: 'unknown' })).toEqual(
      ADMIN_RATE_LIMIT_FALLBACK,
    );
    // Coverage audit: empty means the table covers every declared route.
    const declared = keys.map((k) => ({
      controller: k.split('.')[0] as string,
      method: k.split('.')[1] as string,
    }));
    expect(auditAdminRoutes(declared)).toEqual([]);
    expect(
      auditAdminRoutes([
        ...declared,
        { controller: 'AdminTenantController', method: 'deleteTenant' },
      ]),
    ).toEqual([{ controller: 'AdminTenantController', method: 'deleteTenant' }]);
    // Step-up verifies a password, so it is the only identity-scoped route.
    expect(policy['AdminStepUpController.verify']?.identity).toBe(5);
    expect(keys.filter((k) => policy[k]?.identity !== undefined)).toEqual([
      'AdminStepUpController.verify',
    ]);
    // Reads are looser than writes.
    expect(policy['AdminTenantController.listTenants']?.ip).toBeGreaterThan(
      policy['AdminTenantController.createTenant']?.ip as number,
    );
  });
});
