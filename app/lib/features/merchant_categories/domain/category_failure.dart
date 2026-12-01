import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for a Merchant category operation.
enum CategoryFailureKind {
  /// 400 / VALIDATION: the request body was rejected.
  validation,

  /// 409 INVALID_STATE: the category is not in a state that allows this.
  invalidState,

  /// 409 CATEGORY_IN_USE: products still reference the category.
  categoryInUse,

  /// 409 CATEGORY_HAS_PUBLISHED_PRODUCTS: unpublish blocked by products.
  categoryHasPublishedProducts,

  /// 404 NOT_FOUND on one category.
  notFound,

  /// 409 IDEMPOTENCY_CONFLICT: the key was already used for another request.
  idempotencyConflict,

  /// The caller lost access to the store (403/404 confirmed by the shared
  /// tenant helper). Never shown as a network error.
  accessRevoked,

  /// No connection or timeout. The outcome of a write is unknown.
  network,

  /// 429.
  rateLimited,

  /// 401 that survived the shared refresh/logout path.
  unauthorized,

  /// The success body did not match the contract.
  invalidData,

  unexpected,
}

class CategoryFailure {
  const CategoryFailure(this.kind, {this.retryAfter});

  final CategoryFailureKind kind;
  final Duration? retryAfter;

  /// True when the server may or may not have applied the write: the caller
  /// must retry with the SAME idempotency key (or reload before retrying).
  bool get outcomeUnknown =>
      kind == CategoryFailureKind.network ||
      kind == CategoryFailureKind.unexpected ||
      kind == CategoryFailureKind.invalidData;

  /// True when the server answered definitively that the request did not
  /// change anything, so the idempotency key must not be reused.
  bool get definitive =>
      !outcomeUnknown && kind != CategoryFailureKind.rateLimited;

  /// True when the failure means the server state differs from what the
  /// screen showed, so the list must be reloaded.
  bool get needsReload =>
      kind == CategoryFailureKind.invalidState ||
      kind == CategoryFailureKind.categoryInUse ||
      kind == CategoryFailureKind.categoryHasPublishedProducts ||
      kind == CategoryFailureKind.notFound;

  @override
  String toString() => 'CategoryFailure($kind)';
}

/// Maps a transport/API [error] to a [CategoryFailure]. Access loss (403 and
/// the tenant-level 404) is decided by the caller through the shared tenant
/// helper BEFORE this runs; a 404 reaching here is a missing category.
CategoryFailure categoryFailureFrom(AppError error) {
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const CategoryFailure(CategoryFailureKind.network);
    case RateLimitError(:final retryAfter):
      return CategoryFailure(
        CategoryFailureKind.rateLimited,
        retryAfter: retryAfter,
      );
    case InvalidDataError():
      return const CategoryFailure(CategoryFailureKind.invalidData);
    case ApiError():
      if (error.isUnauthorized) {
        return const CategoryFailure(CategoryFailureKind.unauthorized);
      }
      switch (error.code) {
        case 'VALIDATION':
          return const CategoryFailure(CategoryFailureKind.validation);
        case 'INVALID_STATE':
          return const CategoryFailure(CategoryFailureKind.invalidState);
        case 'CATEGORY_IN_USE':
          return const CategoryFailure(CategoryFailureKind.categoryInUse);
        case 'CATEGORY_HAS_PUBLISHED_PRODUCTS':
          return const CategoryFailure(
            CategoryFailureKind.categoryHasPublishedProducts,
          );
        case 'NOT_FOUND':
          return const CategoryFailure(CategoryFailureKind.notFound);
        case 'IDEMPOTENCY_CONFLICT':
          return const CategoryFailure(CategoryFailureKind.idempotencyConflict);
      }
      // The global validation pipe answers 400 without the API envelope, so
      // the status alone is the signal.
      if (error.status == 400) {
        return const CategoryFailure(CategoryFailureKind.validation);
      }
      if (error.status == 404) {
        return const CategoryFailure(CategoryFailureKind.notFound);
      }
      return const CategoryFailure(CategoryFailureKind.unexpected);
    case UnexpectedError():
      return const CategoryFailure(CategoryFailureKind.unexpected);
  }
}
