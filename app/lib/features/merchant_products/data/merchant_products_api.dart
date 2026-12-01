import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

/// Thin transport for the merchant product endpoints (IP-7 M3) over the
/// shared [ApiClient]. The tenant code is only ever a path segment.
class MerchantProductsApi {
  MerchantProductsApi(this._client);

  final ApiClient _client;

  static const _idempotencyHeader = 'Idempotency-Key';

  String _base(String tenantCode) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/products';

  String _item(String tenantCode, String id) =>
      '${_base(tenantCode)}/${Uri.encodeComponent(id)}';

  Future<List<Object?>> list(String tenantCode) =>
      _client.getJsonList(_base(tenantCode));

  Future<Map<String, dynamic>> get(String tenantCode, String id) =>
      _client.getJson(_item(tenantCode, id));

  Future<Map<String, dynamic>> create(
    String tenantCode,
    ProductDraft draft,
    String idempotencyKey,
  ) => _client.postJson(
    _base(tenantCode),
    draft.toCreateJson().cast<String, dynamic>(),
    headers: {_idempotencyHeader: idempotencyKey},
  );

  Future<Map<String, dynamic>> update(
    String tenantCode,
    String id,
    Map<String, Object?> changes,
  ) =>
      _client.patchJson(_item(tenantCode, id), changes.cast<String, dynamic>());

  Future<void> delete(String tenantCode, String id) =>
      _client.deleteNoContent(_item(tenantCode, id));

  Future<Map<String, dynamic>> publish(
    String tenantCode,
    String id,
    String idempotencyKey,
  ) => _client.postJson(
    '${_item(tenantCode, id)}/publish',
    const <String, dynamic>{},
    headers: {_idempotencyHeader: idempotencyKey},
  );

  Future<Map<String, dynamic>> unpublish(String tenantCode, String id) =>
      _client.postJson(
        '${_item(tenantCode, id)}/unpublish',
        const <String, dynamic>{},
      );
}
