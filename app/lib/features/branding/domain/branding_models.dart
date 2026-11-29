/// Store branding domain models (M4). Pure Dart; no Flutter, no dio, no
/// presentation code, no platform storage (boundary rule domain-pure).
/// Shapes mirror the live public store-profile contract:
/// {displayName, primaryColor, secondaryColor|null, logoUrl|null,
/// contactDetails: {phone?, whatsapp?, email?}}.
library;

/// Published contact channels (J7). Absent or invalid channels are never
/// shown; the server never sends messages or calls on the user's behalf.
class ContactDetails {
  const ContactDetails({this.phone, this.whatsapp, this.email});

  final String? phone;
  final String? whatsapp;
  final String? email;

  bool get isEmpty => phone == null && whatsapp == null && email == null;
}

/// Public store profile. Colors are kept as validated `#RRGGBB` text (null
/// when missing or invalid) so a malformed value can never crash the theme;
/// the UI falls back to the default theme.
class StoreProfile {
  const StoreProfile({
    required this.displayName,
    this.primaryColor,
    this.secondaryColor,
    this.logoUrl,
    this.contactDetails = const ContactDetails(),
  });

  /// May be empty when the merchant published no display name; the UI then
  /// falls back to the neutral default store title.
  final String displayName;
  final String? primaryColor;
  final String? secondaryColor;

  /// Logo path/URL exactly as the API sent it; resolved against the API
  /// base URL only at render time (same rule as product images).
  final String? logoUrl;
  final ContactDetails contactDetails;
}

/// Public read port for store branding (M4). Runs under the route's tenant
/// code only; public endpoint, no token required.
abstract class BrandingRepository {
  /// PublicBrandingController_getStoreProfile:
  /// GET /t/{tenantCode}/store-profile. Returns null when the tenant has no
  /// published profile (server 404).
  Future<StoreProfile?> getStoreProfile(String tenantCode);
}
