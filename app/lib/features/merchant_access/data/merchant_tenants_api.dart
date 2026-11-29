import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for GET /me/merchant/tenants (IP-7 M1). The endpoint
/// answers a BARE JSON ARRAY (contract: 200 → array of MerchantTenantDto), so
/// it goes through [ApiClient.getJsonList]; the shared client and the shared
/// session are reused, never a second Dio or interceptor.
class MerchantTenantsApi {
  MerchantTenantsApi(this._client);

  final ApiClient _client;

  /// No query parameters, no body and no tenant header: the backend derives
  /// the merchant and its stores from the bearer token.
  Future<List<Object?>> listTenants() =>
      _client.getJsonList('/me/merchant/tenants');
}
