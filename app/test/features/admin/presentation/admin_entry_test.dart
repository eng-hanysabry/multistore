import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

/// The Admin area entry (IP-8 Phase 4, plan 8.4): visible only for a session
/// the API reported as SUPER_ADMIN, and it leads into the guarded area.
void main() {
  testWidgets('a Super Admin gets an entry and lands in the area', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = MerchantApp(role: 'SUPER_ADMIN');
    app.adapter.onGet(
      '/admin/tenants',
      const FakeResponse(200, {'items': <Object?>[], 'nextCursor': null}),
    );
    await app.pump(t, location: '/');
    expect(find.byKey(const Key('adminEntryButton')), findsOneWidget);
    await t.tap(find.byKey(const Key('adminEntryButton')));
    await t.pumpAndSettle();
    expect(app.location, '/admin');
  });

  testWidgets('a Customer has no entry', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = MerchantApp(role: 'CUSTOMER');
    await app.pump(t, location: '/');
    expect(find.byKey(const Key('adminEntryButton')), findsNothing);
  });

  testWidgets('a guest has no entry', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = MerchantApp(seed: false);
    await app.pump(t, location: '/');
    expect(find.byKey(const Key('adminEntryButton')), findsNothing);
  });
}
