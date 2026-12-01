import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the merchant category endpoints (IP-7 M2) over the
/// shared [ApiClient]. The tenant code is only ever a path segment.
class MerchantCategoriesApi {
  MerchantCategoriesApi(this._client);

  final ApiClient _client;

  static const _idempotencyHeader = 'Idempotency-Key';

  String _base(String tenantCode) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/categories';

  String _item(String tenantCode, String id) =>
      '${_base(tenantCode)}/${Uri.encodeComponent(id)}';

  /// Bare JSON array (CategoryRecord[]).
  Future<List<Object?>> list(String tenantCode) =>
      _client.getJsonList(_base(tenantCode));

  Future<Map<String, dynamic>> create(
    String tenantCode,
    String name,
    String idempotencyKey,
  ) => _client.postJson(
    _base(tenantCode),
    {'name': name},
    headers: {_idempotencyHeader: idempotencyKey},
  );

  Future<Map<String, dynamic>> rename(
    String tenantCode,
    String id,
    String name,
  ) => _client.patchJson(_item(tenantCode, id), {'name': name});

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
