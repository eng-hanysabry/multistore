import 'package:multistore_app/features/merchant_branding/domain/branding_failure.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for a branding failure. Every string comes from the ARB
/// files; a network failure stays apart from a rejected value.
String brandingFailureText(AppLocalizations l10n, BrandingFailure failure) =>
    switch (failure.kind) {
      BrandingFailureKind.validation => l10n.merchantBrandingErrorValidation,
      BrandingFailureKind.accessRevoked => l10n.merchantAccessRevokedMessage,
      BrandingFailureKind.network => l10n.merchantBrandingErrorNetwork,
      BrandingFailureKind.rateLimited => l10n.merchantBrandingErrorRateLimited,
      BrandingFailureKind.unauthorized =>
        l10n.merchantBrandingErrorUnauthorized,
      BrandingFailureKind.invalidData => l10n.merchantBrandingErrorInvalid,
      BrandingFailureKind.cancelled ||
      BrandingFailureKind.unexpected => l10n.merchantBrandingErrorUnexpected,
    };

String brandingNameIssueText(AppLocalizations l10n, BrandingNameIssue issue) =>
    switch (issue) {
      BrandingNameIssue.empty => l10n.merchantBrandingNameEmpty,
      BrandingNameIssue.tooLong => l10n.merchantBrandingNameTooLong(
        brandingNameMaxLength,
      ),
    };

String brandingColorIssueText(
  AppLocalizations l10n,
  BrandingColorIssue issue,
) => switch (issue) {
  BrandingColorIssue.empty => l10n.merchantBrandingColorEmpty,
  BrandingColorIssue.badFormat => l10n.merchantBrandingColorInvalid,
};
