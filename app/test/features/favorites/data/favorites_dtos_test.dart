import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/favorites/data/favorites_dtos.dart';

void main() {
  const entry = {
    'productId': 'p1',
    'createdAt': '2026-01-01T00:00:00Z',
    'name': 'Tea',
    'description': 'Green',
    'priceAmount': '12.500',
    'priceCurrency': 'EGP',
  };

  test('parses a full page with nextCursor', () {
    final page = favoritesPageFromJson({
      'items': [entry],
      'nextCursor': 'abc',
    });
    expect(page.items, hasLength(1));
    expect(page.items.single.productId, 'p1');
    expect(page.items.single.priceAmount, '12.500');
    expect(page.nextCursor, 'abc');
  });

  test('parses an empty page with null nextCursor', () {
    final page = favoritesPageFromJson({
      'items': <dynamic>[],
      'nextCursor': null,
    });
    expect(page.items, isEmpty);
    expect(page.nextCursor, isNull);
  });

  test('optional product fields may be null', () {
    final item = favoriteEntryFromJson({
      'productId': 'p1',
      'createdAt': '2026-01-01T00:00:00Z',
      'name': 'Tea',
      'description': null,
      'priceAmount': null,
      'priceCurrency': null,
    });
    expect(item.description, isNull);
    expect(item.priceAmount, isNull);
  });

  test('rejects missing required fields and wrong shapes', () {
    expect(
      () => favoriteEntryFromJson({'productId': 'p1', 'name': 'x'}),
      throwsA(isA<InvalidDataError>()),
    );
    expect(
      () => favoritesPageFromJson({'nextCursor': null}),
      throwsA(isA<InvalidDataError>()),
    );
    expect(
      () => favoritesPageFromJson({
        'items': [<String, dynamic>{}],
        'nextCursor': 5,
      }),
      throwsA(isA<InvalidDataError>()),
    );
    expect(
      () => favoritesPageFromJson({
        'items': ['not-an-object'],
        'nextCursor': null,
      }),
      throwsA(isA<InvalidDataError>()),
    );
  });
}
