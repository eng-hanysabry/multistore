import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

import '../fixtures/catalog_fixtures.dart';

/// In-memory [CatalogRepository] for widget/notifier tests. Records calls and
/// can delay or fail responses deterministically. No network anywhere.
class FakeCatalogRepository implements CatalogRepository {
  FakeCatalogRepository({
    this.categoriesPages = const [],
    this.productsPages = const [],
    this.product,
    this.categoriesError,
    this.productsError,
    this.productError,
    this.delay = Duration.zero,
  });

  /// Pages served in call order; the last page repeats when exhausted.
  final List<CatalogPage<Category>> categoriesPages;
  final List<CatalogPage<Product>> productsPages;
  final Product? product;

  /// Mutable so a test can fail calls after a successful warm-up.
  AppError? categoriesError;
  AppError? productsError;
  AppError? productError;
  final Duration delay;

  final categoryCalls = <({String tenant, String? cursor})>[];
  final productCalls =
      <({String tenant, ProductsFilter filter, String? cursor})>[];
  final detailCalls = <({String tenant, String id})>[];

  static CatalogPage<Category> defaultCategories({String? nextCursor}) {
    final json = categoriesPageJson(nextCursor: nextCursor);
    return CatalogPage(
      items: [
        for (final item
            in (json['items']! as List).cast<Map<String, dynamic>>())
          Category(id: item['id']! as String, name: item['name']! as String),
      ],
      nextCursor: json['nextCursor'] as String?,
    );
  }

  static CatalogPage<Product> defaultProducts({
    int count = 2,
    String? nextCursor,
    String idPrefix = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa',
  }) {
    final json = productsPageJson(
      count: count,
      nextCursor: nextCursor,
      idPrefix: idPrefix,
    );
    return CatalogPage(
      items: [
        for (final item
            in (json['items']! as List).cast<Map<String, dynamic>>())
          _product(item),
      ],
      nextCursor: json['nextCursor'] as String?,
    );
  }

  static Product _product(Map<String, dynamic> json) => Product(
    id: json['id']! as String,
    name: json['name']! as String,
    description: json['description'] as String?,
    priceAmount: json['priceAmount'] as String?,
    priceCurrency: json['priceCurrency'] as String?,
    categoryId: json['categoryId'] as String?,
    publishedAt: json['publishedAt'] as String?,
    imageUrl: json['imageUrl'] as String?,
  );

  Future<void> _wait() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
  }

  @override
  Future<CatalogPage<Category>> listCategories(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) async {
    categoryCalls.add((tenant: tenantCode, cursor: cursor));
    await _wait();
    final error = categoriesError;
    if (error != null) throw error;
    if (categoriesPages.isEmpty) return defaultCategories();
    final index = categoryCalls.length - 1;
    return categoriesPages[index.clamp(0, categoriesPages.length - 1)];
  }

  @override
  Future<CatalogPage<Product>> listProducts(
    String tenantCode, {
    ProductsFilter filter = const ProductsFilter(),
    int? limit,
    String? cursor,
  }) async {
    productCalls.add((tenant: tenantCode, filter: filter, cursor: cursor));
    await _wait();
    final error = productsError;
    if (error != null) throw error;
    if (productsPages.isEmpty) return defaultProducts();
    final index = productCalls.length - 1;
    return productsPages[index.clamp(0, productsPages.length - 1)];
  }

  @override
  Future<Product> getProduct(String tenantCode, String productId) async {
    detailCalls.add((tenant: tenantCode, id: productId));
    await _wait();
    final error = productError;
    if (error != null) throw error;
    final found = product;
    if (found != null) return found;
    return _product(productJson());
  }
}
