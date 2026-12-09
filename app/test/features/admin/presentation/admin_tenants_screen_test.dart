import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// S1 list plus S3 suspend/reactivate (IP-8 Phase 4), over the real router,
/// session controller and admin data layer. The HTTP adapter is the only
/// fake, so the request shapes are the ones the API would receive.
void main() {
  const tenantId = '11111111-1111-1111-1111-111111111111';

  Map<String, Object?> tenantJson({
    String code = 'acme',
    String name = 'Acme',
    String status = 'ACTIVE',
  }) => {
    'id': tenantId,
    'code': code,
    'name': name,
    'status': status,
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
  };

  FakeResponse page(List<Object?> items) =>
      FakeResponse(200, {'items': items, 'nextCursor': null});

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('a Super Admin sees the tenant list', (t) async {
    tall(t);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet('/admin/tenants', page([tenantJson()]));
    await app.pump(t, location: '/admin');
    expect(find.byKey(const Key('adminTenantTile_acme')), findsOneWidget);
    expect(find.text('Acme'), findsOneWidget);
    expect(find.textContaining('Active'), findsOneWidget);
  });

  testWidgets('an ordinary signed-in user gets Access Denied and no call', (
    t,
  ) async {
    tall(t);
    final app = MerchantApp(role: 'CUSTOMER');
    await app.pump(t, location: '/admin');
    expect(find.byKey(const Key('adminAccessDenied')), findsOneWidget);
    expect(app.hits('/admin/'), 0);
  });

  testWidgets('an empty list shows the empty state', (t) async {
    tall(t);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet('/admin/tenants', page(const <Object?>[]));
    await app.pump(t, location: '/admin');
    expect(find.byKey(const Key('adminTenantsEmpty')), findsOneWidget);
  });

  testWidgets('a failed load shows the error state and retries', (t) async {
    tall(t);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    var calls = 0;
    app.adapter.handler = (options, body) {
      calls++;
      if (calls == 1) {
        return const FakeResponse(503, {
          'code': 'UNAVAILABLE',
          'message': 'The request could not be completed. Try again.',
        });
      }
      return page([tenantJson()]);
    };
    await app.pump(t, location: '/admin');
    expect(find.textContaining('admin database'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('adminTenantTile_acme')), findsOneWidget);
  });

  testWidgets('suspending a tenant asks for the password, then patches', (
    t,
  ) async {
    tall(t);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet('/admin/tenants', page([tenantJson()]));
    app.adapter.onPost(
      '/admin/step-up',
      const FakeResponse(200, {
        'expiresAt': '2026-12-09T10:05:00.000Z',
        'validForSeconds': 300,
      }),
    );
    app.adapter.onPatch(
      '/admin/tenants/$tenantId',
      FakeResponse(200, tenantJson(status: 'SUSPENDED')),
    );
    await app.pump(t, location: '/admin');

    await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('adminTenantAction_acme')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('adminStepUpPasswordField')), findsOneWidget);

    await t.enterText(
      find.byKey(const Key('adminStepUpPasswordField')),
      'secret-password',
    );
    await t.tap(find.byKey(const Key('adminStepUpSubmit')));
    await t.pumpAndSettle();

    final bodies = app.adapter.bodiesSeen.whereType<Map<String, Object?>>();
    expect(
      bodies.any((body) => body['password'] == 'secret-password'),
      isTrue,
      reason: 'the password goes to POST /admin/step-up',
    );
    expect(
      bodies.any((body) => body['status'] == 'SUSPENDED'),
      isTrue,
      reason: 'the status goes to PATCH /admin/tenants/:tenantId',
    );
    expect(find.textContaining('Suspended'), findsOneWidget);
  });

  testWidgets('cancelling the password dialog sends nothing', (t) async {
    tall(t);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet('/admin/tenants', page([tenantJson()]));
    await app.pump(t, location: '/admin');
    await t.tap(find.byKey(const Key('adminTenantMenu_acme')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('adminTenantAction_acme')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('adminStepUpCancel')));
    await t.pumpAndSettle();
    expect(app.adapter.methods, ['GET']);
  });
}
