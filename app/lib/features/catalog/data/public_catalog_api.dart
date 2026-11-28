import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

/// Thin transport for the public catalog contract operations. Paths are
/// joined onto the configured API base URL (prefix included) by [ApiClient].
class PublicCatalogApi {
  PublicCatalogApi(this._client);

  final ApiClient _client;

  /// PublicCatalogController_listCategories: GET /t/{tenantCode}/categories.
  Future<Map<String, dynamic>> listCategories(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) {
    return _client.getJson(
      '/t/$tenantCode/categories',
      queryParameters: _query(limit: limit, cursor: cursor),
    );
  }

  /// PublicCatalogController_listProducts: GET /t/{tenantCode}/products
  /// with limit/cursor/q/categoryId (limit max 50, q maxLength 100 per
  /// contract; the server rejects anything else).
  Future<Map<String, dynamic>> listProducts(
    String tenantCode, {
    ProductsFilter filter = const ProductsFilter(),
    int? limit,
    String? cursor,
  }) {
    return _client.getJson(
      '/t/$tenantCode/products',
      queryParameters: _query(
        limit: limit,
        cursor: cursor,
        q: filter.q,
        categoryId: filter.categoryId,
      ),
    );
  }

  /// PublicCatalogController_getProduct: GET /t/{tenantCode}/products/{id}.
  Future<Map<String, dynamic>> getProduct(String tenantCode, String id) {
    return _client.getJson('/t/$tenantCode/products/$id');
  }

  Map<String, String> _query({
    int? limit,
    String? cursor,
    String? q,
    String? categoryId,
  }) {
    assert(limit == null || (limit >= 1 && limit <= 50));
    assert(q == null || q.length <= 100);
    return {
      if (limit != null) 'limit': '$limit',
      'cursor': ?cursor,
      'q': ?(q == null || q.isEmpty ? null : q),
      'categoryId': ?categoryId,
    };
  }
}
