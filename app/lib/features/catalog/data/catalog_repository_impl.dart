import 'package:multistore_app/features/catalog/data/catalog_dtos.dart';
import 'package:multistore_app/features/catalog/data/public_catalog_api.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

class CatalogRepositoryImpl implements CatalogRepository {
  CatalogRepositoryImpl(this._api);

  final PublicCatalogApi _api;

  @override
  Future<CatalogPage<Category>> listCategories(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) async {
    final json = await _api.listCategories(
      tenantCode,
      limit: limit,
      cursor: cursor,
    );
    return pageFromJson(json, categoryFromJson);
  }

  @override
  Future<CatalogPage<Product>> listProducts(
    String tenantCode, {
    ProductsFilter filter = const ProductsFilter(),
    int? limit,
    String? cursor,
  }) async {
    final json = await _api.listProducts(
      tenantCode,
      filter: filter,
      limit: limit,
      cursor: cursor,
    );
    return pageFromJson(json, productFromJson);
  }

  @override
  Future<Product> getProduct(String tenantCode, String productId) async {
    final json = await _api.getProduct(tenantCode, productId);
    return productFromJson(json);
  }
}
