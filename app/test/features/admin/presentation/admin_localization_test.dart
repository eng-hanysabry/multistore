import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// The admin area in Arabic (IP-8 Phase 4, plan 8.6): the app's own
/// localization system, RTL direction, and no hardcoded English in the
/// screens. The English assertions live in the per-screen tests.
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

  testWidgets('the tenant list renders in Arabic RTL', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet(
      '/admin/tenants',
      FakeResponse(200, {
        'items': [tenantJson()],
        'nextCursor': null,
      }),
    );
    await app.pump(t, location: '/admin', locale: const Locale('ar'));
    final direction = Directionality.of(
      t.element(find.byType(Scaffold).first),
    );
    expect(direction, TextDirection.rtl);
    expect(find.text('المتاجر'), findsOneWidget);
    expect(find.text('نشط'), findsNothing);
    expect(find.textContaining('نشط'), findsOneWidget);
  });

  testWidgets('the status screen renders in Arabic RTL', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet(
      '/admin/status',
      const FakeResponse(200, {
        'database': 'up',
        'rlsCanary': 'ok',
        'mail': {'status': 'OK'},
      }),
    );
    await app.pump(t, location: '/admin/status', locale: const Locale('ar'));
    expect(
      Directionality.of(t.element(find.byType(Scaffold).first)),
      TextDirection.rtl,
    );
    expect(find.text('حالة النظام'), findsOneWidget);
    expect(find.text('تعمل'), findsWidgets);
  });
}
