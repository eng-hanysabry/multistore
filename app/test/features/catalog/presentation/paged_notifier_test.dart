import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';

import '../../../helpers/fake_catalog_repository.dart';

ProviderContainer containerWith(FakeCatalogRepository repo) {
  final container = ProviderContainer(
    overrides: [catalogRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  return container;
}

Future<PagedState<Category>> settleCategories(
  ProviderContainer container,
  String tenant,
) async {
  container.listen(categoriesProvider(tenant), (_, _) {});
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return container.read(categoriesProvider(tenant));
}

void main() {
  group('CategoriesNotifier', () {
    test('loads first page on build', () async {
      final repo = FakeCatalogRepository();
      final container = containerWith(repo);
      final state = await settleCategories(container, 'store1');
      expect(state.items, hasLength(2));
      expect(state.initialLoading, isFalse);
      expect(state.error, isNull);
      expect(repo.categoryCalls.single.tenant, 'store1');
    });

    test('first-page failure becomes state.error', () async {
      final repo = FakeCatalogRepository(
        categoriesError: const ApiError(
          status: 404,
          code: 'NOT_FOUND',
          message: 'Not found.',
        ),
      );
      final container = containerWith(repo);
      final state = await settleCategories(container, 'nope');
      expect(state.error, isA<ApiError>());
      expect(state.items, isEmpty);
    });

    test('loadMore appends with cursor and dedupes across pages', () async {
      final page1 = FakeCatalogRepository.defaultCategories(nextCursor: 'c2');
      final page2 = CatalogPage(
        items: [
          ...page1.items, // duplicates of page 1 must be dropped
          const Category(id: 'new-1', name: 'New'),
        ],
      );
      final repo = FakeCatalogRepository(categoriesPages: [page1, page2]);
      final container = containerWith(repo);
      await settleCategories(container, 'store1');
      final notifier = container.read(categoriesProvider('store1').notifier);
      await notifier.loadMore();
      final state = container.read(categoriesProvider('store1'));
      expect(state.items, hasLength(3)); // 2 + 1 new, duplicates removed
      expect(state.nextCursor, isNull);
      expect(repo.categoryCalls.last.cursor, 'c2');
    });

    test('duplicate loadMore while one is in flight is prevented', () async {
      final page1 = FakeCatalogRepository.defaultCategories(nextCursor: 'c2');
      final repo = FakeCatalogRepository(
        categoriesPages: [page1],
        delay: const Duration(milliseconds: 50),
      );
      final container = containerWith(repo);
      container.listen(categoriesProvider('store1'), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final notifier = container.read(categoriesProvider('store1').notifier);
      final first = notifier.loadMore();
      final second = notifier.loadMore();
      await Future.wait([first, second]);
      // one initial load + exactly one loadMore
      expect(repo.categoryCalls, hasLength(2));
    });

    test('loadMore failure keeps items and sets loadMoreError', () async {
      final page1 = FakeCatalogRepository.defaultCategories(nextCursor: 'c2');
      final repo = FakeCatalogRepository(categoriesPages: [page1]);
      final container = containerWith(repo);
      await settleCategories(container, 'store1');
      final notifier = container.read(categoriesProvider('store1').notifier);
      // Fail the next call only, after a successful first page.
      repo.categoriesError = const RateLimitError(
        retryAfter: Duration(seconds: 5),
      );
      await notifier.loadMore();
      final state = container.read(categoriesProvider('store1'));
      expect(state.items, hasLength(2)); // first page stays visible
      expect(state.loadMoreError, isA<RateLimitError>());
      expect(state.loadingMore, isFalse);
    });

    test('refresh resets the cursor', () async {
      final page1 = FakeCatalogRepository.defaultCategories(nextCursor: 'c2');
      final repo = FakeCatalogRepository(categoriesPages: [page1]);
      final container = containerWith(repo);
      await settleCategories(container, 'store1');
      final notifier = container.read(categoriesProvider('store1').notifier);
      await notifier.loadMore();
      await notifier.refresh();
      expect(repo.categoryCalls.last.cursor, isNull);
    });

    test('tenant switch: stale response of old tenant is ignored', () async {
      final repo = FakeCatalogRepository(
        delay: const Duration(milliseconds: 40),
      );
      final container = containerWith(repo);
      final subA = container.listen(categoriesProvider('tenantA'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      // Switch away before tenantA's response lands.
      subA.close(); // disposes the autoDispose provider
      container.listen(categoriesProvider('tenantB'), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final stateB = container.read(categoriesProvider('tenantB'));
      expect(stateB.items, hasLength(2));
      expect(
        repo.categoryCalls.map((c) => c.tenant),
        containsAll(['tenantA', 'tenantB']),
      );
      // tenantA's provider was disposed; its late result changed nothing.
      expect(
        container.read(categoriesProvider('tenantB')).items.map((c) => c.name),
        ['Category 0', 'Category 1'],
      );
    });
  });

  group('ProductsNotifier', () {
    test('passes filter (categoryId / q) to the repository', () async {
      final repo = FakeCatalogRepository();
      final container = containerWith(repo);
      const args = ProductsArgs(
        tenantCode: 'store1',
        filter: ProductsFilter(categoryId: 'cat-1', q: 'tea'),
      );
      container.listen(productsProvider(args), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final call = repo.productCalls.single;
      expect(call.tenant, 'store1');
      expect(call.filter.categoryId, 'cat-1');
      expect(call.filter.q, 'tea');
    });

    test(
      'query change is a new instance: no shared cursor, no stale mix',
      () async {
        final repo = FakeCatalogRepository();
        final container = containerWith(repo);
        const argsA = ProductsArgs(
          tenantCode: 'store1',
          filter: ProductsFilter(q: 'tea'),
        );
        const argsB = ProductsArgs(
          tenantCode: 'store1',
          filter: ProductsFilter(q: 'coffee'),
        );
        final subA = container.listen(productsProvider(argsA), (_, _) {});
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        subA.close();
        container.listen(productsProvider(argsB), (_, _) {});
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        final stateB = container.read(productsProvider(argsB));
        expect(stateB.items, isNotEmpty);
        expect(
          repo.productCalls.map((c) => c.filter.q),
          containsAll(['tea', 'coffee']),
        );
        // Each query requested with a fresh (null) cursor.
        expect(repo.productCalls.every((c) => c.cursor == null), isTrue);
      },
    );
  });

  group('productProvider', () {
    test('loads product details for the keyed tenant', () async {
      final repo = FakeCatalogRepository();
      final container = containerWith(repo);
      const key = (tenantCode: 'store1', productId: 'p1');
      final sub = container.listen(productProvider(key), (_, _) {});
      addTearDown(sub.close);
      final product = await container.read(productProvider(key).future);
      expect(product.name, 'Product A');
      expect(repo.detailCalls.single.tenant, 'store1');
    });

    test('404 surfaces as error', () async {
      final repo = FakeCatalogRepository(
        productError: const ApiError(
          status: 404,
          code: 'NOT_FOUND',
          message: 'Not found.',
        ),
      );
      final container = containerWith(repo);
      const key = (tenantCode: 'store1', productId: 'p1');
      final sub = container.listen(productProvider(key), (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        container.read(productProvider(key).future),
        throwsA(isA<ApiError>()),
      );
    });
  });
}
