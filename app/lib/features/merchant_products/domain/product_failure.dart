import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for a Merchant product operation.
enum ProductFailureKind {
  /// 400 / VALIDATION.
  validation,

  /// 409 INVALID_STATE: the product is not in a state that allows this.
  invalidState,

  /// 404 NOT_FOUND: the product (or the chosen category) does not exist.
  notFound,

  /// 409 CATEGORY_NOT_PUBLISHED: publish needs a PUBLISHED category.
  categoryNotPublished,

  /// 409 IMAGE_REQUIRED: publish needs one ACTIVE image (added in M4).
  imageRequired,

  /// 409 PRODUCT_HAS_MEDIA: delete is blocked by media.
  productHasMedia,

  /// 409 IDEMPOTENCY_CONFLICT.
  idempotencyConflict,

  /// Access to the store was lost (confirmed by the shared tenant helper).
  accessRevoked,

  /// No connection or timeout: the outcome of a write is unknown.
  network,

  /// 429.
  rateLimited,

  /// 401 that survived the shared refresh/logout path.
  unauthorized,

  /// The success body did not match the contract.
  invalidData,

  unexpected,
}

class ProductFailure {
  const ProductFailure(this.kind, {this.retryAfter});

  final ProductFailureKind kind;
  final Duration? retryAfter;

  /// The server may or may not have applied the write: retry with the SAME
  /// idempotency key (or reload first).
  bool get outcomeUnknown =>
      kind == ProductFailureKind.network ||
      kind == ProductFailureKind.unexpected ||
      kind == ProductFailureKind.invalidData;

  /// The server answered definitively: the idempotency key must not be reused.
  bool get definitive =>
      !outcomeUnknown && kind != ProductFailureKind.rateLimited;

  /// The server state differs from what the screen showed: reload.
  bool get needsReload =>
      kind == ProductFailureKind.invalidState ||
      kind == ProductFailureKind.notFound;

  @override
  String toString() => 'ProductFailure($kind)';
}

/// Maps a transport/API [error]. Tenant access loss (403, tenant-level 404)
/// is decided by the caller through the shared tenant helper BEFORE this
/// runs; a 404 reaching here is a missing product.
ProductFailure productFailureFrom(AppError error) {
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const ProductFailure(ProductFailureKind.network);
    case RateLimitError(:final retryAfter):
      return ProductFailure(
        ProductFailureKind.rateLimited,
        retryAfter: retryAfter,
      );
    case InvalidDataError():
      return const ProductFailure(ProductFailureKind.invalidData);
    case ApiError():
      if (error.isUnauthorized) {
        return const ProductFailure(ProductFailureKind.unauthorized);
      }
      switch (error.code) {
        case 'VALIDATION':
          return const ProductFailure(ProductFailureKind.validation);
        case 'INVALID_STATE':
          return const ProductFailure(ProductFailureKind.invalidState);
        case 'NOT_FOUND':
          return const ProductFailure(ProductFailureKind.notFound);
        case 'CATEGORY_NOT_PUBLISHED':
          return const ProductFailure(ProductFailureKind.categoryNotPublished);
        case 'IMAGE_REQUIRED':
          return const ProductFailure(ProductFailureKind.imageRequired);
        case 'PRODUCT_HAS_MEDIA':
          return const ProductFailure(ProductFailureKind.productHasMedia);
        case 'IDEMPOTENCY_CONFLICT':
          return const ProductFailure(ProductFailureKind.idempotencyConflict);
      }
      // The global validation pipe answers 400 without the API envelope.
      if (error.status == 400) {
        return const ProductFailure(ProductFailureKind.validation);
      }
      if (error.status == 404) {
        return const ProductFailure(ProductFailureKind.notFound);
      }
      return const ProductFailure(ProductFailureKind.unexpected);
    case UnexpectedError():
      return const ProductFailure(ProductFailureKind.unexpected);
  }
}
