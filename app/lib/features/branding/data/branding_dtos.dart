import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/branding/domain/branding_models.dart';

/// Contract-shaped parsing for the public store profile (M4). Structural
/// deviations (wrong types, missing required fields, unknown contact
/// channels) are an [InvalidDataError], never a guess. Color values are
/// validated leniently BY DESIGN: a missing or invalid `#RRGGBB` becomes
/// null so the theme falls back to the safe default instead of crashing.

final RegExp _hexColorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) throw const InvalidDataError();
  return value;
}

String? _validColor(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const InvalidDataError();
  if (value.isEmpty) return null;
  return _hexColorPattern.hasMatch(value) ? value : null;
}

const _contactKeys = {'phone', 'whatsapp', 'email'};

String? _contactValue(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String || value.isEmpty) throw const InvalidDataError();
  return value;
}

ContactDetails contactDetailsFromJson(Object? json) {
  if (json == null) return const ContactDetails();
  if (json is! Map<String, dynamic>) throw const InvalidDataError();
  for (final key in json.keys) {
    if (!_contactKeys.contains(key)) throw const InvalidDataError();
  }
  return ContactDetails(
    phone: _contactValue(json, 'phone'),
    whatsapp: _contactValue(json, 'whatsapp'),
    email: _contactValue(json, 'email'),
  );
}

StoreProfile storeProfileFromJson(Map<String, dynamic> json) {
  final rawLogoUrl = json['logoUrl'];
  if (rawLogoUrl != null && rawLogoUrl is! String) {
    throw const InvalidDataError();
  }
  final logoUrl = rawLogoUrl as String?;
  return StoreProfile(
    displayName: _requiredString(json, 'displayName'),
    primaryColor: _validColor(json['primaryColor']),
    secondaryColor: _validColor(json['secondaryColor']),
    logoUrl: logoUrl == null || logoUrl.isEmpty ? null : logoUrl,
    contactDetails: contactDetailsFromJson(json['contactDetails']),
  );
}
