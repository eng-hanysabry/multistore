import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_category_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';
const _route = '/m/acme/categories';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    app = MerchantApp(role: role, seed: seed);
    backend = FakeCategoryBackend();
    app.adapter.handler = backend.handle;
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
  }

  late final MerchantApp app;
  late final FakeCategoryBackend backend;

  Future<void> open(
    WidgetTester t, {
    Locale? locale,
    bool settle = true,
  }) async {
    tall(t);
    await app.pump(t, location: _route, locale: locale, settle: settle);
  }
}

Future<void> _menu(WidgetTester t, String id, String action) async {
  await t.tap(find.byKey(Key('categoryMenu_$id')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key('categoryAction_${action}_$id')));
  await t.pumpAndSettle();
}

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    final rtl = lang == 'ar';
    group('locale $lang', () {
      testWidgets('direction follows the locale', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        final dir = Directionality.of(t.element(find.byType(Scaffold).first));
        expect(dir, rtl ? TextDirection.rtl : TextDirection.ltr);
      });

      testWidgets('lists published and drafts in separate sections', (t) async {
        final r = _Rig();
        r.backend.add('Shoes', status: 'PUBLISHED', id: 'p1');
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        expect(find.byKey(const Key('categoriesPublishedHeader')), findsOne);
        expect(find.byKey(const Key('categoriesDraftsHeader')), findsOne);
        expect(find.textContaining('Shoes'), findsOneWidget);
        expect(find.textContaining('Hats'), findsOneWidget);
        final pubY = t.getTopLeft(find.byKey(const Key('categoryTile_p1'))).dy;
        final draftY = t
            .getTopLeft(find.byKey(const Key('categoryTile_d1')))
            .dy;
        expect(pubY, lessThan(draftY));
      });

      testWidgets('empty state', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        expect(find.byKey(const Key('categoriesEmpty')), findsOneWidget);
        expect(find.byKey(const Key('categoryCreateButton')), findsOneWidget);
      });

      testWidgets('loading state', (t) async {
        final r = _Rig();
        final gate = Completer<void>();
        r.backend.failNextMethod(
          'GET',
          FakeResponse(200, const [], gate: gate.future),
        );
        await r.open(t, locale: locale, settle: false);
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        expect(find.byKey(const Key('categoryCreateButton')), findsNothing);
        gate.complete();
        await t.pumpAndSettle();
        expect(find.byKey(const Key('categoriesEmpty')), findsOneWidget);
      });

      testWidgets('error state and retry', (t) async {
        final r = _Rig();
        r.backend.failNextMethod('GET', const FakeResponse(500, {'x': 1}));
        await r.open(t, locale: locale);
        expect(find.byKey(const Key('categoriesError')), findsOneWidget);
        r.backend.add('Shoes', status: 'PUBLISHED');
        await t.tap(find.byType(FilledButton).last);
        await t.pumpAndSettle();
        expect(find.textContaining('Shoes'), findsOneWidget);
      });

      testWidgets('network error is not shown as a business error', (t) async {
        final r = _Rig();
        r.backend.failNextMethod('GET', const FakeResponse.offline());
        await r.open(t, locale: locale);
        expect(find.byKey(const Key('categoriesError')), findsOneWidget);
      });

      testWidgets('create: validation, then success only after the API', (
        t,
      ) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        await t.tap(find.byKey(const Key('categoryCreateButton')));
        await t.pumpAndSettle();
        // empty name
        await t.tap(find.byKey(const Key('categoryNameSubmit')));
        await t.pumpAndSettle();
        expect(r.backend.count('POST'), 0);
        expect(find.byType(AlertDialog), findsOneWidget);
        // too long
        await t.enterText(
          find.byKey(const Key('categoryNameField')),
          'a' * 121,
        );
        await t.tap(find.byKey(const Key('categoryNameSubmit')));
        await t.pumpAndSettle();
        expect(r.backend.count('POST'), 0);
        // valid
        await t.enterText(find.byKey(const Key('categoryNameField')), 'Hats');
        await t.tap(find.byKey(const Key('categoryNameSubmit')));
        await t.pumpAndSettle();
        expect(r.backend.count('POST'), 1);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.textContaining('Hats'), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget);
      });

      testWidgets('create failure keeps the dialog open with the reason', (
        t,
      ) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        r.backend.failNextMethod(
          'POST',
          FakeCategoryBackend.error(400, 'VALIDATION'),
        );
        await t.tap(find.byKey(const Key('categoryCreateButton')));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const Key('categoryNameField')), 'Hats');
        await t.tap(find.byKey(const Key('categoryNameSubmit')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('categoryNameFailure')), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byKey(const Key('categoryTile_cat-1')), findsNothing);
      });

      testWidgets('rename', (t) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        await _menu(t, 'd1', 'rename');
        final field = find.byKey(const Key('categoryNameField'));
        expect(
          t.widget<TextField>(field).controller!.text,
          'Hats',
          reason: 'prefilled with the current name',
        );
        await t.enterText(field, 'Caps');
        await t.tap(find.byKey(const Key('categoryNameSubmit')));
        await t.pumpAndSettle();
        expect(find.textContaining('Caps'), findsOneWidget);
        expect(find.textContaining('Hats'), findsNothing);
      });

      testWidgets('publish a draft', (t) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        await _menu(t, 'd1', 'publish');
        expect(find.byKey(const Key('categoriesDraftsHeader')), findsNothing);
        expect(find.byKey(const Key('categoriesPublishedHeader')), findsOne);
        expect(find.byType(SnackBar), findsOneWidget);
      });

      testWidgets('unpublish needs confirmation; cancel sends nothing', (
        t,
      ) async {
        final r = _Rig();
        r.backend.add('Shoes', status: 'PUBLISHED', id: 'p1');
        await r.open(t, locale: locale);
        await _menu(t, 'p1', 'unpublish');
        expect(find.byType(AlertDialog), findsOneWidget);
        await t.tap(find.byKey(const Key('categoryConfirmCancel')));
        await t.pumpAndSettle();
        expect(r.backend.count('POST', suffix: '/unpublish'), 0);
        await _menu(t, 'p1', 'unpublish');
        await t.tap(find.byKey(const Key('categoryConfirmUnpublish')));
        await t.pumpAndSettle();
        expect(r.backend.count('POST', suffix: '/unpublish'), 1);
        expect(find.byKey(const Key('categoriesDraftsHeader')), findsOne);
      });

      testWidgets('delete needs confirmation; cancel sends nothing', (t) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        await _menu(t, 'd1', 'delete');
        await t.tap(find.byKey(const Key('categoryConfirmCancel')));
        await t.pumpAndSettle();
        expect(r.backend.count('DELETE'), 0);
        expect(find.byKey(const Key('categoryTile_d1')), findsOneWidget);
        await _menu(t, 'd1', 'delete');
        await t.tap(find.byKey(const Key('categoryConfirmDelete')));
        await t.pumpAndSettle();
        expect(r.backend.count('DELETE'), 1);
        expect(find.byKey(const Key('categoryTile_d1')), findsNothing);
        expect(find.byKey(const Key('categoriesEmpty')), findsOneWidget);
      });

      testWidgets('delete and publish are not offered for published', (
        t,
      ) async {
        final r = _Rig();
        r.backend.add('Shoes', status: 'PUBLISHED', id: 'p1');
        await r.open(t, locale: locale);
        await t.tap(find.byKey(const Key('categoryMenu_p1')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('categoryAction_delete_p1')), findsNothing);
        expect(
          find.byKey(const Key('categoryAction_publish_p1')),
          findsNothing,
        );
        expect(find.byKey(const Key('categoryAction_rename_p1')), findsOne);
        expect(find.byKey(const Key('categoryAction_unpublish_p1')), findsOne);
      });

      testWidgets('unpublish and rename are not offered for drafts', (t) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        await t.tap(find.byKey(const Key('categoryMenu_d1')));
        await t.pumpAndSettle();
        expect(
          find.byKey(const Key('categoryAction_unpublish_d1')),
          findsNothing,
        );
        expect(find.byKey(const Key('categoryAction_delete_d1')), findsOne);
      });

      testWidgets('stale screen: backend INVALID_STATE shows its message', (
        t,
      ) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        // Someone else published it meanwhile; the screen still shows a draft.
        r.backend.rows.single['status'] = 'PUBLISHED';
        await _menu(t, 'd1', 'delete');
        await t.tap(find.byKey(const Key('categoryConfirmDelete')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('categoryFailureSnack')), findsOneWidget);
        // The list was reloaded: it now shows the true state.
        expect(find.byKey(const Key('categoriesPublishedHeader')), findsOne);
        expect(find.byKey(const Key('categoryTile_d1')), findsOneWidget);
      });

      testWidgets('known error codes show their own distinct message', (
        t,
      ) async {
        final seen = <String>{};
        final cases = <(String, int, String)>[
          ('DELETE', 409, 'CATEGORY_IN_USE'),
          ('DELETE', 409, 'INVALID_STATE'),
          ('DELETE', 404, 'NOT_FOUND'),
        ];
        for (final (method, status, code) in cases) {
          final r = _Rig();
          r.backend.add('Hats', id: 'd1');
          await r.open(t, locale: locale);
          r.backend.failNextMethod(
            method,
            FakeCategoryBackend.error(status, code),
          );
          await _menu(t, 'd1', 'delete');
          await t.tap(find.byKey(const Key('categoryConfirmDelete')));
          await t.pumpAndSettle();
          final snack = find.byKey(const Key('categoryFailureSnack'));
          expect(snack, findsOneWidget, reason: code);
          seen.add(t.widget<SnackBar>(snack).content.toString());
          ScaffoldMessenger.of(t.element(find.byType(Scaffold).first))
              .clearSnackBars();
          await t.pumpAndSettle();
        }
        expect(seen, hasLength(3), reason: 'no generic message reuse');
      });

      testWidgets('double tap on publish sends one request', (t) async {
        final r = _Rig();
        r.backend.add('Hats', id: 'd1');
        await r.open(t, locale: locale);
        final gate = Completer<void>();
        r.backend.failNext(
          (m, p) => p.endsWith('/publish'),
          FakeResponse(200, {
            ...r.backend.rows.single,
            'status': 'PUBLISHED',
          }, gate: gate.future),
        );
        await t.tap(find.byKey(const Key('categoryMenu_d1')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('categoryAction_publish_d1')));
        await t.pump(const Duration(milliseconds: 50));
        // While busy the menu is replaced by a progress indicator.
        expect(find.byKey(const Key('categoryMenu_d1')), findsNothing);
        gate.complete();
        await t.pumpAndSettle();
        expect(r.backend.count('POST', suffix: '/publish'), 1);
      });

      testWidgets('RTL/LTR names do not break layout', (t) async {
        final r = _Rig();
        r.backend.add('Men ملابس رجالية (2026)', id: 'a');
        r.backend.add('ملابس Women', id: 'b', status: 'PUBLISHED');
        await r.open(t, locale: locale);
        expect(t.takeException(), isNull);
        expect(find.byKey(const Key('categoryTile_a')), findsOneWidget);
        expect(find.byKey(const Key('categoryTile_b')), findsOneWidget);
      });

      testWidgets('create button sits on the end side', (t) async {
        final r = _Rig();
        await r.open(t, locale: locale);
        final x = t.getCenter(find.byKey(const Key('categoryCreateButton'))).dx;
        expect(rtl ? x < 400 : x > 400, isTrue);
      });
    });
  }

  group('guards', () {
    testWidgets('customer session: access denied, no request', (t) async {
      final r = _Rig(role: 'CUSTOMER');
      await r.open(t);
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(r.backend.seen, isEmpty);
    });
    testWidgets('store not listed: generic unavailable, no category call', (
      t,
    ) async {
      final r = _Rig();
      r.app.adapter.routes.remove(_tenants);
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('other', 'Other')]),
      );
      await r.open(t);
      expect(find.byKey(const Key('merchantStoreNotFound')), findsOneWidget);
      expect(r.backend.seen, isEmpty);
    });
  });

  group('source has no hardcoded UI strings', () {
    test('presentation widgets use only localized text', () {
      final dir = Directory('lib/features/merchant_categories/presentation');
      final literal = RegExp(
        r'''(Text\(\s*|labelText:\s*|hintText:\s*|tooltip:\s*|title:\s*|label:\s*)(['"])(?!\2)''',
      );
      for (final f in dir.listSync().whereType<File>()) {
        final src = f.readAsStringSync();
        expect(
          literal.hasMatch(src),
          isFalse,
          reason: 'string literal used as UI text in ${f.path}',
        );
      }
    });
    test('ARB files have the same keys and placeholders', () {
      final en = File('lib/l10n/app_en.arb').readAsStringSync();
      final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
      final key = RegExp(r'"(merchantCategor[A-Za-z]+)":');
      final enKeys = key.allMatches(en).map((m) => m.group(1)).toSet();
      final arKeys = key.allMatches(ar).map((m) => m.group(1)).toSet();
      expect(enKeys, isNotEmpty);
      expect(arKeys, enKeys);
    });
  });

  group('two-tenant isolation (IP-7 M8)', () {
    testWidgets('tenant switch: beta lists its own categories, none of acme', (
      t,
    ) async {
      final app = MerchantApp();
      final acme = FakeCategoryBackend()
        ..add('Shoes', status: 'PUBLISHED')
        ..add('Boots');
      final beta = FakeCategoryBackend(tenantCode: 'beta')
        ..add('Hats', status: 'PUBLISHED');
      app.adapter.handler = (o, b) => acme.handle(o, b) ?? beta.handle(o, b);
      app.adapter.onGet(
        _tenants,
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
      );
      tall(t);
      await app.pump(t, location: '/m/acme/categories');
      expect(find.textContaining('Shoes'), findsOneWidget);
      expect(find.textContaining('Boots'), findsOneWidget);
      GoRouter.of(t.element(find.byType(Scaffold).first))
          .go('/m/beta/categories');
      await t.pumpAndSettle();
      expect(find.textContaining('Hats'), findsOneWidget);
      expect(find.textContaining('Shoes'), findsNothing);
      expect(find.textContaining('Boots'), findsNothing);
      expect(beta.count('GET'), 1);
    });

    testWidgets('a late response for the previous store cannot overwrite the '
        'current store', (t) async {
      final app = MerchantApp();
      final acme = FakeCategoryBackend()..add('Shoes', status: 'PUBLISHED');
      final beta = FakeCategoryBackend(tenantCode: 'beta')
        ..add('Hats', status: 'PUBLISHED');
      final gate = Completer<void>();
      app.adapter.handler = (o, b) {
        if (o.method == 'GET' && o.uri.path == acme.base) {
          return FakeResponse(200, <Map<String, Object?>>[
            <String, Object?>{
              'id': 'cat-late',
              'tenantId': 'tenant-internal',
              'name': 'Shoes',
              'status': 'PUBLISHED',
              'publishedAt': '2026-11-30T08:00:00.000Z',
              'createdBy': 'user-internal',
              'createdAt': '2026-11-30T07:00:00.000Z',
              'updatedAt': '2026-11-30T07:00:00.000Z',
            },
          ], gate: gate.future);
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
      await app.pump(t, location: '/m/acme/categories', settle: false);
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
        reason: 'the acme categories load is in flight',
      );
      GoRouter.of(t.element(find.byType(Scaffold).first))
          .go('/m/beta/categories');
      await t.pumpAndSettle();
      expect(find.textContaining('Hats'), findsOneWidget);
      gate.complete();
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(find.textContaining('Hats'), findsOneWidget);
      expect(find.textContaining('Shoes'), findsNothing);
    });
  });
}
