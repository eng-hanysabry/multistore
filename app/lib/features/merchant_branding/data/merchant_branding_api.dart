import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the merchant branding endpoints (IP-7 M5) over the
/// shared [ApiClient]. The tenant code is only ever a path segment; no tenant
/// id, user id or tenant header is sent.
class MerchantBrandingApi {
  MerchantBrandingApi(this._client);

  final ApiClient _client;

  String _path(String tenantCode) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/branding';

  /// MerchantBrandingController_getBranding. Null when no branding exists.
  Future<Map<String, dynamic>?> get(String tenantCode) =>
      _client.getJsonOrNull(_path(tenantCode));

  /// MerchantBrandingController_updateBranding (full replace).
  Future<Map<String, dynamic>> update(
    String tenantCode,
    Map<String, dynamic> body,
  ) => _client.patchJson(_path(tenantCode), body);
}
