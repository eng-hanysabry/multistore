import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/catalog/presentation/screens/product_details_screen.dart';

import '../../fixtures/catalog_fixtures.dart';
import '../../helpers/fake_http_adapter.dart';
import '../../helpers/test_app.dart';

/// Guest Browse Integration Test (Phase 7): the whole M1 journey over a
/// scripted in-memory Dio adapter — no external network, real ApiClient +
/// repository + DTO parsing + router + screens.
void main() {
  const base = 'https://api.test/v1';
  const tenant = 'store1';
  const categoriesPath = '/v1/t/$tenant/categories';
  const productsPath = '/v1/t/$tenant/products';
  // Product 0 of productsPageJson carries this id (idPrefix + '0').
  const productId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa0';
  const productPath = '/v1/t/$tenant/products/$productId';

  late FakeHttpAdapter adapter;

  Widget app({Locale locale = const Locale('en')}) {
    adapter = FakeHttpAdapter();
    final dio = buildDio(const Environment(apiBaseUrl: base))
      ..httpClientAdapter = adapter;
    // No repository override: the real CatalogRepositoryImpl runs over the
    // scripted adapter, so DTO parsing and request shapes are exercised too.
    return buildTestApp(
      locale: locale,
      apiBaseUrl: base,
      extraOverrides: [dioProvider.overrideWithValue(dio)],
    );
  }

  void scriptHappyPath() {
    adapter.onGet(
      categoriesPath,
      FakeResponse(200, categoriesPageJson(count: 2)),
    );
    adapter.onGet(productsPath, FakeResponse(200, productsPageJson(count: 2)));
    adapter.onGet(productPath, FakeResponse(200, productJson(id: productId)));
  }

  testWidgets(
    'guest journey: code → categories → products → search → detail → image (en)',
    (tester) async {
      final widget = app();
      scriptHappyPath();
      await tester.pumpWidget(widget);
      await tester.pump();

      // 1. Enter tenant code.
      await tester.enterText(find.byType(TextField), tenant);
      await tester.tap(find.text('Open store'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Store $tenant'), findsOneWidget);

      // 2. Load categories.
      await tester.tap(find.text('Categories'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Category 0'), findsOneWidget);
      expect(adapter.requests.map((u) => u.path), contains(categoriesPath));

      // 3-4. Open a category → its products load with the categoryId filter.
      await tester.tap(find.text('Category 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Product 0'), findsOneWidget);
      expect(
        adapter.requests
            .where((u) => u.path == productsPath)
            .last
            .queryParameters['categoryId'],
        '11111111-1111-1111-1111-111111111110',
      );

      // 5. Back to the store home, then search.
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      expect(find.text('Store $tenant'), findsOneWidget);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'tea');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 100));
      final searchRequest = adapter.requests.lastWhere(
        (u) => u.path == productsPath && u.queryParameters.containsKey('q'),
      );
      expect(searchRequest.queryParameters['q'], 'tea');

      // 6. Open product detail (from search results).
      await tester.tap(find.text('Product 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Product A', skipOffstage: false), findsOneWidget);

      // 7. D3 image URI resolution against the prefixed base URL.
      final resolved = resolveProductImageUrl(
        base,
        '/t/$tenant/products/$productId/media/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/image',
      );

      expect(
        resolved,
        'https://api.test/v1/t/$tenant/products/$productId/media/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/image',
      );

      // 8. Image state rendered (test binding answers 400 → error placeholder;
      // the details still render). The 400 arrives asynchronously.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(find.text('Product A', skipOffstage: false), findsOneWidget);
    },
  );

  testWidgets('guest journey works in Arabic RTL', (tester) async {
    final widget = app(locale: const Locale('ar'));
    scriptHappyPath();
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.enterText(find.byType(TextField), tenant);
    await tester.tap(find.text('افتح المتجر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('الأقسام'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Category 0'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Category 0'))),
      TextDirection.rtl,
    );
  });

  testWidgets('404: unknown tenant shows store-not-found, no detail', (
    tester,
  ) async {
    final widget = app();
    adapter.onGet('/v1/t/ghost/categories', FakeResponse(404, errorEnvelope()));
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ghost');
    await tester.tap(find.text('Open store'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Categories'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Store not found'), findsOneWidget);
  });

  testWidgets(
    '429: Retry-After header drives the wait state; manual retry succeeds',
    (tester) async {
      final widget = app();
      adapter.onGet(
        categoriesPath,
        FakeResponse(
          429,
          errorEnvelope(code: 'RATE_LIMITED'),
          headers: {'retry-after': '2'},
        ),
      );
      adapter.onGet(
        categoriesPath,
        FakeResponse(200, categoriesPageJson(count: 1)),
      );
      await tester.pumpWidget(widget);
      await tester.pump();
      await tester.enterText(find.byType(TextField), tenant);
      await tester.tap(find.text('Open store'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Categories'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('You can retry in 2 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Category 0'), findsOneWidget);
    },
  );
}
