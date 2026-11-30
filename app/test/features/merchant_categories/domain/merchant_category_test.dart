import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_categories/domain/idempotency_key.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

MerchantCategory _c(CategoryStatus s) =>
    MerchantCategory(id: 'a', name: 'n', status: s);

void main() {
  group('status', () {
    test('wire values', () {
      expect(CategoryStatus.fromWire('DRAFT'), CategoryStatus.draft);
      expect(CategoryStatus.fromWire('PUBLISHED'), CategoryStatus.published);
    });
    for (final bad in <Object?>['draft', 'ARCHIVED', '', null, 1]) {
      test('rejects $bad', () => expect(CategoryStatus.fromWire(bad), isNull));
    }
  });

  group('allowed actions by state', () {
    test('DRAFT: rename, publish, delete; not unpublish', () {
      final c = _c(CategoryStatus.draft);
      expect(c.isDraft, isTrue);
      expect(c.canRename, isTrue);
      expect(c.canPublish, isTrue);
      expect(c.canDelete, isTrue);
      expect(c.canUnpublish, isFalse);
    });
    test('PUBLISHED: rename, unpublish; not publish, not delete', () {
      final c = _c(CategoryStatus.published);
      expect(c.isPublished, isTrue);
      expect(c.canRename, isTrue);
      expect(c.canUnpublish, isTrue);
      expect(c.canPublish, isFalse);
      expect(c.canDelete, isFalse);
    });
  });

  group('name validation', () {
    test('empty and blank are rejected', () {
      expect(validateCategoryName(''), CategoryNameIssue.empty);
      expect(validateCategoryName('   \n'), CategoryNameIssue.empty);
    });
    test('1 and 120 characters are accepted, 121 is not', () {
      expect(validateCategoryName('a'), isNull);
      expect(validateCategoryName('a' * 120), isNull);
      expect(validateCategoryName('a' * 121), CategoryNameIssue.tooLong);
    });
    test('padding is trimmed before the length check', () {
      expect(validateCategoryName('  ${'a' * 120}  '), isNull);
    });
    test('Arabic and mixed names are accepted', () {
      expect(validateCategoryName('ملابس Men'), isNull);
    });
  });

  group('idempotency key', () {
    test('is a v4 UUID and unique', () {
      final re = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final keys = {for (var i = 0; i < 200; i++) newIdempotencyKey()};
      expect(keys, hasLength(200));
      expect(keys.every(re.hasMatch), isTrue);
    });
  });
}
