import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for a product failure. A known API code never falls back
/// to a generic message: IMAGE_REQUIRED, CATEGORY_NOT_PUBLISHED and
/// PRODUCT_HAS_MEDIA each have their own message. Every string comes from
/// the ARB files.
String productFailureText(AppLocalizations l10n, ProductFailure failure) =>
    switch (failure.kind) {
      ProductFailureKind.validation => l10n.merchantProductErrorValidation,
      ProductFailureKind.invalidState => l10n.merchantProductErrorInvalidState,
      ProductFailureKind.notFound => l10n.merchantProductErrorNotFound,
      ProductFailureKind.categoryNotPublished =>
        l10n.merchantProductErrorCategoryNotPublished,
      ProductFailureKind.imageRequired =>
        l10n.merchantProductErrorImageRequired,
      ProductFailureKind.productHasMedia => l10n.merchantProductErrorHasMedia,
      ProductFailureKind.idempotencyConflict =>
        l10n.merchantProductErrorIdempotencyConflict,
      ProductFailureKind.accessRevoked => l10n.merchantAccessRevokedMessage,
      ProductFailureKind.network => l10n.merchantProductErrorNetwork,
      ProductFailureKind.rateLimited => l10n.merchantProductErrorRateLimited,
      ProductFailureKind.unauthorized => l10n.merchantProductErrorUnauthorized,
      ProductFailureKind.invalidData => l10n.merchantProductErrorInvalid,
      ProductFailureKind.unexpected => l10n.merchantProductErrorUnexpected,
    };

String productIssueText(AppLocalizations l10n, ProductIssue issue) =>
    switch (issue) {
      ProductIssue.nameEmpty => l10n.merchantProductNameEmpty,
      ProductIssue.nameTooLong => l10n.merchantProductNameTooLong(
        productNameMaxLength,
      ),
      ProductIssue.descriptionTooLong => l10n.merchantProductDescriptionTooLong(
        productDescriptionMaxLength,
      ),
      ProductIssue.categoryInvalid => l10n.merchantProductCategoryInvalid,
      ProductIssue.priceInvalid => l10n.merchantProductPriceInvalid,
      ProductIssue.priceNegative => l10n.merchantProductPriceNegative,
      ProductIssue.priceTooManyDecimals =>
        l10n.merchantProductPriceTooManyDecimals,
      ProductIssue.priceTooLarge => l10n.merchantProductPriceTooLarge,
      ProductIssue.priceNeedsCurrency => l10n.merchantProductPriceNeedsCurrency,
      ProductIssue.currencyNeedsPrice => l10n.merchantProductCurrencyNeedsPrice,
      ProductIssue.currencyInvalid => l10n.merchantProductCurrencyInvalid,
      ProductIssue.cannotClear => l10n.merchantProductCannotClear,
    };

String productStatusText(AppLocalizations l10n, ProductStatus status) =>
    status == ProductStatus.published
    ? l10n.merchantProductStatusPublished
    : l10n.merchantProductStatusDraft;

/// Wraps user-provided text in Unicode first-strong isolates so a name in one
/// script cannot reorder the surrounding text of the other direction.
String isolateBidi(String text) => '\u2068$text\u2069';

String formatProductDate(DateTime value) {
  final d = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}
