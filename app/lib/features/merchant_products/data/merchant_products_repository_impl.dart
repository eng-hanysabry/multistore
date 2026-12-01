import 'package:multistore_app/features/merchant_products/data/merchant_product_dtos.dart';
import 'package:multistore_app/features/merchant_products/data/merchant_products_api.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_products_repository.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

class MerchantProductsRepositoryImpl implements MerchantProductsRepository {
  MerchantProductsRepositoryImpl(this._api);

  final MerchantProductsApi _api;

  @override
  Future<List<MerchantProduct>> list(String tenantCode) async =>
      merchantProductsFromJson(await _api.list(tenantCode));

  @override
  Future<MerchantProduct> get(String tenantCode, String id) async =>
      merchantProductFromJson(await _api.get(tenantCode, id));

  @override
  Future<MerchantProduct> create(
    String tenantCode,
    ProductDraft draft, {
    required String idempotencyKey,
  }) async => merchantProductFromJson(
    await _api.create(tenantCode, draft, idempotencyKey),
  );

  @override
  Future<MerchantProduct> update(
    String tenantCode,
    String id,
    Map<String, Object?> changes,
  ) async =>
      merchantProductFromJson(await _api.update(tenantCode, id, changes));

  @override
  Future<void> delete(String tenantCode, String id) =>
      _api.delete(tenantCode, id);

  @override
  Future<MerchantProduct> publish(
    String tenantCode,
    String id, {
    required String idempotencyKey,
  }) async => merchantProductFromJson(
    await _api.publish(tenantCode, id, idempotencyKey),
  );

  @override
  Future<MerchantProduct> unpublish(String tenantCode, String id) async =>
      merchantProductFromJson(await _api.unpublish(tenantCode, id));
}
