import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/media_failure.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for an image failure. Every string comes from the ARB
/// files; a known API code never falls back to a generic message.
String mediaFailureText(
  AppLocalizations l10n,
  MediaFailure failure,
) => switch (failure.kind) {
  MediaFailureKind.validation => l10n.merchantMediaErrorValidation,
  MediaFailureKind.invalidImage => l10n.merchantMediaErrorInvalidImage,
  MediaFailureKind.unsupportedType => l10n.merchantMediaErrorUnsupportedType,
  MediaFailureKind.tooLarge => l10n.merchantMediaErrorTooLarge,
  MediaFailureKind.dimensionsTooLarge => l10n.merchantMediaErrorDimensions,
  MediaFailureKind.mediaOnPublished => l10n.merchantMediaErrorPublished,
  MediaFailureKind.brandingRequired => l10n.merchantMediaErrorBrandingRequired,
  MediaFailureKind.idempotencyConflict => l10n.merchantMediaErrorIdempotency,
  MediaFailureKind.storageFailure => l10n.merchantMediaErrorStorage,
  MediaFailureKind.notFound => l10n.merchantMediaErrorNotFound,
  MediaFailureKind.accessRevoked => l10n.merchantAccessRevokedMessage,
  MediaFailureKind.network => l10n.merchantMediaErrorNetwork,
  MediaFailureKind.rateLimited => l10n.merchantMediaErrorRateLimited,
  MediaFailureKind.unauthorized => l10n.merchantMediaErrorUnauthorized,
  MediaFailureKind.invalidData => l10n.merchantMediaErrorInvalid,
  MediaFailureKind.cancelled => l10n.merchantMediaErrorCancelled,
  MediaFailureKind.unexpected => l10n.merchantMediaErrorUnexpected,
};

String mediaIssueText(AppLocalizations l10n, ImageIssue issue) =>
    switch (issue) {
      ImageIssue.empty => l10n.merchantMediaIssueEmpty,
      ImageIssue.tooLarge => l10n.merchantMediaIssueTooLarge,
      ImageIssue.unsupportedType => l10n.merchantMediaIssueUnsupported,
    };
