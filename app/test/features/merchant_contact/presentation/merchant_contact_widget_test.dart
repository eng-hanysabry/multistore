import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_contact_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';
const _route = '/m/acme/contact';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    app = MerchantApp(role: role, seed: seed);
    backend = FakeContactBackend();
    app.adapter.handler = backend.handle;
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
  }

  late final MerchantApp app;
  late final FakeContactBackend backend;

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

Future<void> _clear(WidgetTester t, String prefix) async {
  await t.tap(find.byKey(Key('${prefix}Clear')));
  await t.pump();
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const Key('contactSaveButton')));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

const _p = '0123456789';
const _w = '0123456780';
const _e = 'a@b.co';

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    group('locale $lang', () {
      testWidgets('direction follows the locale; fields stay LTR', (t) async {
        final r = _Rig()..backend.setStored(phone: _p);
        await r.open(t, locale: locale);
        final dir = Directionality.of(t.element(find.byType(Scaffold).first));
        expect(dir, lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
        final field = t.widget<TextField>(find.byKey(const Key('phoneField')));
        expect(field.textDirection, TextDirection.ltr);
        expect(t.takeException(), isNull);
      });

      testWidgets('shows the loaded values', (t) async {
        final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w, email: _e);
        await r.open(t, locale: locale);
        expect(_text(t, 'phoneField'), _p);
        expect(_text(t, 'whatsappField'), _w);
        expect(_text(t, 'emailField'), _e);
        expect(find.byKey(const Key('contactNoRecord')), findsNothing);
      });

      testWidgets('validation messages, nothing sent', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        await _type(t, 'phoneField', '123');
        await _type(t, 'whatsappField', '010 980 55971');
        await _type(t, 'emailField', 'nope');
        await _save(t);
        expect(r.backend.count('PATCH'), 0);
        expect(
          t
              .widgetList<InputDecorator>(find.byType(InputDecorator))
              .where((d) => d.decoration.errorText != null)
              .length,
          3,
        );
      });

      testWidgets('save success message is localized', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        await _type(t, 'phoneField', _p);
        await _save(t);
        expect(find.byKey(const Key('contactSavedMessage')), findsOneWidget);
      });
    });
  }

  testWidgets('empty state: hint and empty fields', (t) async {
    final r = _Rig();
    await r.open(t);
    expect(find.byKey(const Key('contactNoRecord')), findsOneWidget);
    expect(_text(t, 'phoneField'), '');
    expect(find.byKey(const Key('phoneClear')), findsNothing);
  });

  testWidgets('loading state', (t) async {
    final r = _Rig();
    final gate = Completer<void>();
    r.backend.failNext(
      'GET',
      FakeResponse(200, <String, Object?>{}, gate: gate.future),
    );
    await r.open(t, settle: false);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.byKey(const Key('contactSaveButton')), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('contactSaveButton')), findsOneWidget);
  });

  testWidgets('load error and retry', (t) async {
    final r = _Rig();
    r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
    await r.open(t);
    expect(find.byKey(const Key('contactError')), findsOneWidget);
    r.backend.setStored(phone: _p);
    await t.tap(find.byType(FilledButton).last);
    await t.pumpAndSettle();
    expect(_text(t, 'phoneField'), _p);
  });

  group('edit one field, the other two stay', () {
    Future<_Rig> start(WidgetTester t) async {
      final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w, email: _e);
      await r.open(t);
      return r;
    }

    testWidgets('edit phone only', (t) async {
      final r = await start(t);
      await _type(t, 'phoneField', '0999999999');
      await _save(t);
      expect(r.backend.seen.last.body, {
        'phone': '0999999999',
        'whatsapp': _w,
        'email': _e,
      });
      expect(r.backend.stored, {
        'phone': '0999999999',
        'whatsapp': _w,
        'email': _e,
      });
    });

    testWidgets('edit WhatsApp only', (t) async {
      final r = await start(t);
      await _type(t, 'whatsappField', '+201098055971');
      await _save(t);
      expect(r.backend.stored, {
        'phone': _p,
        'whatsapp': '+201098055971',
        'email': _e,
      });
    });

    testWidgets('edit email only', (t) async {
      final r = await start(t);
      await _type(t, 'emailField', 'new@b.co');
      await _save(t);
      expect(r.backend.stored, {
        'phone': _p,
        'whatsapp': _w,
        'email': 'new@b.co',
      });
    });
  });

  group('clear independently', () {
    Future<_Rig> start(WidgetTester t) async {
      final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w, email: _e);
      await r.open(t);
      return r;
    }

    testWidgets('clear phone: only phone disappears, key omitted', (t) async {
      final r = await start(t);
      await _clear(t, 'phone');
      expect(_text(t, 'phoneField'), '');
      await _save(t);
      expect(r.backend.seen.last.body, {'whatsapp': _w, 'email': _e});
      expect(r.backend.stored, {'whatsapp': _w, 'email': _e});
    });

    testWidgets('clear WhatsApp: only WhatsApp disappears', (t) async {
      final r = await start(t);
      await _clear(t, 'whatsapp');
      await _save(t);
      expect(r.backend.stored, {'phone': _p, 'email': _e});
    });

    testWidgets('clear email: only email disappears', (t) async {
      final r = await start(t);
      await _clear(t, 'email');
      await _save(t);
      expect(r.backend.stored, {'phone': _p, 'whatsapp': _w});
    });

    testWidgets('clear all sends {} and shows the empty hint', (t) async {
      final r = await start(t);
      await _clear(t, 'phone');
      await _clear(t, 'whatsapp');
      await _clear(t, 'email');
      await _save(t);
      expect(r.backend.seen.last.body, <String, dynamic>{});
      expect(r.backend.stored, isEmpty);
      expect(find.byKey(const Key('contactNoRecord')), findsOneWidget);
    });

    testWidgets('typing then deleting the text is the same as clearing', (
      t,
    ) async {
      final r = await start(t);
      await _type(t, 'emailField', '');
      await _save(t);
      expect(r.backend.seen.last.body, {'phone': _p, 'whatsapp': _w});
    });
  });

  testWidgets('saving state, double submit guard, success after confirm', (
    t,
  ) async {
    final r = _Rig()..backend.setStored(phone: _p);
    await r.open(t);
    final gate = Completer<void>();
    r.backend.failNext(
      'PATCH',
      FakeResponse(200, {'phone': '0999999999'}, gate: gate.future),
    );
    await _type(t, 'phoneField', '0999999999');
    await _save(t);
    final btn = t.widget<FilledButton>(
      find.byKey(const Key('contactSaveButton')),
    );
    expect(btn.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const Key('contactSavedMessage')), findsNothing);
    final field = t.widget<TextField>(find.byKey(const Key('phoneField')));
    expect(field.enabled, isFalse);
    await t.tap(
      find.byKey(const Key('contactSaveButton')),
      warnIfMissed: false,
    );
    gate.complete();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(find.byKey(const Key('contactSavedMessage')), findsOneWidget);
    expect(r.backend.count('PATCH'), 1);
  });

  testWidgets('rejection keeps input and shows an error, no success', (
    t,
  ) async {
    final r = _Rig()..backend.setStored(phone: _p);
    await r.open(t);
    r.backend.failNext('PATCH', FakeContactBackend.error(400, 'VALIDATION'));
    await _type(t, 'emailField', _e);
    await _save(t);
    expect(find.byKey(const Key('contactSaveError')), findsOneWidget);
    expect(find.byKey(const Key('contactSavedMessage')), findsNothing);
    expect(_text(t, 'emailField'), _e);
    expect(r.backend.stored, {'phone': _p});
  });

  testWidgets('network failure keeps typed values, reload and retry work', (
    t,
  ) async {
    final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w);
    await r.open(t);
    r.backend.failNext('PATCH', const FakeResponse.offline());
    await _clear(t, 'whatsapp');
    await _type(t, 'phoneField', '0999999999');
    await _save(t);
    expect(find.byKey(const Key('contactSaveError')), findsOneWidget);
    expect(find.byKey(const Key('contactReloadButton')), findsOneWidget);
    expect(_text(t, 'phoneField'), '0999999999');
    expect(_text(t, 'whatsappField'), '');
    await _save(t);
    expect(find.byKey(const Key('contactSavedMessage')), findsOneWidget);
    expect(find.byKey(const Key('contactSaveError')), findsNothing);
    expect(r.backend.stored, {'phone': '0999999999'});
  });

  testWidgets('429 keeps the typed input and offers no reload', (t) async {
    final r = _Rig()..backend.setStored(phone: _p);
    await r.open(t);
    r.backend.failNext(
      'PATCH',
      const FakeResponse(429, {}, headers: {'retry-after': '3'}),
    );
    await _type(t, 'emailField', _e);
    await _save(t);
    expect(find.byKey(const Key('contactSaveError')), findsOneWidget);
    expect(_text(t, 'emailField'), _e);
    expect(find.byKey(const Key('contactReloadButton')), findsNothing);
  });

  testWidgets('values survive leaving and reopening the screen (reload)', (
    t,
  ) async {
    final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w);
    await r.open(t);
    await _clear(t, 'whatsapp');
    await _save(t);
    expect(find.byKey(const Key('contactSavedMessage')), findsOneWidget);
    await r.open(t);
    expect(_text(t, 'phoneField'), _p);
    expect(_text(t, 'whatsappField'), '');
  });

  testWidgets('the shell Contact tile opens the screen', (t) async {
    final r = _Rig()..backend.setStored(email: _e);
    tall(t);
    await r.app.pump(t, location: '/m/acme');
    await t.tap(find.byKey(const Key('merchantTile_contact')));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/contact');
    expect(_text(t, 'emailField'), _e);
    expect(r.backend.seen.first.path, '/t/acme/merchant/store/contact');
  });

  testWidgets('customer session: no screen, no request', (t) async {
    final r = _Rig(role: 'CUSTOMER');
    await r.open(t);
    expect(find.byKey(const Key('contactSaveButton')), findsNothing);
    expect(r.backend.seen, isEmpty);
  });

  testWidgets('guest: no screen, no request', (t) async {
    final r = _Rig(seed: false);
    await r.open(t);
    expect(find.byKey(const Key('contactSaveButton')), findsNothing);
    expect(r.backend.seen, isEmpty);
  });

  testWidgets('access revoked goes to store selection', (t) async {
    final r = _Rig()..backend.setStored(phone: _p);
    await r.open(t);
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeContactBackend.error(403, 'FORBIDDEN'));
    r.backend.failNext('PATCH', FakeContactBackend.error(403, 'FORBIDDEN'));
    await _type(t, 'emailField', _e);
    await _save(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('contactSaveButton')), findsNothing);
  });

  testWidgets('another store (tenant switch) shows none of the first '
      "store's values", (t) async {
    final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w, email: _e);
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(
      _tenants,
      FakeResponse(200, [
        tenantJson('acme', 'Acme'),
        tenantJson('beta', 'Beta'),
      ]),
    );
    r.app.adapter.onGet(
      '/t/beta/merchant/store/contact',
      const FakeResponse(200, <String, Object?>{}),
    );
    await r.open(t);
    expect(_text(t, 'phoneField'), _p);
    GoRouter.of(t.element(find.byType(Scaffold).first)).go('/m/beta/contact');
    await t.pumpAndSettle();
    expect(_text(t, 'phoneField'), '');
    expect(_text(t, 'whatsappField'), '');
    expect(_text(t, 'emailField'), '');
    expect(
      r.backend.seen.where((s) => s.path.contains('beta')),
      isEmpty,
      reason: 'beta is served by its own route, not the acme fake',
    );
  });

  testWidgets('public store: contact appears after a confirmed save, '
      'removed channel disappears; other store untouched', (t) async {
    final r = _Rig();
    await r.open(t);
    await _type(t, 'phoneField', '+201098055971');
    await _type(t, 'emailField', _e);
    await _save(t);
    expect(find.byKey(const Key('contactSavedMessage')), findsOneWidget);
    GoRouter.of(t.element(find.byType(Scaffold).first)).go('/t/acme/contact');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('contactChannel_phone')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_email')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_whatsapp')), findsNothing);
    expect(find.text('+201098055971'), findsOneWidget);
    // Back to the editor, clear the phone, save, and look again.
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(_route);
    await t.pumpAndSettle();
    await _clear(t, 'phone');
    await _save(t);
    GoRouter.of(t.element(find.byType(Scaffold).first)).go('/t/acme/contact');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('contactChannel_phone')), findsNothing);
    expect(find.byKey(const Key('contactChannel_email')), findsOneWidget);
    expect(
      r.app.adapter.requests.where((u) => u.path.contains('/t/other/')),
      isEmpty,
    );
  });

  testWidgets('public store: no contact keeps the empty fallback', (t) async {
    final r = _Rig();
    tall(t);
    await r.app.pump(t, location: '/t/acme/contact');
    expect(find.byKey(const Key('contactChannel_phone')), findsNothing);
    expect(find.text('No contact channels published yet'), findsOneWidget);
  });

  group('no normalization: surrounding spaces are never sent or trimmed', () {
    Future<_Rig> start(WidgetTester t) async {
      final r = _Rig()..backend.setStored(phone: _p, whatsapp: _w, email: _e);
      await r.open(t);
      return r;
    }

    testWidgets('1. a phone with a leading space is not sent', (t) async {
      final r = await start(t);
      await _type(t, 'phoneField', ' 0999999999');
      await _save(t);
      expect(r.backend.count('PATCH'), 0);
      expect(_text(t, 'phoneField'), ' 0999999999');
      expect(r.backend.stored, {'phone': _p, 'whatsapp': _w, 'email': _e});
    });

    testWidgets('2. a phone with a trailing space is not sent', (t) async {
      final r = await start(t);
      await _type(t, 'phoneField', '0999999999 ');
      await _save(t);
      expect(r.backend.count('PATCH'), 0);
      expect(_text(t, 'phoneField'), '0999999999 ');
    });

    testWidgets('3. an email with a leading or trailing space is not sent', (
      t,
    ) async {
      final r = await start(t);
      await _type(t, 'emailField', ' new@b.co');
      await _save(t);
      expect(r.backend.count('PATCH'), 0);
      await _type(t, 'emailField', 'new@b.co ');
      await _save(t);
      expect(r.backend.count('PATCH'), 0);
      expect(r.backend.stored['email'], _e);
    });

    testWidgets(
      'spaces alone are not a clear: validation fails, nothing sent',
      (t) async {
        final r = await start(t);
        await _type(t, 'whatsappField', '   ');
        await _save(t);
        expect(r.backend.count('PATCH'), 0);
        expect(r.backend.stored['whatsapp'], _w);
      },
    );

    testWidgets('4. a local failure sends no PATCH and drops no key', (
      t,
    ) async {
      final r = await start(t);
      await _type(t, 'phoneField', '0999999999 ');
      await _save(t);
      expect(r.backend.count('PATCH'), 0);
      expect(r.backend.seen.where((s) => s.method == 'PATCH'), isEmpty);
      expect(r.backend.stored, {'phone': _p, 'whatsapp': _w, 'email': _e});
      expect(_text(t, 'whatsappField'), _w);
      expect(_text(t, 'emailField'), _e);
    });

    testWidgets('5. Clear empties the field and its key leaves the PATCH', (
      t,
    ) async {
      final r = await start(t);
      await _clear(t, 'email');
      expect(_text(t, 'emailField'), '');
      await _save(t);
      expect(r.backend.seen.last.body, {'phone': _p, 'whatsapp': _w});
      expect(r.backend.seen.last.body, isNot(contains('email')));
    });

    testWidgets('6. clearing one field keeps the other two', (t) async {
      final r = await start(t);
      await _clear(t, 'whatsapp');
      await _save(t);
      expect(r.backend.stored, {'phone': _p, 'email': _e});
    });

    testWidgets('7. clearing all fields sends {}', (t) async {
      final r = await start(t);
      await _clear(t, 'phone');
      await _clear(t, 'whatsapp');
      await _clear(t, 'email');
      await _save(t);
      expect(r.backend.seen.last.body, <String, dynamic>{});
    });
  });

  testWidgets('a late response for the previous store cannot overwrite the '
      'current store (IP-7 M8)', (t) async {
    final app = MerchantApp();
    final acme = FakeContactBackend()
      ..setStored(phone: _p, whatsapp: _w, email: _e);
    final beta = FakeContactBackend(tenantCode: 'beta')
      ..setStored(phone: '55555555');
    final gate = Completer<void>();
    app.adapter.handler = (o, b) {
      if (o.method == 'GET' && o.uri.path == acme.base) {
        return FakeResponse(200, <String, Object?>{
          'phone': _p,
          'whatsapp': _w,
          'email': _e,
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
    await app.pump(t, location: _route, settle: false);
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
      reason: 'the acme contact load is in flight',
    );
    GoRouter.of(t.element(find.byType(Scaffold).first)).go('/m/beta/contact');
    await t.pumpAndSettle();
    expect(_text(t, 'phoneField'), '55555555');
    gate.complete();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(_text(t, 'phoneField'), '55555555');
    expect(_text(t, 'whatsappField'), '');
    expect(_text(t, 'emailField'), '');
  });
}
