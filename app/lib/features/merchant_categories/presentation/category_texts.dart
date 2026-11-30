import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for a category failure. A known API code never falls back
/// to a generic message, and a network failure is kept apart from business
/// rule failures. Every string comes from the ARB files.
String categoryFailureText(
  AppLocalizations l10n,
  CategoryFailure failure,
) => switch (failure.kind) {
  CategoryFailureKind.validation => l10n.merchantCategoryErrorValidation,
  CategoryFailureKind.invalidState => l10n.merchantCategoryErrorInvalidState,
  CategoryFailureKind.categoryInUse => l10n.merchantCategoryErrorInUse,
  CategoryFailureKind.categoryHasPublishedProducts =>
    l10n.merchantCategoryErrorHasPublishedProducts,
  CategoryFailureKind.notFound => l10n.merchantCategoryErrorNotFound,
  CategoryFailureKind.idempotencyConflict =>
    l10n.merchantCategoryErrorIdempotencyConflict,
  CategoryFailureKind.accessRevoked => l10n.merchantAccessRevokedMessage,
  CategoryFailureKind.network => l10n.merchantCategoryErrorNetwork,
  CategoryFailureKind.rateLimited => l10n.merchantCategoryErrorRateLimited,
  CategoryFailureKind.unauthorized => l10n.merchantCategoryErrorUnauthorized,
  CategoryFailureKind.invalidData => l10n.merchantCategoryErrorInvalid,
  CategoryFailureKind.unexpected => l10n.merchantCategoryErrorUnexpected,
};

String categoryNameIssueText(AppLocalizations l10n, CategoryNameIssue issue) =>
    switch (issue) {
      CategoryNameIssue.empty => l10n.merchantCategoryNameEmpty,
      CategoryNameIssue.tooLong => l10n.merchantCategoryNameTooLong(
        categoryNameMaxLength,
      ),
    };

/// Wraps user-provided text in Unicode first-strong isolates so a name in one
/// script cannot reorder the surrounding text of the other direction.
String isolateBidi(String text) => '\u2068$text\u2069';
