import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// The admin area's behaviour beyond the happy path (IP-8 Phase 4): paging,
/// filter changes, a refused step-up, the expired five-minute window, and the
/// same screens in Arabic. Everything runs over the real router, session
/// controller and admin data layer; only the HTTP adapter is faked.
void main() {
  const tenantId = '11111111-1111-1111-1111-111111111111';
  const otherTenantId = '55555555-5555-5555-5555-555555555555';
  const userId = '22222222-2222-2222-2222-222222222222';

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Map<String, Object?> tenant({
    String id = tenantId,
    String code = 'acme',
    String name = 'Acme',
    String status = 'ACTIVE',
  }) => {
    'id': id,
    'code': code,
    'name': name,
    'status': status,
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
  };

  Map<String, Object?> auditRow({
    String id = '44444444-4444-4444-4444-444444444444',
    String outcome = 'ALLOWED',
  }) => {
    'id': id,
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

  /// Requests whose path contains [fragment], optionally of one method only.
  int calls(MerchantApp app, String fragment, {String? method}) {
    var n = 0;
    for (var i = 0; i < app.adapter.requests.length; i++) {
      if (!app.adapter.requests[i].path.contains(fragment)) continue;
      if (method != null && app.adapter.methods[i] != method) continue;
      n++;
    }
    return n;
  }

  FakeResponse stepUpOk() => const FakeResponse(200, {
    'expiresAt': '2026-12-09T10:05:00.000Z',
    'validForSeconds': 300,
  });

  group('S1 paging', () {
    testWidgets('load more appends the second page and stops at the last one', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant()],
          'nextCursor': 'cursor-1',
        }),
      );
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant(id: otherTenantId, code: 'globex', name: 'Globex')],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin');
      expect(find.text('Acme'), findsOneWidget);
      expect(find.byKey(const Key('adminTenantsLoadMore')), findsOneWidget);

      await t.tap(find.byKey(const Key('adminTenantsLoadMore')));
      await t.pumpAndSettle();

      expect(find.text('Acme'), findsOneWidget);
      expect(find.text('Globex'), findsOneWidget);
      expect(
        find.byKey(const Key('adminTenantsLoadMore')),
        findsNothing,
        reason: 'a null cursor means there is no further page',
      );
      final cursors = app.adapter.requests
          .where((u) => u.path.contains('/admin/tenants'))
          .map((u) => u.queryParameters['cursor'])
          .toList();
      expect(cursors, [null, 'cursor-1']);
    });
  });

  group('S3 behind D3', () {
    testWidgets('a refused step-up reports the failure and patches nothing', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant()],
          'nextCursor': null,
        }),
      );
      app.adapter.onPost(
        '/admin/step-up',
        const FakeResponse(403, {
          'code': 'FORBIDDEN',
          'reason': 'step_up_failed',
        }),
      );
      await app.pump(t, location: '/admin');
      await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminTenantAction_acme')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'wrong-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      expect(
        find.text('This account is not allowed to perform admin operations.'),
        findsOneWidget,
      );
      expect(app.hits('/admin/step-up'), 1);
      expect(
        calls(app, '/admin/tenants/', method: 'PATCH'),
        0,
        reason: 'no status write may follow a refused step-up',
      );
    });

    testWidgets('an expired five-minute window asks for the password again', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant()],
          'nextCursor': null,
        }),
      );
      app.adapter.onPost('/admin/step-up', stepUpOk());
      app.adapter.onPost('/admin/step-up', stepUpOk());
      app.adapter.onPatch(
        '/admin/tenants/$tenantId',
        const FakeResponse(403, {
          'code': 'STEP_UP_REQUIRED',
          'message': 'step up required',
        }),
      );
      app.adapter.onPatch(
        '/admin/tenants/$tenantId',
        FakeResponse(200, tenant(status: 'SUSPENDED')),
      );
      await app.pump(t, location: '/admin');
      await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminTenantAction_acme')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'secret-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      // The first write answered STEP_UP_REQUIRED, so the dialog is back.
      expect(
        find.byKey(const Key('adminStepUpPasswordField')),
        findsOneWidget,
        reason: 'the expired window must ask again, not fail silently',
      );
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'secret-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      expect(find.text('Tenant updated.'), findsOneWidget);
      expect(app.hits('/admin/step-up'), 2);
      expect(calls(app, '/admin/tenants/$tenantId', method: 'PATCH'), 2);
      expect(find.text('Acme'), findsOneWidget);
      expect(
        find.textContaining('Suspended'),
        findsOneWidget,
        reason: 'the row shows the server answer, not an invented status',
      );
    });

    testWidgets('cancelling the dialog sends no step-up and no write', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant()],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin');
      await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminTenantAction_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminStepUpCancel')));
      await t.pumpAndSettle();

      expect(app.hits('/admin/step-up'), 0);
      expect(calls(app, '/admin/tenants/', method: 'PATCH'), 0);
    });

    testWidgets('an empty password is refused inside the dialog', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenant()],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin');
      await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminTenantAction_acme')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      expect(find.text('Enter your password'), findsOneWidget);
      expect(app.hits('/admin/step-up'), 0);
    });
  });

  group('S5 audit log', () {
    testWidgets('the outcome filter is sent to the server and can be cleared', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditRow()],
          'nextCursor': null,
        }),
      );
      app.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [
            auditRow(
              id: '66666666-6666-6666-6666-666666666666',
              outcome: 'FAILED',
            ),
          ],
          'nextCursor': null,
        }),
      );
      app.adapter.onGet(
        '/admin/audit-log',
        const FakeResponse(200, {'items': <Object?>[], 'nextCursor': null}),
      );
      await app.pump(t, location: '/admin/audit');
      expect(find.text('Allowed'), findsWidgets);

      await t.tap(find.byKey(const Key('adminAuditFilter_FAILED')));
      await t.pumpAndSettle();
      expect(find.text('Failed'), findsWidgets);

      await t.tap(find.byKey(const Key('adminAuditFilter_ALL')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('adminAuditEmpty')), findsOneWidget);

      final outcomes = app.adapter.requests
          .where((u) => u.path.contains('/admin/audit-log'))
          .map((u) => u.queryParameters['outcome'])
          .toList();
      expect(outcomes, [null, 'FAILED', null]);
    });

    testWidgets('load more appends the next page of entries', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditRow()],
          'nextCursor': 'audit-1',
        }),
      );
      app.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [
            auditRow(
              id: '77777777-7777-7777-7777-777777777777',
              outcome: 'REJECTED',
            ),
          ],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin/audit');
      await t.tap(find.byKey(const Key('adminAuditLoadMore')));
      await t.pumpAndSettle();

      expect(find.text('Rejected'), findsWidgets);
      expect(find.byKey(const Key('adminAuditLoadMore')), findsNothing);
      final cursors = app.adapter.requests
          .where((u) => u.path.contains('/admin/audit-log'))
          .map((u) => u.queryParameters['cursor'])
          .toList();
      expect(cursors, [null, 'audit-1']);
    });

    testWidgets(
      'a refused read shows Access Denied and makes no further call',
      (t) async {
        tall(t);
        final app = MerchantApp(role: 'SUPER_ADMIN');
        app.adapter.onGet(
          '/admin/audit-log',
          const FakeResponse(403, {
            'code': 'FORBIDDEN',
            'message': 'forbidden',
          }),
        );
        await app.pump(t, location: '/admin/audit');

        expect(find.byKey(const Key('adminAccessDenied')), findsOneWidget);
        expect(app.hits('/admin/audit-log'), 1);
      },
    );
  });

  group('S4 memberships', () {
    testWidgets('a refused step-up shows the inline error and grants nothing', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost(
        '/admin/step-up',
        const FakeResponse(403, {
          'code': 'FORBIDDEN',
          'reason': 'step_up_failed',
        }),
      );
      await app.pump(t, location: '/admin/tenants/$tenantId/memberships');
      await t.enterText(
        find.byKey(const Key('adminMembershipUserIdField')),
        userId,
      );
      await t.tap(find.byKey(const Key('adminMembershipGrantButton')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'wrong-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('adminMembershipError')), findsOneWidget);
      expect(
        find.text('This account is not allowed to perform admin operations.'),
        findsOneWidget,
      );
      expect(calls(app, '/admin/tenants/$tenantId/memberships'), 0);
    });

    testWidgets('a refused revoke shows the inline error and keeps the state', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost('/admin/step-up', stepUpOk());
      app.adapter.onDelete(
        '/admin/tenants/$tenantId/memberships/$userId',
        const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'gone'}),
      );
      await app.pump(t, location: '/admin/tenants/$tenantId/memberships');
      await t.enterText(
        find.byKey(const Key('adminMembershipUserIdField')),
        userId,
      );
      await t.tap(find.byKey(const Key('adminMembershipRevokeButton')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'secret-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();

      expect(find.text('That record no longer exists.'), findsOneWidget);
      expect(find.text('Membership revoked.'), findsNothing);
    });

    testWidgets('an empty user id is refused before any request', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      await app.pump(t, location: '/admin/tenants/$tenantId/memberships');
      await t.tap(find.byKey(const Key('adminMembershipGrantButton')));
      await t.pumpAndSettle();

      expect(find.text('Enter the user id'), findsOneWidget);
      expect(app.hits('/admin/step-up'), 0);
      expect(calls(app, '/admin/tenants/$tenantId/memberships'), 0);
    });
  });

  group('Arabic', () {
    testWidgets('the audit log and memberships render in Arabic RTL', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/audit-log',
        FakeResponse(200, {
          'items': [auditRow(outcome: 'FAILED')],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin/audit', locale: const Locale('ar'));
      expect(find.text('سجل التدقيق'), findsWidgets);
      expect(find.text('فاشل'), findsWidgets);
      expect(
        Directionality.of(t.element(find.text('سجل التدقيق').first)),
        TextDirection.rtl,
      );

      await app.pump(
        t,
        location: '/admin/tenants/$tenantId/memberships',
        locale: const Locale('ar'),
      );
      expect(find.text('العضويات'), findsWidgets);
      expect(find.text('منح وصول التاجر'), findsOneWidget);
      expect(
        Directionality.of(t.element(find.text('العضويات').first)),
        TextDirection.rtl,
      );
    });

    testWidgets('the failure text on a screen is Arabic too', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/audit-log',
        const FakeResponse(403, {'code': 'FORBIDDEN', 'message': 'forbidden'}),
      );
      await app.pump(t, location: '/admin/audit', locale: const Locale('ar'));
      expect(find.text('سجل التدقيق'), findsWidgets);
      expect(find.byKey(const Key('adminAccessDenied')), findsOneWidget);
    });
  });
}
