import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/merchant_harness.dart';

const _path = '/me/merchant/tenants';
const _longName =
    'A very long store name that keeps going well past one line of text in '
    'a narrow phone layout to prove nothing overflows';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    group('locale $lang', () {
      testWidgets('direction follows the locale', (t) async {
        final a = MerchantApp();
        a.adapter.onGet(
          _path,
          FakeResponse(200, [tenantJson('a', 'A'), tenantJson('b', 'B')]),
        );
        await a.pump(t, locale: locale);
        final dir = Directionality.of(t.element(find.byType(Scaffold).first));
        expect(dir, lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      });
      testWidgets('loading state', (t) async {
        final a = MerchantApp();
        final gate = Completer<void>();
        a.adapter.onGet(_path, FakeResponse(200, const [], gate: gate.future));
        await a.pump(t, locale: locale, settle: false);
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        gate.complete();
        await t.pumpAndSettle();
      });
      testWidgets('empty state', (t) async {
        final a = MerchantApp();
        a.adapter.onGet(_path, const FakeResponse(200, []));
        await a.pump(t, locale: locale);
        expect(find.byKey(const Key('merchantStoresEmpty')), findsOneWidget);
      });
      testWidgets('error and retry', (t) async {
        final a = MerchantApp();
        a.adapter.onGet(_path, const FakeResponse(500, {'code': 'X'}));
        await a.pump(t, locale: locale);
        final retry = lang == 'ar' ? 'إعادة المحاولة' : 'Retry';
        expect(find.text(retry), findsOneWidget);
        a.adapter.onGet(
          _path,
          FakeResponse(200, [tenantJson('a', 'A')]),
          replace: true,
        );
        await t.tap(find.text(retry));
        await t.pumpAndSettle();
        expect(find.text(retry), findsNothing);
        expect(a.hits(_path), 2);
      });
      testWidgets('access denied for a customer', (t) async {
        final a = MerchantApp(role: 'CUSTOMER');
        await a.pump(t, locale: locale);
        expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      });
      testWidgets('selection lists stores, long names do not overflow', (
        t,
      ) async {
        final a = MerchantApp();
        a.adapter.onGet(
          _path,
          FakeResponse(200, [tenantJson('a', _longName), tenantJson('b', 'B')]),
        );
        await a.pump(t, locale: locale);
        expect(find.byKey(const Key('merchantStoreTile_a')), findsOneWidget);
        expect(t.takeException(), isNull);
      });
      testWidgets('shell shows tiles, switch and logout; long name ok', (
        t,
      ) async {
        final a = MerchantApp();
        tall(t);
        a.adapter.onGet(
          _path,
          FakeResponse(200, [tenantJson('a', _longName), tenantJson('b', 'B')]),
        );
        await a.pump(t, locale: locale, location: '/m/a');
        expect(find.byKey(const Key('merchantShellGreeting')), findsOneWidget);
        expect(find.byKey(const Key('merchantSwitchStore')), findsOneWidget);
        expect(find.byKey(const Key('merchantLogout')), findsOneWidget);
        expect(find.byKey(const Key('merchantTile_products')), findsOneWidget);
        expect(t.takeException(), isNull);
      });
      testWidgets('unlisted store is not available', (t) async {
        final a = MerchantApp();
        a.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
        await a.pump(t, locale: locale, location: '/m/other');
        expect(find.byKey(const Key('merchantStoreNotFound')), findsOneWidget);
      });
      testWidgets('merchant login screen renders without extra links', (
        t,
      ) async {
        final a = MerchantApp(seed: false);
        await a.pump(t, locale: locale, location: '/m/login');
        expect(find.byKey(const Key('merchantLoginHint')), findsOneWidget);
        expect(find.byKey(const Key('authToRegisterButton')), findsNothing);
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('English and Arabic strings differ for the same screen', (
    t,
  ) async {
    final en = MerchantApp(role: 'CUSTOMER');
    await en.pump(t, locale: const Locale('en'));
    final enTexts = t
        .widgetList<Text>(find.byType(Text))
        .map((e) => e.data)
        .toSet();
    final ar = MerchantApp(role: 'CUSTOMER');
    await ar.pump(t, locale: const Locale('ar'));
    final arTexts = t
        .widgetList<Text>(find.byType(Text))
        .map((e) => e.data)
        .toSet();
    expect(enTexts, isNot(equals(arTexts)));
  });
}
