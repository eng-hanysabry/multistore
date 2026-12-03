/// Merchant store branding (IP-7 M5). Pure Dart: no Flutter, no dio.
///
/// Shapes and limits mirror the live backend contract
/// (`api/src/modules/branding`): GET/PATCH `/t/{tenantCode}/merchant/branding`
/// with `{displayName, primaryColor, secondaryColor|null, logoMediaId|null,
/// updatedAt}`. The display name is plain text of 1..200 characters and a
/// color is exactly `#RRGGBB`. The client adds no other rule and no default.
library;

import 'dart:math' as math;

/// Backend limit for the display name (`DISPLAY_NAME_MAX`).
const int brandingNameMaxLength = 200;

final RegExp _hexColor = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// True when [value] is exactly `#RRGGBB` (the backend rule).
bool isHexColor(String value) => _hexColor.hasMatch(value);

class MerchantBranding {
  const MerchantBranding({
    required this.displayName,
    required this.primaryColor,
    this.secondaryColor,
    this.logoMediaId,
    this.updatedAt,
  });

  final String displayName;
  final String primaryColor;
  final String? secondaryColor;

  /// Owned by the later logo milestone. M5 never edits it, but PATCH replaces
  /// the whole record, so it is sent back unchanged to keep an existing logo.
  final String? logoMediaId;
  final String? updatedAt;

  /// Same visible values (the form compares against this).
  bool sameValues(String name, String primary, String? secondary) =>
      displayName == name &&
      primaryColor.toLowerCase() == primary.toLowerCase() &&
      (secondaryColor?.toLowerCase() ?? '') == (secondary?.toLowerCase() ?? '');
}

/// What the merchant typed, before it is sent.
class BrandingInput {
  const BrandingInput({
    required this.displayName,
    required this.primaryColor,
    this.secondaryColor,
  });

  final String displayName;
  final String primaryColor;

  /// Null means "no secondary color".
  final String? secondaryColor;
}

enum BrandingNameIssue { empty, tooLong }

enum BrandingColorIssue { empty, badFormat }

/// Backend rule: 1..200 characters.
BrandingNameIssue? validateBrandingName(String value) {
  if (value.isEmpty) return BrandingNameIssue.empty;
  if (value.length > brandingNameMaxLength) return BrandingNameIssue.tooLong;
  return null;
}

/// The primary color is required and must be `#RRGGBB`.
BrandingColorIssue? validatePrimaryColor(String value) {
  if (value.isEmpty) return BrandingColorIssue.empty;
  return isHexColor(value) ? null : BrandingColorIssue.badFormat;
}

/// The secondary color is optional: empty means none; otherwise `#RRGGBB`.
BrandingColorIssue? validateSecondaryColor(String value) {
  if (value.isEmpty) return null;
  return isHexColor(value) ? null : BrandingColorIssue.badFormat;
}

/// WCAG relative luminance of `#RRGGBB` (informational only).
double relativeLuminance(int rgb) {
  double channel(int c) {
    final s = c / 255;
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = channel((rgb >> 16) & 0xFF);
  final g = channel((rgb >> 8) & 0xFF);
  final b = channel(rgb & 0xFF);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// WCAG contrast ratio between two `#RRGGBB` colors, 1..21.
double contrastRatio(int rgbA, int rgbB) {
  final a = relativeLuminance(rgbA);
  final b = relativeLuminance(rgbB);
  final hi = a > b ? a : b;
  final lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}

/// Parses a valid `#RRGGBB` into 0xRRGGBB, else null.
int? parseHexRgb(String value) =>
    isHexColor(value) ? int.parse(value.substring(1), radix: 16) : null;
