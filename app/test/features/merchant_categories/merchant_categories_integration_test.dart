import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';

import '../../helpers/fake_category_backend.dart';
import '../../helpers/fake_http_adapter.dart';
import '../../helpers/merchant_harness.dart';
import '../../helpers/test_app.dart';

const _tenants = '/me/merchant/tenants';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

({MerchantApp app, FakeCategoryBackend backend}) _rig({
  String? role = 'MERCHANT',
}) {
  final app = MerchantApp(role: role);
  final backend = FakeCategoryBackend();
  app.adapter.handler = backend.handle;
  app.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  return (app: app, backend: backend);
}

Future<void> _menu(WidgetTester t, String id, String action) async {
  await t.tap(find.byKey(Key('categoryMenu_$id')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key('categoryAction_${action}_$id')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('shell tile opens the categories screen with the tenant code', (
    t,
  ) async {
    tall(t);
    final r = _rig();
    r.backend.add('Shoes', status: 'PUBLISHED');
    await r.app.pump(t, location: '/m/acme');
    await t.tap(find.byKey(const Key('merchantTile_categories')));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/categories');
    expect(find.textContaining('Shoes'), findsOneWidget);
    expect(r.backend.seen.first.path, '/t/acme/merchant/categories');
  });

  testWidgets('full flow: open, load, create, rename, publish, unpublish, '
      'delete', (t) async {
    tall(t);
    final r = _rig();
    r.backend.add('Old', status: 'PUBLISHED', id: 'p0');
    await r.app.pump(t, location: '/m/acme/categories');
    expect(find.textContaining('Old'), findsOneWidget);

    // create
    await t.tap(find.byKey(const Key('categoryCreateButton')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('categoryNameField')), 'Hats');
    await t.tap(find.byKey(const Key('categoryNameSubmit')));
    await t.pumpAndSettle();
    final id = r.backend.rows.last['id']! as String;
    expect(find.byKey(Key('categoryStatus_$id')), findsOneWidget);

    // rename
    await _menu(t, id, 'rename');
    await t.enterText(find.byKey(const Key('categoryNameField')), 'Caps');
    await t.tap(find.byKey(const Key('categoryNameSubmit')));
    await t.pumpAndSettle();
    expect(find.textContaining('Caps'), findsOneWidget);

    // publish
    await _menu(t, id, 'publish');
    expect(r.backend.rows.last['status'], 'PUBLISHED');
    expect(find.byKey(const Key('categoriesDraftsHeader')), findsNothing);

    // unpublish
    await _menu(t, id, 'unpublish');
    await t.tap(find.byKey(const Key('categoryConfirmUnpublish')));
    await t.pumpAndSettle();
    expect(r.backend.rows.last['status'], 'DRAFT');

    // delete
    await _menu(t, id, 'delete');
    await t.tap(find.byKey(const Key('categoryConfirmDelete')));
    await t.pumpAndSettle();
    expect(r.backend.rows.map((x) => x['id']), ['p0']);
    expect(find.byKey(Key('categoryTile_$id')), findsNothing);

    // every request stayed inside the session's tenant and used no
    // tenant/user identifier from the client.
    for (final s in r.backend.seen) {
      expect(s.path, startsWith('/t/acme/merchant/categories'));
    }
    for (final h in r.app.adapter.headersSeen) {
      expect(h.keys.any((k) => k.toLowerCase().contains('tenant')), isFalse);
    }
    for (final b
        in r.app.adapter.bodiesSeen.whereType<Map<String, dynamic>>()) {
      expect(b.keys.toSet().difference({'name'}), isEmpty);
    }
  });

  testWidgets(
    'failure with a known code is shown and not turned into success',
    (t) async {
      tall(t);
      final r = _rig();
      r.backend.add('Shoes', status: 'PUBLISHED', id: 'p1');
      await r.app.pump(t, location: '/m/acme/categories');
      r.backend.failNext(
        (m, p) => p.endsWith('/unpublish'),
        FakeCategoryBackend.error(409, 'CATEGORY_HAS_PUBLISHED_PRODUCTS'),
      );
      await _menu(t, 'p1', 'unpublish');
      await t.tap(find.byKey(const Key('categoryConfirmUnpublish')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('categoryFailureSnack')), findsOneWidget);
      expect(find.textContaining('published products'), findsOneWidget);
      expect(find.byKey(const Key('categoriesDraftsHeader')), findsNothing);
      expect(r.backend.rows.single['status'], 'PUBLISHED');
    },
  );

  testWidgets('membership revoked while using the screen', (t) async {
    tall(t);
    final r = _rig();
    r.backend.add('Secret', id: 'd1');
    await r.app.pump(t, location: '/m/acme/categories');
    expect(find.textContaining('Secret'), findsOneWidget);
    // Membership is removed: the next write and the tenant list both 403.
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeCategoryBackend.error(403, 'FORBIDDEN'));
    r.backend.failNextMethod(
      'DELETE',
      FakeCategoryBackend.error(403, 'FORBIDDEN'),
    );
    await _menu(t, 'd1', 'delete');
    await t.tap(find.byKey(const Key('categoryConfirmDelete')));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/stores?access=revoked');
    expect(find.textContaining('Secret'), findsNothing);
  });

  testWidgets('403 while loading goes to the revoked page too', (t) async {
    tall(t);
    final r = _rig();
    r.backend.failNextMethod(
      'GET',
      FakeCategoryBackend.error(403, 'FORBIDDEN'),
    );
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'A')]));
    await r.app.pump(t, location: '/m/acme/categories');
    expect(r.app.location, '/m/stores?access=revoked');
  });

  testWidgets('session restoring shows loading, never Access Denied', (
    t,
  ) async {
    tall(t);
    final app = MerchantApp();
    final backend = FakeCategoryBackend()..add('Shoes');
    app.adapter.handler = backend.handle;
    app.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'A')]));
    final gate = Completer<void>();
    app.storage.readGate = gate.future;
    await t.pumpWidget(
      buildTestApp(
        initialLocation: '/m/acme/categories',
        tokenStorage: app.storage,
        authRepo: app.auth,
      ),
    );
    app.container = ProviderScope.containerOf(
      t.element(find.byType(Navigator).first),
      listen: false,
    );
    app.container.read(dioProvider).httpClientAdapter = app.adapter;
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(
      app.container.read(sessionControllerProvider).status.name,
      'restoring',
    );
    expect(find.byKey(const Key('merchantAccessDenied')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(backend.seen, isEmpty);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('merchantAccessDenied')), findsNothing);
    expect(find.textContaining('Shoes'), findsOneWidget);
  });

  testWidgets('guest is sent to merchant login keeping the destination', (
    t,
  ) async {
    tall(t);
    final app = MerchantApp(seed: false);
    await app.pump(t, location: '/m/acme/categories');
    expect(app.location, '/m/login?from=%2Fm%2Facme%2Fcategories');
  });

  testWidgets('customer navigation is untouched', (t) async {
    tall(t);
    final app = MerchantApp(role: 'CUSTOMER');
    await app.pump(t, location: '/m/acme/categories');
    expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
    expect(app.container.read(sessionControllerProvider).isCustomer, isTrue);
    expect(app.storage.clearCalls, 0);
  });
  testWidgets('category 404 + tenant reload network error: no revoked page, '
      'error with retry, recovers (F-1)', (t) async {
    tall(t);
    final r = _rig();
    r.backend.add('Hats', id: 'd1');
    await r.app.pump(t, location: '/m/acme/categories');
    expect(find.textContaining('Hats'), findsOneWidget);
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, const FakeResponse.offline());
    r.backend.failNextMethod(
      'DELETE',
      FakeCategoryBackend.error(404, 'NOT_FOUND'),
    );
    await _menu(t, 'd1', 'delete');
    await t.tap(find.byKey(const Key('categoryConfirmDelete')));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/categories');
    expect(r.app.location, isNot(contains('revoked')));
    expect(find.byType(FilledButton), findsWidgets, reason: 'retry shown');
    // Connectivity returns: Retry reloads the store list, then the categories.
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'A')]));
    await t.tap(find.byType(FilledButton).first);
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/categories');
    expect(find.textContaining('Hats'), findsOneWidget);
  });

  testWidgets('normal tenant-list failure on the categories screen: error '
      'and retry, no revoked page (F-1)', (t) async {
    tall(t);
    final r = _rig();
    r.backend.add('Shoes');
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, const FakeResponse(503, {'x': 1}));
    await r.app.pump(t, location: '/m/acme/categories');
    expect(r.app.location, '/m/acme/categories');
    expect(r.backend.seen, isEmpty);
    expect(find.textContaining('Shoes'), findsNothing);
    r.app.adapter.routes.remove(_tenants);
    r.app.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'A')]));
    await t.tap(find.byType(FilledButton).first);
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/categories');
    expect(find.textContaining('Shoes'), findsOneWidget);
  });
}
