import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/data/catalog_dtos.dart';

import '../../../fixtures/catalog_fixtures.dart';

void main() {
  group('pageFromJson', () {
    test('parses a category page with cursor', () {
      final page = pageFromJson(
        categoriesPageJson(count: 2, nextCursor: 'abc'),
        categoryFromJson,
      );
      expect(page.items, hasLength(2));
      expect(page.items.first.name, 'Category 0');
      expect(page.nextCursor, 'abc');
    });

    test('parses a product page; price stays decimal text', () {
      final page = pageFromJson(productsPageJson(), productFromJson);
      final product = page.items.first;
      expect(product.priceAmount, '123.450');
      expect(product.priceAmount, isA<String>());
      expect(product.imageUrl, startsWith('/t/store1/'));
      expect(page.nextCursor, isNull);
    });

    test('null optional fields stay null', () {
      final product = productFromJson(
        productJson(
          description: null,
          priceAmount: null,
          priceCurrency: null,
          imageUrl: null,
        ),
      );
      expect(product.description, isNull);
      expect(product.priceAmount, isNull);
      expect(product.imageUrl, isNull);
    });

    test('rejects non-list items, bad cursor and bad item shapes', () {
      expect(
        () => pageFromJson({
          'items': <String, Object?>{},
          'nextCursor': null,
        }, categoryFromJson),
        throwsA(isA<InvalidDataError>()),
      );
      expect(
        () => pageFromJson({
          'items': <Object?>[],
          'nextCursor': 42,
        }, categoryFromJson),
        throwsA(isA<InvalidDataError>()),
      );
      expect(
        () => pageFromJson({
          'items': ['nope'],
        }, categoryFromJson),
        throwsA(isA<InvalidDataError>()),
      );
    });

    test('missing or wrong-typed required fields throw InvalidDataError', () {
      expect(
        () => categoryFromJson({'name': 'x'}),
        throwsA(isA<InvalidDataError>()),
      );
      expect(
        () => categoryFromJson({'id': 1, 'name': 'x'}),
        throwsA(isA<InvalidDataError>()),
      );
      expect(
        () => productFromJson({'id': 'x'}),
        throwsA(isA<InvalidDataError>()),
      );
      // Wrong type in an optional field is still invalid data.
      final bad = productJson()..['priceAmount'] = 12.5;
      expect(() => productFromJson(bad), throwsA(isA<InvalidDataError>()));
    });
  });
}
