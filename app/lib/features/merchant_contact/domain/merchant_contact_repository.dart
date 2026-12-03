import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';

/// Tenant-bound contact operations (IP-7 M6). The tenant code comes from the
/// route (path only); identity comes from the session token.
abstract class MerchantContactRepository {
  /// GET /t/{tenantCode}/merchant/store/contact. An empty contact when the
  /// backend answers `{}` (or an empty body).
  Future<MerchantContact> get(String tenantCode);

  /// PATCH /t/{tenantCode}/merchant/store/contact with the FULL final state:
  /// every channel in [contact] is sent, every null channel is omitted (that
  /// is how the backend clears it). Never sends null or an empty string.
  Future<MerchantContact> replace(String tenantCode, MerchantContact contact);
}
