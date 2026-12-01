import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

/// Tenant-bound category operations (IP-7 M2). Every method takes the tenant
/// code from the route (path only). Identity comes from the session token:
/// no user id, tenant id or tenant header is ever sent. Implementations throw
/// typed AppErrors.
abstract class MerchantCategoriesRepository {
  /// GET /t/{tenantCode}/merchant/categories: published and drafts.
  Future<List<MerchantCategory>> list(String tenantCode);

  /// POST .../categories (201, DRAFT). Requires an Idempotency-Key.
  Future<MerchantCategory> create(
    String tenantCode,
    String name, {
    required String idempotencyKey,
  });

  /// PATCH .../categories/{id}: name only.
  Future<MerchantCategory> rename(String tenantCode, String id, String name);

  /// DELETE .../categories/{id} (204, DRAFT only).
  Future<void> delete(String tenantCode, String id);

  /// POST .../categories/{id}/publish. Requires an Idempotency-Key.
  Future<MerchantCategory> publish(
    String tenantCode,
    String id, {
    required String idempotencyKey,
  });

  /// POST .../categories/{id}/unpublish. No Idempotency-Key in the contract.
  Future<MerchantCategory> unpublish(String tenantCode, String id);
}
