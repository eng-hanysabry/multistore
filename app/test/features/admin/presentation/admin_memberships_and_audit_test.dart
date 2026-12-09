import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// S4 (grant/revoke a membership behind step-up) and S5 (audit log with an
/// outcome filter), over the real router, session controller and admin data
/// layer. Only the HTTP adapter is faked.
void main() {
  const tenantId = '11111111-1111-1111-1111-111111111111';
  const userId = '22222222-2222-2222-2222-222222222222';

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  FakeResponse stepUp() => const FakeResponse(200, {
    'expiresAt': '2026-12-09T10:05:00.000Z',
    'validForSeconds': 300,
  });

  FakeResponse auditPage(List<Object?> items) =>
      FakeResponse(200, {'items': items, 'nextCursor': null});

  Map<String, Object?> auditRow({String outcome = 'ALLOWED'}) => {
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

  group('S4 memberships', () {
    testWidgets('granting asks for the password then posts the membership',
        (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost('/admin/step-up', stepUp());
      app.adapter.onPost(
        '/admin/tenants/$tenantId/memberships',
        const FakeResponse(200, {
          'id': '33333333-3333-3333-3333-333333333333',
          'tenantId': tenantId,
          'userId': userId,
          'role': 'MERCHANT',
          'status': 'ACTIVE',
        }),
      );
      await app.pump(
        t,
        location: '/admin/tenants/$tenantId/memberships',
      );
      await t.enterText(
        find.byKey(const Key('adminMembershipUserIdField')),
        userId,
      );
      await t.tap(find.byKey(const Key('adminMembershipGrantButton')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('adminStepUpPasswordField')),
        'secret-password',
      );
      await t.tap(find.byKey(const Key('adminStepUpSubmit')));
      await t.pumpAndSettle();
      final bodies = app.adapter.bodiesSeen.whereType<Map<String, Object?>>();
      expect(bodies.any((b) => b['userId'] == userId), isTrue);
      expect(find.text('Membership granted.'), findsOneWidget);
    });

    testWidgets('revoking deletes the membership of that user', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost('/admin/step-up', stepUp());
      app.adapter.onDelete(
        '/admin/tenants/$tenantId/memberships/$userId',
        const FakeResponse(204, <String, Object?>{}),
      );
      await app.pump(
        t,
        location: '/admin/tenants/$tenantId/memberships',
      );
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
      expect(app.adapter.methods, contains('DELETE'));
      expect(find.text('Membership revoked.'), findsOneWidget);
    });

    testWidgets('a malformed user id is refused before any request',
        (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      await app.pump(
        t,
        location: '/admin/tenants/$tenantId/memberships',
      );
      await t.enterText(
        find.byKey(const Key('adminMembershipUserIdField')),
        'not-a-uuid',
      );
      await t.tap(find.byKey(const Key('adminMembershipGrantButton')));
      await t.pumpAndSettle();
      expect(find.text('A user id is a UUID'), findsOneWidget);
      expect(app.adapter.requests, isEmpty);
    });
  });

  group('S5 audit log', () {
    testWidgets('lists entries and filters by outcome', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet('/admin/audit-log', auditPage([auditRow()]));
      await app.pump(t, location: '/admin/audit');
      expect(
        find.byKey(const Key('adminAuditEntry_44444444-4444-4444-4444-444444444444')),
        findsOneWidget,
      );
      expect(find.text('ADMIN_TENANT_LIST'), findsOneWidget);

      app.adapter.onGet(
        '/admin/audit-log',
        auditPage([auditRow(outcome: 'REJECTED')]),
      );
      await t.tap(find.byKey(const Key('adminAuditFilter_REJECTED')));
      await t.pumpAndSettle();
      expect(
        app.adapter.requests.last.queryParameters['outcome'],
        'REJECTED',
      );
      expect(find.textContaining('Rejected'), findsOneWidget);
    });

    testWidgets('an empty log shows the empty state', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet('/admin/audit-log', auditPage(const <Object?>[]));
      await app.pump(t, location: '/admin/audit');
      expect(find.byKey(const Key('adminAuditEmpty')), findsOneWidget);
    });
  });
}
