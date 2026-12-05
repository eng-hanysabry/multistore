import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';
const _route = '/m/acme/branding';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    app = MerchantApp(role: role, seed: seed);
    backend = FakeBrandingBackend();
    app.adapter.handler = backend.handle;
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
  }

  late final MerchantApp app;
  late final FakeBrandingBackend backend;

  Future<void> open(
    WidgetTester t, {
    Locale? locale,
    bool settle = true,
  }) async {
    tall(t);
    await app.pump(t, location: _route, locale: locale, settle: settle);
  }
}

String _text(WidgetTester t, String key) =>
    (t.widget(find.byKey(Key(key))) as TextField).controller!.text;

Future<void> _type(WidgetTester t, String key, String v) async {
  await t.enterText(find.byKey(Key(key)), v);
  await t.pump();
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const Key('brandingSaveButton')));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    group('locale $lang', () {
      testWidgets('direction follows the locale', (t) async {
        final r = _Rig()..backend.setRecord();
        await r.open(t, locale: locale);
        final dir = Directionality.of(t.element(find.byType(Scaffold).first));
        expect(dir, lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      });

      testWidgets('shows the loaded values', (t) async {
        final r = _Rig()..backend.setRecord(name: 'Tea', primary: '#112233');
        await r.open(t, locale: locale);
        expect(_text(t, 'brandingNameField'), 'Tea');
        expect(_text(t, 'brandingPrimaryField'), '#112233');
        expect(_text(t, 'brandingSecondaryField'), '#AABBCC');
        expect(find.byKey(const Key('brandingNoRecord')), findsNothing);
      });

      testWidgets('no record yet: empty form with a hint', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        expect(find.byKey(const Key('brandingNoRecord')), findsOneWidget);
        expect(_text(t, 'brandingNameField'), '');
      });

      testWidgets('empty name and bad colors show messages, nothing sent', (
        t,
      ) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        await _type(t, 'brandingPrimaryField', 'red');
        await _save(t);
        expect(r.backend.count('PATCH'), 0);
        expect(find.byType(InputDecorator), findsWidgets);
        expect(
          t
              .widgetList<InputDecorator>(find.byType(InputDecorator))
              .where((d) => d.decoration.errorText != null)
              .length,
          2,
        );
      });
    });
  }

  testWidgets('loading state', (t) async {
    final r = _Rig();
    final gate = Completer<void>();
    r.backend.failNext('GET', FakeResponse(200, '', gate: gate.future));
    await r.open(t, settle: false);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.byKey(const Key('brandingSaveButton')), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('brandingSaveButton')), findsOneWidget);
  });

  testWidgets('load error and retry', (t) async {
    final r = _Rig();
    r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
    await r.open(t);
    expect(find.byKey(const Key('brandingError')), findsOneWidget);
    r.backend.setRecord(name: 'Back');
    await t.tap(find.byType(FilledButton).last);
    await t.pumpAndSettle();
    expect(_text(t, 'brandingNameField'), 'Back');
  });

  testWidgets('palette pick fills the field and the swatch', (t) async {
    final r = _Rig();
    await r.open(t);
    await t.tap(find.byKey(const Key('primaryPick-#1976D2')));
    await t.pump();
    expect(_text(t, 'brandingPrimaryField'), '#1976D2');
    final swatch = t.widget<Container>(find.byKey(const Key('primarySwatch')));
    expect(
      (swatch.decoration! as BoxDecoration).color,
      const Color(0xFF1976D2),
    );
  });

  testWidgets('typed hex updates the swatch and contrast hint', (t) async {
    final r = _Rig();
    await r.open(t);
    await _type(t, 'brandingPrimaryField', '#FFFF99');
    expect(find.byKey(const Key('primaryContrast')), findsOneWidget);
    await _type(t, 'brandingPrimaryField', '#000000');
    expect(find.byKey(const Key('primaryContrast')), findsOneWidget);
    await _type(t, 'brandingPrimaryField', 'zzz');
    expect(find.byKey(const Key('primaryContrast')), findsNothing);
  });

  testWidgets('secondary can be cleared', (t) async {
    final r = _Rig()..backend.setRecord();
    await r.open(t);
    await t.tap(find.byKey(const Key('secondaryClear')));
    await t.pump();
    expect(_text(t, 'brandingSecondaryField'), '');
    await _save(t);
    expect(r.backend.record!['secondaryColor'], isNull);
  });

  testWidgets('save: success shown only after the backend confirms', (t) async {
    final r = _Rig()..backend.setRecord(logo: 'logo-1');
    await r.open(t);
    final gate = Completer<void>();
    r.backend.failNext(
      'PATCH',
      FakeResponse(200, {
        'displayName': 'Shop',
        'primaryColor': '#010203',
        'secondaryColor': null,
        'logoMediaId': 'logo-1',
        'updatedAt': 'x',
      }, gate: gate.future),
    );
    await _type(t, 'brandingNameField', 'Shop');
    await _type(t, 'brandingPrimaryField', '#010203');
    await _type(t, 'brandingSecondaryField', '');
    await _save(t);
    // Saving state: button disabled, no success message yet.
    final btn = t.widget<FilledButton>(
      find.byKey(const Key('brandingSaveButton')),
    );
    expect(btn.onPressed, isNull);
    expect(find.byKey(const Key('brandingSavedMessage')), findsNothing);
    // A second tap while saving sends nothing more.
    await t.tap(
      find.byKey(const Key('brandingSaveButton')),
      warnIfMissed: false,
    );
    gate.complete();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(find.byKey(const Key('brandingSavedMessage')), findsOneWidget);
    expect(r.backend.count('PATCH'), 1);
    expect(r.backend.seen.last.body, {
      'displayName': 'Shop',
      'primaryColor': '#010203',
      'secondaryColor': null,
      'logoMediaId': 'logo-1',
    });
  });

  testWidgets('rejection keeps the typed input and shows an error', (t) async {
    final r = _Rig()..backend.setRecord();
    await r.open(t);
    r.backend.failNext('PATCH', FakeBrandingBackend.error(400, 'VALIDATION'));
    await _type(t, 'brandingNameField', 'Typed');
    await _save(t);
    expect(find.byKey(const Key('brandingSaveError')), findsOneWidget);
    expect(find.byKey(const Key('brandingSavedMessage')), findsNothing);
    expect(_text(t, 'brandingNameField'), 'Typed');
    // The server still has the old value.
    expect(r.backend.record!['displayName'], 'Acme');
  });

  testWidgets('network failure keeps input, offers reload and retry works', (
    t,
  ) async {
    final r = _Rig()..backend.setRecord();
    await r.open(t);
    r.backend.failNext('PATCH', const FakeResponse.offline());
    await _type(t, 'brandingNameField', 'Typed');
    await _save(t);
    expect(find.byKey(const Key('brandingSaveError')), findsOneWidget);
    expect(find.byKey(const Key('brandingReloadButton')), findsOneWidget);
    expect(_text(t, 'brandingNameField'), 'Typed');
    await _save(t);
    expect(find.byKey(const Key('brandingSavedMessage')), findsOneWidget);
    expect(find.byKey(const Key('brandingSaveError')), findsNothing);
  });

  testWidgets('values survive a reload of the screen', (t) async {
    final r = _Rig()..backend.setRecord();
    await r.open(t);
    await _type(t, 'brandingNameField', 'Persisted');
    await _save(t);
    expect(find.byKey(const Key('brandingSavedMessage')), findsOneWidget);
    await r.open(t);
    expect(_text(t, 'brandingNameField'), 'Persisted');
  });

  testWidgets('the shell Branding tile opens the screen', (t) async {
    final r = _Rig()..backend.setRecord(name: 'Via tile');
    tall(t);
    await r.app.pump(t, location: '/m/acme');
    await t.tap(find.byKey(const Key('merchantTile_branding')));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/branding');
    expect(_text(t, 'brandingNameField'), 'Via tile');
    expect(r.backend.seen.first.path, '/t/acme/merchant/branding');
  });

  testWidgets('customer session: no branding screen, no request', (t) async {
    final r = _Rig(role: 'CUSTOMER');
    await r.open(t);
    expect(find.byKey(const Key('brandingSaveButton')), findsNothing);
    expect(r.backend.seen, isEmpty);
  });

  testWidgets('guest: no branding screen, no request', (t) async {
    final r = _Rig(seed: false);
    await r.open(t);
    expect(find.byKey(const Key('brandingSaveButton')), findsNothing);
    expect(r.backend.seen, isEmpty);
  });

  testWidgets('access revoked goes to store selection', (t) async {
    final r = _Rig()..backend.setRecord();
    await r.open(t);
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeBrandingBackend.error(403, 'FORBIDDEN'));
    r.backend.failNext('PATCH', FakeBrandingBackend.error(403, 'FORBIDDEN'));
    await _type(t, 'brandingNameField', 'X');
    await _save(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('brandingSaveButton')), findsNothing);
  });

  group('two-tenant isolation (IP-7 M8)', () {
    testWidgets('tenant switch: beta shows its own state, none of acme', (
      t,
    ) async {
      final app = MerchantApp();
      final acme = FakeBrandingBackend()
        ..setRecord(
          name: 'Acme Store',
          primary: '#112233',
          secondary: '#AABBCC',
        );
      final beta = FakeBrandingBackend(tenantCode: 'beta'); // no record yet
      app.adapter.handler = (o, b) => acme.handle(o, b) ?? beta.handle(o, b);
      app.adapter.onGet(
        _tenants,
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
      );
      tall(t);
      await app.pump(t, location: '/m/acme/branding');
      expect(_text(t, 'brandingNameField'), 'Acme Store');
      expect(_text(t, 'brandingPrimaryField'), '#112233');
      GoRouter.of(t.element(find.byType(Scaffold).first))
          .go('/m/beta/branding');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('brandingNoRecord')), findsOneWidget);
      expect(_text(t, 'brandingNameField'), '');
      expect(_text(t, 'brandingPrimaryField'), '');
      expect(_text(t, 'brandingSecondaryField'), '');
      expect(find.text('Acme Store'), findsNothing);
      expect(beta.count('GET'), 1);
    });

    testWidgets('a late response for the previous store cannot overwrite the '
        'current store', (t) async {
      final app = MerchantApp();
      final acme = FakeBrandingBackend()
        ..setRecord(name: 'Acme Store', primary: '#112233');
      final beta = FakeBrandingBackend(tenantCode: 'beta')
        ..setRecord(name: 'Beta Store', primary: '#445566');
      final gate = Completer<void>();
      app.adapter.handler = (o, b) {
        if (o.method == 'GET' && o.uri.path == acme.base) {
          return FakeResponse(200, <String, Object?>{
            'displayName': 'Acme Store',
            'primaryColor': '#112233',
            'secondaryColor': null,
            'logoMediaId': null,
            'updatedAt': '2026-12-01T10:00:00.000Z',
          }, gate: gate.future);
        }
        return acme.handle(o, b) ?? beta.handle(o, b);
      };
      app.adapter.onGet(
        _tenants,
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
      );
      tall(t);
      await app.pump(t, location: '/m/acme/branding', settle: false);
      for (
        var i = 0;
        i < 30 && !app.adapter.requests.any((u) => u.path == acme.base);
        i++
      ) {
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(
        app.adapter.requests.any((u) => u.path == acme.base),
        isTrue,
        reason: 'the acme branding load is in flight',
      );
      GoRouter.of(t.element(find.byType(Scaffold).first))
          .go('/m/beta/branding');
      await t.pumpAndSettle();
      expect(_text(t, 'brandingNameField'), 'Beta Store');
      gate.complete();
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(_text(t, 'brandingNameField'), 'Beta Store');
      expect(_text(t, 'brandingPrimaryField'), '#445566');
      expect(find.text('Acme Store'), findsNothing);
    });
  });
}
