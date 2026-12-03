import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the merchant contact endpoints (IP-7 M6) over the
/// shared [ApiClient]. The tenant code is only ever a path segment.
class MerchantContactApi {
  MerchantContactApi(this._client);

  final ApiClient _client;

  String _path(String tenantCode) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/store/contact';

  /// BrandingController getContact. Null for an empty body.
  Future<Map<String, dynamic>?> get(String tenantCode) =>
      _client.getJsonOrNull(_path(tenantCode));

  /// BrandingController updateContact (full replacement).
  Future<Map<String, dynamic>> replace(
    String tenantCode,
    Map<String, dynamic> body,
  ) => _client.patchJson(_path(tenantCode), body);
}
