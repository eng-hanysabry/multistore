import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

/// Tenant-bound product operations (IP-7 M3). The tenant code is a path
/// segment only; identity comes from the session token. Implementations
/// throw typed AppErrors.
abstract class MerchantProductsRepository {
  /// GET /t/{tenantCode}/merchant/products (bare array, no pagination).
  Future<List<MerchantProduct>> list(String tenantCode);

  /// GET .../products/{id}.
  Future<MerchantProduct> get(String tenantCode, String id);

  /// POST .../products (201, DRAFT). Sends an Idempotency-Key.
  Future<MerchantProduct> create(
    String tenantCode,
    ProductDraft draft, {
    required String idempotencyKey,
  });

  /// PATCH .../products/{id} with CHANGED fields only (DRAFT only).
  Future<MerchantProduct> update(
    String tenantCode,
    String id,
    Map<String, Object?> changes,
  );

  /// DELETE .../products/{id} (204, DRAFT only, no media).
  Future<void> delete(String tenantCode, String id);

  /// POST .../products/{id}/publish. Sends an Idempotency-Key.
  Future<MerchantProduct> publish(
    String tenantCode,
    String id, {
    required String idempotencyKey,
  });

  /// POST .../products/{id}/unpublish. No Idempotency-Key.
  Future<MerchantProduct> unpublish(String tenantCode, String id);
}
