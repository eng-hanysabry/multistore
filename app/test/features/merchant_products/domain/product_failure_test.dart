import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';

ApiError _api(int status, [String? code]) =>
    ApiError(status: status, code: code ?? '', message: 'm', requestId: 'r');

void main() {
  test('every API code has its own kind', () {
    final cases = {
      'VALIDATION': ProductFailureKind.validation,
      'INVALID_STATE': ProductFailureKind.invalidState,
      'NOT_FOUND': ProductFailureKind.notFound,
      'CATEGORY_NOT_PUBLISHED': ProductFailureKind.categoryNotPublished,
      'IMAGE_REQUIRED': ProductFailureKind.imageRequired,
      'PRODUCT_HAS_MEDIA': ProductFailureKind.productHasMedia,
      'IDEMPOTENCY_CONFLICT': ProductFailureKind.idempotencyConflict,
    };
    for (final e in cases.entries) {
      expect(productFailureFrom(_api(409, e.key)).kind, e.value, reason: e.key);
    }
  });
  test('envelope-less 400 and 404 map by status', () {
    expect(productFailureFrom(_api(400)).kind, ProductFailureKind.validation);
    expect(productFailureFrom(_api(404)).kind, ProductFailureKind.notFound);
    expect(productFailureFrom(_api(500)).kind, ProductFailureKind.unexpected);
    expect(
      productFailureFrom(_api(409, 'WHO_KNOWS')).kind,
      ProductFailureKind.unexpected,
    );
  });
  test('transport errors', () {
    expect(
      productFailureFrom(const ConnectionError()).kind,
      ProductFailureKind.network,
    );
    expect(
      productFailureFrom(const TimeoutError()).kind,
      ProductFailureKind.network,
    );
    expect(
      productFailureFrom(const RateLimitError(retryAfter: Duration(seconds: 3)))
          .retryAfter,
      const Duration(seconds: 3),
    );
    expect(
      productFailureFrom(const InvalidDataError()).kind,
      ProductFailureKind.invalidData,
    );
    expect(
      productFailureFrom(const UnexpectedError()).kind,
      ProductFailureKind.unexpected,
    );
  });
  test('retry flags follow the M2 policy', () {
    expect(
      const ProductFailure(ProductFailureKind.network).outcomeUnknown,
      isTrue,
    );
    expect(
      const ProductFailure(ProductFailureKind.rateLimited).definitive,
      isFalse,
    );
    expect(
      const ProductFailure(ProductFailureKind.imageRequired).definitive,
      isTrue,
    );
    expect(
      const ProductFailure(ProductFailureKind.invalidState).needsReload,
      isTrue,
    );
    expect(
      const ProductFailure(ProductFailureKind.imageRequired).needsReload,
      isFalse,
    );
  });
  test('lifecycle gates: backend stays the authority', () {
    const draft = MerchantProduct(
      id: 'a',
      name: 'n',
      status: ProductStatus.draft,
    );
    const pub = MerchantProduct(
      id: 'a',
      name: 'n',
      status: ProductStatus.published,
    );
    expect(
      [draft.canEdit, draft.canDelete, draft.canPublish, draft.canUnpublish],
      [true, true, true, false],
    );
    expect(
      [pub.canEdit, pub.canDelete, pub.canPublish, pub.canUnpublish],
      [false, false, false, true],
    );
    expect(ProductStatus.fromWire('ARCHIVED'), isNull);
  });

  test('toString names the kind', () {
    expect(
      const ProductFailure(ProductFailureKind.network).toString(),
      contains('network'),
    );
  });
}
