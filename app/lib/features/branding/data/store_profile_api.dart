import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the public branding contract operation (M4). The path
/// is joined onto the configured API base URL (prefix included) by
/// [ApiClient]; the tenant code comes from the route, never from a body.
class StoreProfileApi {
  StoreProfileApi(this._client);

  final ApiClient _client;

  /// PublicBrandingController_getStoreProfile:
  /// GET /t/{tenantCode}/store-profile.
  Future<Map<String, dynamic>> getStoreProfile(String tenantCode) {
    return _client.getJson('/t/$tenantCode/store-profile');
  }
}
