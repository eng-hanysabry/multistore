import 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';

/// Merchant access operations (IP-7 M1). The tenant listing is the only
/// Merchant endpoint in this milestone; M2–M7 add tenant-bound operations on
/// top of the same repository shape.
abstract class MerchantAccessRepository {
  /// GET /me/merchant/tenants → the caller's ACTIVE stores, ordered by name.
  /// Identity comes from the JWT only: no userId, tenantId, tenant header,
  /// query parameter or body is ever sent.
  Future<List<MerchantTenant>> listTenants();
}
