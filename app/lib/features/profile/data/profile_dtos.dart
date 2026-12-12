import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

/// Parses a `ProfileViewDto` body (`GET /me`, `PATCH /me`): a required email,
/// a nullable display name and one of the supported locales. Anything else is
/// [InvalidDataError] rather than a half-filled profile.
Profile parseProfileView(Map<String, dynamic> json) {
  final email = json['email'];
  final rawName = json['displayName'];
  final locale = ProfileLocale.tryParse(json['locale'] as String?);
  if (email is! String || email.isEmpty || locale == null) {
    throw const InvalidDataError();
  }
  if (rawName != null && rawName is! String) throw const InvalidDataError();
  return Profile(email: email, displayName: rawName as String?, locale: locale);
}
