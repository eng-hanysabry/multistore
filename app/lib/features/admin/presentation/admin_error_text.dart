import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for an admin failure. Every string comes from the ARB
/// files, and none of them repeats a server message: the operator is told what
/// happened in the app's own words (spec 8.5: safe messages, no internal
/// server errors).
String adminFailureText(AppLocalizations l10n, AdminFailure failure) {
  return switch (failure.kind) {
    AdminFailureKind.unauthenticated => l10n.adminErrorUnauthenticated,
    AdminFailureKind.forbidden => l10n.adminErrorForbidden,
    AdminFailureKind.stepUpRequired => l10n.adminErrorStepUp,
    AdminFailureKind.notFound => l10n.adminErrorNotFound,
    AdminFailureKind.validation => l10n.adminErrorValidation,
    AdminFailureKind.conflict => l10n.adminErrorConflict,
    AdminFailureKind.invalidState => l10n.adminErrorInvalidState,
    AdminFailureKind.unavailable => l10n.adminErrorUnavailable,
    AdminFailureKind.network => l10n.adminErrorNetwork,
    AdminFailureKind.rateLimited => l10n.adminErrorRateLimited,
    AdminFailureKind.invalidData => l10n.adminErrorInvalidData,
    AdminFailureKind.unexpected => l10n.adminErrorUnexpected,
  };
}
