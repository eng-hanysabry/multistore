/// Merchant tenant model (IP-7 M1). Field names come from the live contract
/// `MerchantTenantDto` (contracts/openapi.json): a bare array of
/// `{tenantCode, name, status}`. Nothing else is assumed: no tenant id, no
/// sales metrics, no invented fields.
library;

/// Membership status of a listed tenant. The contract enumerates exactly one
/// value (`ACTIVE`) because a store the caller cannot manage is never listed;
/// any other value is a contract violation, never a new state to guess.
enum MerchantTenantStatus {
  active('ACTIVE');

  const MerchantTenantStatus(this.wire);

  /// The value used by `MerchantTenantDto.status`.
  final String wire;

  /// Strict parse: only the documented value; anything else (including null)
  /// is invalid and must be rejected by the data layer.
  static MerchantTenantStatus? tryParse(Object? value) {
    for (final status in values) {
      if (status.wire == value) return status;
    }
    return null;
  }
}

/// One store the signed-in merchant may manage.
class MerchantTenant {
  const MerchantTenant({
    required this.tenantCode,
    required this.name,
    required this.status,
  });

  /// Store code used in `/t/{tenantCode}/...` URLs; also the `/m/:tenantCode`
  /// route segment. It is never authorization on its own: the list from the
  /// backend is.
  final String tenantCode;

  /// Display name from the backend.
  final String name;

  final MerchantTenantStatus status;

  /// Never logged with tokens; the code is a public store identifier.
  @override
  String toString() => 'MerchantTenant($tenantCode)';
}
