import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';

/// Tenant-bound branding operations (IP-7 M5). The tenant code comes from the
/// route (path only); identity comes from the session token. Implementations
/// throw typed AppErrors.
abstract class MerchantBrandingRepository {
  /// GET /t/{tenantCode}/merchant/branding. Null when the store has no
  /// branding yet (the backend answers an empty 200).
  Future<MerchantBranding?> get(String tenantCode);

  /// PATCH /t/{tenantCode}/merchant/branding: replaces the full record, so
  /// [logoMediaId] is sent back as read. A replay has the same effect.
  Future<MerchantBranding> update(
    String tenantCode,
    BrandingInput input, {
    String? logoMediaId,
  });
}
