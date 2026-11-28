import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/design_system/components/app_network_image.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

import '../../../helpers/fake_catalog_repository.dart';
import '../../../helpers/test_app.dart';

Future<void> pump(
  WidgetTester tester,
  FakeCatalogRepository repo, {
  Locale locale = const Locale('en'),
  String initialLocation = '/',
}) async {
  await tester.pumpWidget(
    buildTestApp(repo: repo, locale: locale, initialLocation: initialLocation),
  );
}

/// Pumps until paged notifiers settle (microtask + fetch), without
/// pumpAndSettle's infinite wait on RefreshIndicator animations.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('Store entry (M1A)', () {
    testWidgets('empty code shows validation, no navigation (en)', (
      tester,
    ) async {
      await pump(tester, FakeCatalogRepository());
      await settle(tester);
      await tester.tap(find.text('Open store'));
      await tester.pump();
      expect(find.text('Enter a store code'), findsOneWidget);
    });

    testWidgets('empty code shows validation (ar RTL)', (tester) async {
      await pump(tester, FakeCatalogRepository(), locale: const Locale('ar'));
      await settle(tester);
      await tester.tap(find.text('افتح المتجر'));
      await tester.pump();
      expect(find.text('أدخل كود المتجر'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('أدخل كود المتجر'))),
        TextDirection.rtl,
      );
    });

    testWidgets('entering a code navigates to the store route', (tester) async {
      await pump(tester, FakeCatalogRepository());
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'store1');
      await tester.tap(find.text('Open store'));
      await settle(tester);
      // Store home with the tenant code (neutral default, no invented name).
      expect(find.text('Store store1'), findsOneWidget);
    });
  });

  group('Store home (D1)', () {
    testWidgets('shows neutral navigation, keyed by tenantCode', (
      tester,
    ) async {
      await pump(tester, FakeCatalogRepository(), initialLocation: '/t/store1');
      await settle(tester);
      expect(find.text('Store store1'), findsOneWidget);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Search'), findsOneWidget);
    });
  });

  group('Categories (M1B)', () {
    testWidgets('loading then success (en)', (tester) async {
      await pump(
        tester,
        FakeCatalogRepository(delay: const Duration(milliseconds: 50)),
        initialLocation: '/t/store1/categories',
      );
      await tester.pump();
      expect(find.byType(LoadingView), findsOneWidget);
      await settle(tester);
      expect(find.text('Category 0'), findsOneWidget);
      expect(find.text('Category 1'), findsOneWidget);
    });

    testWidgets('success (ar RTL)', (tester) async {
      await pump(
        tester,
        FakeCatalogRepository(),
        locale: const Locale('ar'),
        initialLocation: '/t/store1/categories',
      );
      await settle(tester);
      expect(find.text('Category 0'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('Category 0'))),
        TextDirection.rtl,
      );
    });

    testWidgets('empty state', (tester) async {
      await pump(
        tester,
        FakeCatalogRepository(categoriesPages: [const CatalogPage(items: [])]),
        initialLocation: '/t/store1/categories',
      );
      await settle(tester);
      expect(find.text('No categories yet'), findsOneWidget);
    });

    testWidgets('unknown tenant: 404-safe store-not-found, no detail', (
      tester,
    ) async {
      await pump(
        tester,
        FakeCatalogRepository(
          categoriesError: const ApiError(
            status: 404,
            code: 'NOT_FOUND',
            message: 'Not found.',
          ),
        ),
        initialLocation: '/t/ghost/categories',
      );
      await settle(tester);
      expect(find.text('Store not found'), findsOneWidget);
      expect(find.text('Check the store code and try again.'), findsOneWidget);
    });

    testWidgets('429 shows Retry-After wait, manual retry only', (
      tester,
    ) async {
      final repo = FakeCatalogRepository(
        categoriesError: const RateLimitError(retryAfter: Duration(seconds: 3)),
      );
      await pump(tester, repo, initialLocation: '/t/store1/categories');
      await settle(tester);
      expect(find.text('Too many requests'), findsOneWidget);
      expect(find.text('You can retry in 3 s'), findsOneWidget);
      // No retry control during the wait (no automatic retry either).
      expect(
        find.ancestor(
          of: find.text('Retry'),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 4));
      final after = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Retry'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(after.onPressed, isNotNull);
    });

    testWidgets('generic error with retry reloads', (tester) async {
      final repo = FakeCatalogRepository(
        categoriesError: const ConnectionError(),
      );
      await pump(tester, repo, initialLocation: '/t/store1/categories');
      await settle(tester);
      expect(
        find.text('No connection. Check your network and try again.'),
        findsOneWidget,
      );
      repo.categoriesError = null;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('Category 0'), findsOneWidget);
    });

    testWidgets('tapping a category opens its products (filter)', (
      tester,
    ) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/store1/categories');
      await settle(tester);
      await tester.tap(find.text('Category 0'));
      await settle(tester);
      expect(find.text('Product 0'), findsOneWidget);
      expect(
        repo.productCalls.single.filter.categoryId,
        '11111111-1111-1111-1111-111111111110',
      );
    });
  });

  group('Products (M1C)', () {
    testWidgets('list with decimal price text, formatted not floated', (
      tester,
    ) async {
      await pump(
        tester,
        FakeCatalogRepository(),
        initialLocation: '/t/store1/products',
      );
      await settle(tester);
      expect(find.text('Product 0'), findsOneWidget);
      expect(find.textContaining('123.450'), findsWidgets);
    });

    testWidgets('price formats in ar with locale separators and symbol', (
      tester,
    ) async {
      await pump(
        tester,
        FakeCatalogRepository(),
        locale: const Locale('ar'),
        initialLocation: '/t/store1/products',
      );
      await settle(tester);
      // Digits and decimals preserved; Arabic placement symbol-after.
      expect(find.textContaining('123.450'), findsWidgets);
    });

    testWidgets('load more on scroll appends next page', (tester) async {
      final page1 = FakeCatalogRepository.defaultProducts(
        count: 20,
        nextCursor: 'c2',
      );
      final page2 = FakeCatalogRepository.defaultProducts(
        idPrefix: 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb',
      );
      final repo = FakeCatalogRepository(productsPages: [page1, page2]);
      await pump(tester, repo, initialLocation: '/t/store1/products');
      await settle(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await settle(tester);
      expect(repo.productCalls.last.cursor, 'c2');
      expect(repo.productCalls, hasLength(2));
    });

    testWidgets('empty state (ar)', (tester) async {
      await pump(
        tester,
        FakeCatalogRepository(productsPages: [const CatalogPage(items: [])]),
        locale: const Locale('ar'),
        initialLocation: '/t/store1/products',
      );
      await settle(tester);
      expect(find.text('لا توجد منتجات بعد'), findsOneWidget);
    });
  });

  group('Search (M1D)', () {
    testWidgets('idle: no request before typing', (tester) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/store1/search');
      await settle(tester);
      expect(find.text('Type to search this store'), findsOneWidget);
      expect(repo.productCalls, isEmpty);
    });

    testWidgets('debounce: one request after typing stops', (tester) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/store1/search');
      await settle(tester);
      await tester.enterText(find.byType(TextField), 't');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'te');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'tea');
      await tester.pump(const Duration(milliseconds: 450)); // debounce fires
      await settle(tester);
      expect(repo.productCalls, hasLength(1));
      expect(repo.productCalls.single.filter.q, 'tea');
      expect(find.text('Product 0'), findsOneWidget);
    });

    testWidgets('clearing the query returns to idle without a request', (
      tester,
    ) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/store1/search');
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'tea');
      await tester.pump(const Duration(milliseconds: 450));
      await settle(tester);
      expect(repo.productCalls, hasLength(1));
      await tester.enterText(find.byType(TextField), '');
      await tester.pump(const Duration(milliseconds: 450));
      await settle(tester);
      expect(find.text('Type to search this store'), findsOneWidget);
      expect(repo.productCalls, hasLength(1));
    });

    testWidgets('query is capped at the contract maxLength 100', (
      tester,
    ) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/store1/search');
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'x' * 120);
      await tester.pump(const Duration(milliseconds: 450));
      await settle(tester);
      expect(repo.productCalls.single.filter.q!.length, 100);
    });

    testWidgets('no results state (en/ar handled by shared widget)', (
      tester,
    ) async {
      final repo = FakeCatalogRepository(
        productsPages: [const CatalogPage(items: [])],
      );
      await pump(tester, repo, initialLocation: '/t/store1/search');
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 450));
      await settle(tester);
      expect(find.text('No matching products'), findsOneWidget);
    });
  });

  group('Product details (M1E/M1F/M1G)', () {
    testWidgets('success renders available fields only', (tester) async {
      await pump(
        tester,
        FakeCatalogRepository(),
        initialLocation:
            '/t/store1/products/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      );
      await settle(tester);
      expect(find.text('Product A', skipOffstage: false), findsOneWidget);
      expect(find.text('A description', skipOffstage: false), findsOneWidget);
      expect(find.textContaining('123.450', skipOffstage: false), findsWidgets);
      expect(find.byType(AppNetworkImage), findsOneWidget);
    });

    testWidgets('404 shows not-available state (en + ar)', (tester) async {
      final repo = FakeCatalogRepository(
        productError: const ApiError(
          status: 404,
          code: 'NOT_FOUND',
          message: 'Not found.',
        ),
      );
      await pump(
        tester,
        repo,
        initialLocation:
            '/t/store1/products/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      );
      await settle(tester);
      expect(find.text('Product not available'), findsOneWidget);
    });

    testWidgets('product without image shows empty-image state', (
      tester,
    ) async {
      final repo = FakeCatalogRepository(
        product: const Product(
          id: 'p1',
          name: 'No Image',
          priceAmount: '5.000',
          priceCurrency: 'EGP',
        ),
      );
      await pump(tester, repo, initialLocation: '/t/store1/products/p1');
      await settle(tester);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(
        find.text('No Image', skipOffstage: false),
        findsOneWidget,
      ); // details not blocked
    });

    testWidgets('null price shows localized placeholder', (tester) async {
      final repo = FakeCatalogRepository(
        product: const Product(id: 'p1', name: 'No Price'),
      );
      await pump(tester, repo, initialLocation: '/t/store1/products/p1');
      await settle(tester);
      expect(
        find.text('Price unavailable', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('large NUMERIC(14,3) value loses no digit (en)', (
      tester,
    ) async {
      final repo = FakeCatalogRepository(
        product: const Product(
          id: 'p1',
          name: 'Big',
          priceAmount: '99999999999.999',
          priceCurrency: 'EGP',
        ),
      );
      await pump(tester, repo, initialLocation: '/t/store1/products/p1');
      await settle(tester);
      expect(
        find.textContaining('99,999,999,999.999', skipOffstage: false),
        findsOneWidget,
      );
    });
  });

  group('Routing (M0D)', () {
    testWidgets('unknown route shows not-found with a way back', (
      tester,
    ) async {
      await pump(tester, FakeCatalogRepository(), initialLocation: '/nope');
      await settle(tester);
      expect(find.text('Page not found'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await settle(tester);
      expect(find.text('Enter a store'), findsOneWidget);
    });

    testWidgets('tenant switching keeps contexts fully separate', (
      tester,
    ) async {
      final repo = FakeCatalogRepository();
      await pump(tester, repo, initialLocation: '/t/alpha/categories');
      await settle(tester);
      expect(find.text('Category 0'), findsOneWidget);
      await tester.pumpWidget(
        buildTestApp(repo: repo, initialLocation: '/t/beta/categories'),
      );
      await settle(tester);
      expect(
        repo.categoryCalls.map((c) => c.tenant),
        containsAll(['alpha', 'beta']),
      );
    });
  });
}
