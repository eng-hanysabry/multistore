import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/merchant_harness.dart';

/// IP-7 M8 (F-6): the Merchant entry, store selection and shell routes must
/// never render Access Denied while session restoration is unresolved, and
/// must still deny a resolved non-Merchant session. Every test gates the
/// storage read with a Completer, so the exact resolution moment is
/// deterministic — no sleeps, no timing assumptions.
const _tenants = '/me/merchant/tenants';

Finder _denied() => find.byKey(const Key('merchantAccessDenied'));

Future<void> _pumpFrames(WidgetTester t, [int frames = 3]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  group('authorized session: no Access Denied flash while restoring', () {
    for (final route in ['/m', '/m/stores', '/m/acme']) {
      testWidgets('$route shows loading while restoring, then content', (
        t,
      ) async {
        final a = MerchantApp();
        a.adapter.onGet(
          _tenants,
          FakeResponse(200, [tenantJson('acme', 'Acme')]),
        );
        final gate = await a.pumpGated(t, location: route);
        // Restoration unresolved: loading, and Access Denied never rendered.
        await _pumpFrames(t);
        expect(find.byType(LoadingView), findsOneWidget);
        expect(_denied(), findsNothing);
        gate.complete();
        await t.pumpAndSettle();
        expect(_denied(), findsNothing);
        // The merchant lands on real content (shell, possibly via /m).
        expect(find.text('Acme'), findsWidgets);
        expect(a.hits(_tenants), greaterThan(0));
      });
    }
  });

  group('unauthorized session: real denial after resolution', () {
    for (final route in ['/m', '/m/stores', '/m/acme']) {
      testWidgets('$route denies a customer only once resolved', (t) async {
        final a = MerchantApp(role: 'CUSTOMER');
        final gate = await a.pumpGated(t, location: route);
        await _pumpFrames(t);
        expect(find.byType(LoadingView), findsOneWidget);
        expect(_denied(), findsNothing);
        expect(
          a.hits(_tenants),
          0,
          reason: 'no Merchant request while restoring',
        );
        gate.complete();
        await t.pumpAndSettle();
        expect(_denied(), findsOneWidget);
        expect(
          a.hits(_tenants),
          0,
          reason: 'a Customer never triggers a Merchant request',
        );
      });
    }
  });

  testWidgets('guest resolves to Merchant login, never Access Denied', (
    t,
  ) async {
    final a = MerchantApp(seed: false);
    final gate = await a.pumpGated(t, location: '/m/acme');
    await _pumpFrames(t);
    expect(find.byType(LoadingView), findsOneWidget);
    expect(_denied(), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(_denied(), findsNothing);
    expect(a.location, startsWith('/m/login'));
    expect(find.byKey(const Key('merchantLoginHint')), findsOneWidget);
  });

  testWidgets('denial stays stable: no flip back to loading once resolved', (
    t,
  ) async {
    final a = MerchantApp(role: 'CUSTOMER');
    final gate = await a.pumpGated(t, location: '/m/acme');
    gate.complete();
    await t.pumpAndSettle();
    expect(_denied(), findsOneWidget);
    await _pumpFrames(t, 5);
    expect(_denied(), findsOneWidget);
    expect(find.byType(LoadingView), findsNothing);
  });
}
