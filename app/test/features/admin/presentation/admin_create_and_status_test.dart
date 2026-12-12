import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// S2 (create tenant) and S6 (system status) over the real router, session
/// controller and admin data layer. Only the HTTP adapter is faked.
void main() {
  const tenantId = '11111111-1111-1111-1111-111111111111';

  Map<String, Object?> tenantJson() => {
    'id': tenantId,
    'code': 'acme',
    'name': 'Acme',
    'status': 'ACTIVE',
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
  };

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  group('S2 create tenant', () {
    testWidgets('posts code and name, then returns to the list', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost('/admin/tenants', FakeResponse(201, tenantJson()));
      app.adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson()],
          'nextCursor': null,
        }),
      );
      await app.pump(t, location: '/admin/tenants/new');
      await t.enterText(
        find.byKey(const Key('adminCreateTenantCodeField')),
        'acme',
      );
      await t.enterText(
        find.byKey(const Key('adminCreateTenantNameField')),
        'Acme',
      );
      await t.tap(find.byKey(const Key('adminCreateTenantSubmit')));
      await t.pumpAndSettle();
      final bodies = app.adapter.bodiesSeen.whereType<Map<String, Object?>>();
      expect(
        bodies.any((b) => b['code'] == 'acme' && b['name'] == 'Acme'),
        isTrue,
      );
      expect(app.location, '/admin');
      expect(find.byKey(const Key('adminTenantTile_acme')), findsOneWidget);
    });

    testWidgets('empty fields are refused before any request', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      await app.pump(t, location: '/admin/tenants/new');
      await t.tap(find.byKey(const Key('adminCreateTenantSubmit')));
      await t.pumpAndSettle();
      expect(find.text('Enter a store code'), findsOneWidget);
      expect(find.text('Enter a store name'), findsOneWidget);
      expect(app.adapter.requests, isEmpty);
    });

    testWidgets('a duplicate code shows the conflict message', (t) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onPost(
        '/admin/tenants',
        const FakeResponse(409, {
          'code': 'CONFLICT',
          'message': 'The record already exists.',
        }),
      );
      await app.pump(t, location: '/admin/tenants/new');
      await t.enterText(
        find.byKey(const Key('adminCreateTenantCodeField')),
        'acme',
      );
      await t.enterText(
        find.byKey(const Key('adminCreateTenantNameField')),
        'Acme',
      );
      await t.tap(find.byKey(const Key('adminCreateTenantSubmit')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('adminCreateTenantError')), findsOneWidget);
      expect(find.textContaining('already exists'), findsOneWidget);
      expect(app.location, '/admin/tenants/new');
    });
  });

  group('S6 system status', () {
    testWidgets('shows database, canary and mail without a Gmail call', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'SUPER_ADMIN');
      app.adapter.onGet(
        '/admin/status',
        const FakeResponse(200, {
          'database': 'up',
          'rlsCanary': 'ok',
          'mail': {'status': 'DEGRADED', 'reason': 'daily_limit'},
        }),
      );
      await app.pump(t, location: '/admin/status');
      expect(find.byKey(const Key('adminStatusDatabase')), findsOneWidget);
      expect(find.text('Up'), findsOneWidget);
      expect(find.text('Passed'), findsOneWidget);
      expect(find.textContaining('Degraded'), findsOneWidget);
      expect(find.textContaining('daily_limit'), findsOneWidget);
    });

    testWidgets('an ordinary user is denied and nothing is requested', (
      t,
    ) async {
      tall(t);
      final app = MerchantApp(role: 'MERCHANT');
      await app.pump(t, location: '/admin/status');
      expect(find.byKey(const Key('adminAccessDenied')), findsOneWidget);
      expect(app.adapter.requests, isEmpty);
    });
  });
}
