import 'package:multistore_app/features/merchant_categories/data/merchant_categories_api.dart';
import 'package:multistore_app/features/merchant_categories/data/merchant_category_dtos.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_categories_repository.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

class MerchantCategoriesRepositoryImpl implements MerchantCategoriesRepository {
  MerchantCategoriesRepositoryImpl(this._api);

  final MerchantCategoriesApi _api;

  @override
  Future<List<MerchantCategory>> list(String tenantCode) async =>
      merchantCategoriesFromJson(await _api.list(tenantCode));

  @override
  Future<MerchantCategory> create(
    String tenantCode,
    String name, {
    required String idempotencyKey,
  }) async => merchantCategoryFromJson(
    await _api.create(tenantCode, name, idempotencyKey),
  );

  @override
  Future<MerchantCategory> rename(
    String tenantCode,
    String id,
    String name,
  ) async => merchantCategoryFromJson(await _api.rename(tenantCode, id, name));

  @override
  Future<void> delete(String tenantCode, String id) =>
      _api.delete(tenantCode, id);

  @override
  Future<MerchantCategory> publish(
    String tenantCode,
    String id, {
    required String idempotencyKey,
  }) async => merchantCategoryFromJson(
    await _api.publish(tenantCode, id, idempotencyKey),
  );

  @override
  Future<MerchantCategory> unpublish(String tenantCode, String id) async =>
      merchantCategoryFromJson(await _api.unpublish(tenantCode, id));
}
