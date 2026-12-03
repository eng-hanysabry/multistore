import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';

/// Contract-shaped parsing for the merchant branding record. A deviation
/// (wrong type, missing name, a color that is not `#RRGGBB`) is an
/// [InvalidDataError], never a guess.
MerchantBranding merchantBrandingFromJson(Map<String, dynamic> json) {
  String? optionalString(String key) {
    final v = json[key];
    if (v == null) return null;
    if (v is! String) throw const InvalidDataError();
    return v;
  }

  final name = json['displayName'];
  final primary = json['primaryColor'];
  if (name is! String || primary is! String || !isHexColor(primary)) {
    throw const InvalidDataError();
  }
  final secondary = optionalString('secondaryColor');
  if (secondary != null && !isHexColor(secondary)) {
    throw const InvalidDataError();
  }
  return MerchantBranding(
    displayName: name,
    primaryColor: primary,
    secondaryColor: secondary,
    logoMediaId: optionalString('logoMediaId'),
    updatedAt: optionalString('updatedAt'),
  );
}

/// The PATCH body: the whole record. `secondaryColor` and `logoMediaId` are
/// always present (null clears), because the backend replaces the full
/// record and an omitted logo would be removed.
Map<String, dynamic> brandingUpdateBody(
  BrandingInput input, {
  String? logoMediaId,
}) => <String, dynamic>{
  'displayName': input.displayName,
  'primaryColor': input.primaryColor,
  'secondaryColor': input.secondaryColor,
  'logoMediaId': logoMediaId,
};
