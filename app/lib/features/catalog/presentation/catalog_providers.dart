import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/catalog/data/catalog_repository_impl.dart';
import 'package:multistore_app/features/catalog/data/public_catalog_api.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) =>
      CatalogRepositoryImpl(PublicCatalogApi(ref.watch(apiClientProvider))),
);

/// Page-size cap from the contract (limit max 50); the server default is 20.
const catalogPageSize = 20;

/// Shared paged-list state. Cursor is reset whenever the provider's key
/// (tenant, filter or query) changes, because each key is a separate family
/// instance (M1C/M1D).
class PagedState<T> {
  const PagedState({
    required this.items,
    this.nextCursor,
    this.initialLoading = false,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final List<T> items;
  final String? nextCursor;
  final bool initialLoading;
  final bool loadingMore;

  /// Failure of the first page / refresh: replaces the list UI.
  final AppError? error;

  /// Failure of a later page: the loaded items stay visible (M1C).
  final AppError? loadMoreError;

  bool get isEmpty => items.isEmpty && !initialLoading && error == null;

  PagedState<T> copyWith({
    List<T>? items,
    String? Function()? nextCursor,
    bool? initialLoading,
    bool? loadingMore,
    AppError? Function()? error,
    AppError? Function()? loadMoreError,
  }) {
    return PagedState<T>(
      items: items ?? this.items,
      nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
      initialLoading: initialLoading ?? this.initialLoading,
      loadingMore: loadingMore ?? this.loadingMore,
      error: error == null ? this.error : error(),
      loadMoreError: loadMoreError == null
          ? this.loadMoreError
          : loadMoreError(),
    );
  }
}

/// Cursor-paged list controller with stale-result and duplicate-request
/// guards (M1C): a tenant/filter/query change is a new provider instance and
/// disposes this one, which makes every in-flight response stale.
abstract class PagedNotifier<T> extends Notifier<PagedState<T>> {
  bool _disposed = false;
  int _epoch = 0;

  Future<CatalogPage<T>> fetchPage({String? cursor});

  String idOf(T item);

  @override
  PagedState<T> build() {
    ref.onDispose(() => _disposed = true);
    unawaited(Future<void>.microtask(refresh));
    return const PagedState(items: [], initialLoading: true);
  }

  List<T> _dedupe(Iterable<T> items) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(idOf(item))) item,
    ];
  }

  /// First page / pull-to-refresh: resets the cursor (M1C).
  Future<void> refresh() async {
    final epoch = ++_epoch;
    state = const PagedState(items: [], initialLoading: true);
    try {
      final page = await fetchPage();
      if (_disposed || epoch != _epoch) return; // stale
      state = PagedState(
        items: _dedupe(page.items),
        nextCursor: page.nextCursor,
      );
    } catch (e) {
      if (_disposed || epoch != _epoch) return;
      state = PagedState(
        items: const [],
        error: e is AppError ? e : const UnexpectedError(),
      );
    }
  }

  /// Next page. Guarded against duplicate concurrent loads and against
  /// duplicate items across pages (M1C).
  Future<void> loadMore() async {
    if (_disposed) return;
    final current = state;
    if (current.initialLoading || current.loadingMore) return;
    final cursor = current.nextCursor;
    if (cursor == null) return;
    final epoch = _epoch;
    state = current.copyWith(loadingMore: true, loadMoreError: () => null);
    try {
      final page = await fetchPage(cursor: cursor);
      if (_disposed || epoch != _epoch) return; // stale
      final latest = state;
      state = latest.copyWith(
        items: _dedupe([...latest.items, ...page.items]),
        nextCursor: () => page.nextCursor,
        loadingMore: false,
      );
    } catch (e) {
      if (_disposed || epoch != _epoch) return;
      state = state.copyWith(
        loadingMore: false,
        loadMoreError: () => e is AppError ? e : const UnexpectedError(),
      );
    }
  }
}

class CategoriesNotifier extends PagedNotifier<Category> {
  CategoriesNotifier(this.tenantCode);

  final String tenantCode;

  @override
  String idOf(Category item) => item.id;

  @override
  Future<CatalogPage<Category>> fetchPage({String? cursor}) {
    return ref
        .read(catalogRepositoryProvider)
        .listCategories(tenantCode, limit: catalogPageSize, cursor: cursor);
  }
}

final categoriesProvider = NotifierProvider.autoDispose
    .family<CategoriesNotifier, PagedState<Category>, String>(
      CategoriesNotifier.new,
    );

/// Family key for products: tenant + active filter (category and/or query).
class ProductsArgs {
  const ProductsArgs({
    required this.tenantCode,
    this.filter = const ProductsFilter(),
  });

  final String tenantCode;
  final ProductsFilter filter;

  @override
  bool operator ==(Object other) =>
      other is ProductsArgs &&
      other.tenantCode == tenantCode &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(tenantCode, filter);
}

class ProductsNotifier extends PagedNotifier<Product> {
  ProductsNotifier(this.args);

  final ProductsArgs args;

  @override
  String idOf(Product item) => item.id;

  @override
  Future<CatalogPage<Product>> fetchPage({String? cursor}) {
    return ref
        .read(catalogRepositoryProvider)
        .listProducts(
          args.tenantCode,
          filter: args.filter,
          limit: catalogPageSize,
          cursor: cursor,
        );
  }
}

final productsProvider = NotifierProvider.autoDispose
    .family<ProductsNotifier, PagedState<Product>, ProductsArgs>(
      ProductsNotifier.new,
    );

/// Product details. Keyed by (tenant, id) so a tenant switch can never show
/// another tenant's product (M0C).
// retry returns null: no automatic retry loops anywhere (M0B/M1D). Passing
// null would fall through to Riverpod's default retry, so we opt out
// explicitly.
final productProvider = FutureProvider.autoDispose
    .family<Product, ({String tenantCode, String productId})>(
      retry: (retryCount, error) => null,
      (ref, args) {
        return ref
            .watch(catalogRepositoryProvider)
            .getProduct(args.tenantCode, args.productId);
      },
    );
