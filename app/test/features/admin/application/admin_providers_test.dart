import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/admin/admin.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// The admin notifiers on their own (IP-8 Phase 4): what the screens rely on
/// for paging, filters, refusals and the write guards. Real ApiClient, real
/// session, fake HTTP adapter only.
void main() {
  const tenantId = '11111111-1111-1111-1111-111111111111';
  const otherId = '55555555-5555-5555-5555-555555555555';
  const userId = '22222222-2222-2222-2222-222222222222';

  Map<String, Object?> tenantJson({
    String id = tenantId,
    String code = 'acme',
    String status = 'ACTIVE',
  }) => {
    'id': id,
    'code': code,
    'name': code.toUpperCase(),
    'status': status,
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
  };

  Map<String, Object?> auditJson({String outcome = 'ALLOWED'}) => {
    'id': '44444444-4444-4444-4444-444444444444',
    'occurredAt': '2026-12-09T10:00:00.000Z',
    'actorUserId': userId,
    'actorRole': 'SUPER_ADMIN',
    'action': 'ADMIN_TENANT_LIST',
    'tenantId': null,
    'targetType': null,
    'targetId': null,
    'outcome': outcome,
    'requestId': 'req-1',
  };

  late MerchantHarness h;

  setUp(() => h = MerchantHarness(role: 'SUPER_ADMIN'));
  tearDown(() => h.dispose());

  group('S1 tenants', () {
    test(
      'a second page is appended and the cursor is cleared at the end',
      () async {
        h.adapter.onGet(
          '/admin/tenants',
          FakeResponse(200, {
            'items': [tenantJson()],
            'nextCursor': 'c1',
          }),
        );
        h.adapter.onGet(
          '/admin/tenants',
          FakeResponse(200, {
            'items': [tenantJson(id: otherId, code: 'globex')],
            'nextCursor': null,
          }),
        );
        h.container.listen(adminTenantsProvider, (_, _) {});
        await h.settle();
        await h.settle();
        expect(h.container.read(adminTenantsProvider).tenants, hasLength(1));

        await h.container.read(adminTenantsProvider.notifier).loadMore();
        await h.settle();

        final state = h.container.read(adminTenantsProvider);
        expect(state.status, AdminListStatus.ready);
        expect(state.tenants.map((t) => t.code), ['acme', 'globex']);
        expect(state.hasMore, isFalse);
        expect(state.loadingMore, isFalse);
      },
    );

    test(
      'a failed page keeps the rows already shown and reports why',
      () async {
        h.adapter.onGet(
          '/admin/tenants',
          FakeResponse(200, {
            'items': [tenantJson()],
            'nextCursor': 'c1',
          }),
        );
        h.adapter.onGet('/admin/tenants', const FakeResponse.offline());
        h.container.listen(adminTenantsProvider, (_, _) {});
        await h.settle();
        await h.settle();

        await h.container.read(adminTenantsProvider.notifier).loadMore();
        await h.settle();

        final state = h.container.read(adminTenantsProvider);
        expect(state.tenants, hasLength(1), reason: 'nothing is thrown away');
        expect(state.failure?.kind, AdminFailureKind.network);
        expect(state.status, AdminListStatus.ready);
        expect(state.loadingMore, isFalse);
      },
    );

    test('a second load more while one is in flight is ignored', () async {
      final gate = Completer<void>();
      h.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson()],
          'nextCursor': 'c1',
        }),
      );
      h.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson(id: otherId, code: 'globex')],
          'nextCursor': null,
        }, gate: gate.future),
      );
      h.container.listen(adminTenantsProvider, (_, _) {});
      await h.settle();
      await h.settle();

      final notifier = h.container.read(adminTenantsProvider.notifier);
      final first = notifier.loadMore();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await notifier.loadMore();
      expect(
        h.adapter.requests.where((u) => u.path == '/admin/tenants').length,
        2,
        reason: 'the duplicate tap must not send a second request',
      );
      gate.complete();
      await first;
      await h.settle();
      expect(h.container.read(adminTenantsProvider).tenants, hasLength(2));
    });

    test('a refused list becomes Access Denied, not a retry loop', () async {
      h.adapter.onGet(
        '/admin/tenants',
        const FakeResponse(403, {'code': 'FORBIDDEN', 'message': 'forbidden'}),
      );
      h.container.listen(adminTenantsProvider, (_, _) {});
      await h.settle();
      await h.settle();

      final state = h.container.read(adminTenantsProvider);
      expect(state.status, AdminListStatus.denied);
      expect(state.failure?.isAccessLoss, isTrue);
      expect(h.adapter.requests, hasLength(1), reason: 'no automatic retry');
    });
  });

  group('S5 audit', () {
    test('a filter change is sent and load more keeps it', () async {
      h.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditJson()],
          'nextCursor': null,
        }),
      );
      h.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditJson(outcome: 'FAILED')],
          'nextCursor': 'a1',
        }),
      );
      h.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditJson(outcome: 'REJECTED')],
          'nextCursor': null,
        }),
      );
      h.container.listen(adminAuditProvider, (_, _) {});
      await h.settle();
      await h.settle();

      final notifier = h.container.read(adminAuditProvider.notifier);
      await notifier.applyFilter(
        const AdminAuditFilter(outcome: 'FAILED', action: 'ADMIN_TENANT_LIST'),
      );
      await h.settle();
      expect(h.container.read(adminAuditProvider).entries, hasLength(1));
      expect(h.container.read(adminAuditProvider).hasMore, isTrue);

      await notifier.loadMore();
      await h.settle();

      final state = h.container.read(adminAuditProvider);
      expect(state.entries, hasLength(2));
      expect(state.hasMore, isFalse);
      final last = h.adapter.requests.last;
      expect(last.queryParameters['outcome'], 'FAILED');
      expect(last.queryParameters['action'], 'ADMIN_TENANT_LIST');
      expect(last.queryParameters['cursor'], 'a1');
    });

    test('a failed page keeps the entries and reports the failure', () async {
      h.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditJson()],
          'nextCursor': 'a1',
        }),
      );
      h.adapter.onGet('/admin/audit-log', const FakeResponse.offline());
      h.container.listen(adminAuditProvider, (_, _) {});
      await h.settle();
      await h.settle();

      await h.container.read(adminAuditProvider.notifier).loadMore();
      await h.settle();

      final state = h.container.read(adminAuditProvider);
      expect(state.entries, hasLength(1));
      expect(state.failure?.kind, AdminFailureKind.network);
      expect(state.loadingMore, isFalse);
    });

    test('a refused log is Access Denied', () async {
      h.adapter.onGet(
        '/admin/audit-log',
        const FakeResponse(403, {'code': 'FORBIDDEN', 'message': 'forbidden'}),
      );
      h.container.listen(adminAuditProvider, (_, _) {});
      await h.settle();
      await h.settle();
      expect(
        h.container.read(adminAuditProvider).status,
        AdminListStatus.denied,
      );
    });
  });

  group('S6 status', () {
    test(
      'an unavailable database is reported, then a retry succeeds',
      () async {
        h.adapter.onGet(
          '/admin/status',
          const FakeResponse(503, {'code': 'UNAVAILABLE', 'message': 'down'}),
        );
        h.adapter.onGet(
          '/admin/status',
          const FakeResponse(200, {
            'database': 'up',
            'rlsCanary': 'ok',
            'mail': {'status': 'DEGRADED', 'reason': 'no key'},
          }),
        );
        h.container.listen(adminStatusProvider, (_, _) {});
        await h.settle();
        await h.settle();

        var state = h.container.read(adminStatusProvider);
        expect(state.status, AdminListStatus.error);
        expect(state.failure?.kind, AdminFailureKind.unavailable);

        await h.container.read(adminStatusProvider.notifier).refresh();
        await h.settle();
        state = h.container.read(adminStatusProvider);
        expect(state.status, AdminListStatus.ready);
        expect(state.value, isNotNull);
      },
    );
  });

  group('D3 step-up and the writes it protects', () {
    test(
      'a refused step-up returns the failure and leaves nothing busy',
      () async {
        h.adapter.onPost(
          '/admin/step-up',
          const FakeResponse(403, {'code': 'FORBIDDEN', 'message': 'refused'}),
        );
        h.container.listen(adminActionsProvider, (_, _) {});
        final failure = await h.container
            .read(adminActionsProvider.notifier)
            .stepUp('wrong-password');
        expect(failure?.kind, AdminFailureKind.forbidden);
        expect(h.container.read(adminActionsProvider), isFalse);
      },
    );

    test('a status change replaces the row with the server answer', () async {
      h.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson()],
          'nextCursor': null,
        }),
      );
      h.adapter.onPatch(
        '/admin/tenants/$tenantId',
        FakeResponse(200, tenantJson(status: 'SUSPENDED')),
      );
      h.container.listen(adminTenantsProvider, (_, _) {});
      h.container.listen(adminActionsProvider, (_, _) {});
      await h.settle();
      await h.settle();

      final result = await h.container
          .read(adminActionsProvider.notifier)
          .setTenantStatus(tenantId: tenantId, status: 'SUSPENDED');
      await h.settle();

      expect(result.ok, isTrue);
      expect(result.value?.status, 'SUSPENDED');
      final row = h.container.read(adminTenantsProvider).tenants.single;
      expect(row.status, 'SUSPENDED');
      expect(h.container.read(adminActionsProvider), isFalse);
    });

    test('a created tenant is prepended to the list', () async {
      h.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson()],
          'nextCursor': null,
        }),
      );
      h.adapter.onPost(
        '/admin/tenants',
        FakeResponse(201, tenantJson(id: otherId, code: 'globex')),
      );
      h.container.listen(adminTenantsProvider, (_, _) {});
      h.container.listen(adminActionsProvider, (_, _) {});
      await h.settle();
      await h.settle();

      final result = await h.container
          .read(adminActionsProvider.notifier)
          .createTenant(code: 'globex', name: 'GLOBEX');
      await h.settle();

      expect(result.ok, isTrue);
      expect(
        h.container.read(adminTenantsProvider).tenants.map((t) => t.code),
        ['globex', 'acme'],
      );
    });

    test(
      'a refused grant and a refused revoke both report the failure',
      () async {
        h.adapter.onPost(
          '/admin/tenants/$tenantId/memberships',
          const FakeResponse(409, {'code': 'CONFLICT', 'message': 'exists'}),
        );
        h.adapter.onDelete(
          '/admin/tenants/$tenantId/memberships/$userId',
          const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'gone'}),
        );
        h.container.listen(adminActionsProvider, (_, _) {});
        final actions = h.container.read(adminActionsProvider.notifier);

        final granted = await actions.grantMembership(
          tenantId: tenantId,
          userId: userId,
        );
        final revoked = await actions.revokeMembership(
          tenantId: tenantId,
          userId: userId,
        );

        expect(granted?.kind, AdminFailureKind.conflict);
        expect(revoked?.kind, AdminFailureKind.notFound);
        expect(h.container.read(adminActionsProvider), isFalse);
      },
    );

    test(
      'a second write while one is in flight is refused, not queued',
      () async {
        final gate = Completer<void>();
        h.adapter.onPatch(
          '/admin/tenants/$tenantId',
          FakeResponse(200, tenantJson(status: 'SUSPENDED'), gate: gate.future),
        );
        h.container.listen(adminActionsProvider, (_, _) {});
        h.container.listen(adminTenantsProvider, (_, _) {});
        await h.settle();
        final actions = h.container.read(adminActionsProvider.notifier);

        final first = actions.setTenantStatus(
          tenantId: tenantId,
          status: 'SUSPENDED',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        final second = await actions.setTenantStatus(
          tenantId: tenantId,
          status: 'ACTIVE',
        );
        expect(second.ok, isFalse);
        expect(second.failure?.kind, AdminFailureKind.unexpected);
        gate.complete();
        await first;
        await h.settle();
      },
    );
  });
}
