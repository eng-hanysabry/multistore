import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

/// Result of comparing the edited form with the stored product.
///
/// PATCH rule (IP-7 M3 4.6): send CHANGED fields only, never null. Whether
/// the backend clears a field on null is not proven by its tests (see the
/// M3 report), so emptying a field that had a value is reported as
/// [ProductIssue.cannotClear] and nothing is sent.
class ProductPatchPlan {
  const ProductPatchPlan(this.body, this.issues);

  /// Fields to send. Empty means nothing changed (no request is made).
  final Map<String, Object?> body;
  final Map<ProductField, ProductIssue> issues;

  bool get hasChanges => body.isNotEmpty;
  bool get ok => issues.isEmpty;
}

ProductPatchPlan planProductPatch(
  MerchantProduct current,
  ProductFormInput input,
) {
  final validation = validateProductInput(input);
  if (!validation.ok) return ProductPatchPlan(const {}, validation.issues);
  final draft = validation.draft!;
  final issues = <ProductField, ProductIssue>{};
  final body = <String, Object?>{};

  if (draft.name != current.name) body['name'] = draft.name;

  final oldDescription = current.description;
  if (draft.description != oldDescription) {
    if (draft.description == null) {
      if (oldDescription != null && oldDescription.isNotEmpty) {
        issues[ProductField.description] = ProductIssue.cannotClear;
      }
    } else {
      body['description'] = draft.description;
    }
  }

  if (draft.categoryId != current.categoryId) {
    if (draft.categoryId == null) {
      issues[ProductField.category] = ProductIssue.cannotClear;
    } else {
      body['categoryId'] = draft.categoryId;
    }
  }

  final oldAmountText = current.priceAmount;
  final oldAmount = oldAmountText == null
      ? null
      : parsePriceAmount(oldAmountText).amount;
  final hadPrice = oldAmountText != null || current.priceCurrency != null;
  if (draft.price == null) {
    if (hadPrice) issues[ProductField.price] = ProductIssue.cannotClear;
  } else if (draft.price != oldAmount ||
      draft.currency != current.priceCurrency) {
    // The pair always travels together.
    body['priceAmount'] = draft.price!.jsonNumber;
    body['priceCurrency'] = draft.currency;
  }

  if (issues.isNotEmpty) return ProductPatchPlan(const {}, issues);
  return ProductPatchPlan(body, const {});
}
