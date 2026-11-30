import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';

ApiError _api(int status, String code) =>
    ApiError(status: status, code: code, message: 'm');

void main() {
  group('known API codes', () {
    final cases = <(ApiError, CategoryFailureKind)>[
      (_api(400, 'VALIDATION'), CategoryFailureKind.validation),
      (_api(409, 'INVALID_STATE'), CategoryFailureKind.invalidState),
      (_api(409, 'CATEGORY_IN_USE'), CategoryFailureKind.categoryInUse),
      (
        _api(409, 'CATEGORY_HAS_PUBLISHED_PRODUCTS'),
        CategoryFailureKind.categoryHasPublishedProducts,
      ),
      (_api(404, 'NOT_FOUND'), CategoryFailureKind.notFound),
      (
        _api(409, 'IDEMPOTENCY_CONFLICT'),
        CategoryFailureKind.idempotencyConflict,
      ),
    ];
    for (final (error, kind) in cases) {
      test('${error.code} -> $kind', () {
        expect(categoryFailureFrom(error).kind, kind);
      });
    }
    test('code wins over status', () {
      expect(
        categoryFailureFrom(_api(500, 'CATEGORY_IN_USE')).kind,
        CategoryFailureKind.categoryInUse,
      );
    });
  });

  group('envelope-less and transport failures', () {
    test('400 with the UNKNOWN code is validation (pipe error)', () {
      expect(
        categoryFailureFrom(_api(400, 'UNKNOWN')).kind,
        CategoryFailureKind.validation,
      );
    });
    test('404 with the UNKNOWN code is notFound', () {
      expect(
        categoryFailureFrom(_api(404, 'UNKNOWN')).kind,
        CategoryFailureKind.notFound,
      );
    });
    test('401 is unauthorized', () {
      expect(
        categoryFailureFrom(_api(401, 'UNAUTHENTICATED')).kind,
        CategoryFailureKind.unauthorized,
      );
    });
    test('unknown code and status is unexpected', () {
      expect(
        categoryFailureFrom(_api(409, 'SOMETHING_NEW')).kind,
        CategoryFailureKind.unexpected,
      );
    });
    test('connection and timeout are network, not business errors', () {
      expect(
        categoryFailureFrom(const ConnectionError()).kind,
        CategoryFailureKind.network,
      );
      expect(
        categoryFailureFrom(const TimeoutError()).kind,
        CategoryFailureKind.network,
      );
    });
    test('429 keeps retryAfter', () {
      final f = categoryFailureFrom(
        const RateLimitError(retryAfter: Duration(seconds: 7)),
      );
      expect(f.kind, CategoryFailureKind.rateLimited);
      expect(f.retryAfter, const Duration(seconds: 7));
    });
    test('invalid data and unexpected', () {
      expect(
        categoryFailureFrom(const InvalidDataError()).kind,
        CategoryFailureKind.invalidData,
      );
      expect(
        categoryFailureFrom(const UnexpectedError()).kind,
        CategoryFailureKind.unexpected,
      );
    });
  });

  group('retry and reload semantics', () {
    test('outcome unknown only for network, unexpected, invalid data', () {
      for (final k in CategoryFailureKind.values) {
        expect(
          CategoryFailure(k).outcomeUnknown,
          {
            CategoryFailureKind.network,
            CategoryFailureKind.unexpected,
            CategoryFailureKind.invalidData,
          }.contains(k),
          reason: '$k',
        );
      }
    });
    test('business failures are definitive and reload the list', () {
      for (final k in [
        CategoryFailureKind.invalidState,
        CategoryFailureKind.categoryInUse,
        CategoryFailureKind.categoryHasPublishedProducts,
        CategoryFailureKind.notFound,
      ]) {
        expect(CategoryFailure(k).definitive, isTrue);
        expect(CategoryFailure(k).needsReload, isTrue);
      }
    });
    test('validation does not reload; rate limit is not definitive', () {
      expect(
        const CategoryFailure(CategoryFailureKind.validation).needsReload,
        isFalse,
      );
      expect(
        const CategoryFailure(CategoryFailureKind.rateLimited).definitive,
        isFalse,
      );
    });
  });
}
