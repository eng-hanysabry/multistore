import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for a Merchant access failure (IP-7 M1 §12). Every string
/// comes from the ARB files: no hardcoded text in Merchant UI.
String merchantErrorText(AppLocalizations l10n, Object error) {
  if (error is ConnectionError || error is TimeoutError) {
    return l10n.merchantErrorNetwork;
  }
  if (error is ApiError) {
    return error.isUnauthorized
        ? l10n.merchantErrorAuth
        : l10n.merchantErrorUnexpected;
  }
  if (error is InvalidDataError) return l10n.merchantErrorInvalid;
  return l10n.merchantErrorUnexpected;
}
