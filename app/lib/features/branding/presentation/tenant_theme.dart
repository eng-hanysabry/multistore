import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/branding/branding.dart';

/// Parses a validated `#RRGGBB` string into a [Color]. Anything else
/// (null, empty, malformed) is null: a bad color never crashes the theme.
Color? parseBrandColor(String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'^#([0-9A-Fa-f]{6})$').firstMatch(raw);
  if (match == null) return null;
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}

/// Derives the tenant theme from the store profile (M4). With no profile,
/// no valid primary color, a 404 or a network failure the [base] (default)
/// theme is returned unchanged. ColorScheme.fromSeed keeps text/scheme
/// contrast readable for any seed; an invalid secondary color falls back to
/// the seeded scheme's secondary. Colors come only from the profile, never
/// from hardcoded values inside screens.
ThemeData tenantTheme(ThemeData base, StoreProfile? profile) {
  final primary = parseBrandColor(profile?.primaryColor);
  if (primary == null) return base;
  var scheme = ColorScheme.fromSeed(seedColor: primary);
  final secondary = parseBrandColor(profile?.secondaryColor);
  if (secondary != null) {
    scheme = scheme.copyWith(secondary: secondary);
  }
  return base.copyWith(colorScheme: scheme);
}
