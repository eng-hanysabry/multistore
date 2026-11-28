/// Public catalog domain models (pure Dart; no Flutter, no dio, no platform
/// storage — boundary rule domain-pure). Shapes mirror the public contract:
/// `Page<T> = {items, nextCursor}`, PublicCategory, PublicProduct.
library;

class Category {
  const Category({required this.id, required this.name});

  final String id;
  final String name;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    this.description,
    this.priceAmount,
    this.priceCurrency,
    this.categoryId,
    this.publishedAt,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String? description;

  /// Exact decimal text from numeric(14,3); never a double (M1G).
  final String? priceAmount;
  final String? priceCurrency;
  final String? categoryId;
  final String? publishedAt;

  /// D3 image path/URL exactly as the API sent it; resolved against the API
  /// base URL only at render time (M1F).
  final String? imageUrl;
}

class CatalogPage<T> {
  const CatalogPage({required this.items, this.nextCursor});

  final List<T> items;
  final String? nextCursor;
}

class ProductsFilter {
  const ProductsFilter({this.categoryId, this.q});

  final String? categoryId;
  final String? q;

  @override
  bool operator ==(Object other) =>
      other is ProductsFilter && other.categoryId == categoryId && other.q == q;

  @override
  int get hashCode => Object.hash(categoryId, q);
}

/// Public read port. All calls run under the route's tenant code (M0C).
abstract class CatalogRepository {
  Future<CatalogPage<Category>> listCategories(
    String tenantCode, {
    int? limit,
    String? cursor,
  });

  Future<CatalogPage<Product>> listProducts(
    String tenantCode, {
    ProductsFilter filter = const ProductsFilter(),
    int? limit,
    String? cursor,
  });

  Future<Product> getProduct(String tenantCode, String productId);
}
