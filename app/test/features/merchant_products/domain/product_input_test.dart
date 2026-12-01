import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

const _cat = '00000001-0000-4000-8000-000000000000';

ProductFormInput _in({
  String name = 'Shoe',
  String description = '',
  String? category,
  String price = '',
  String currency = '',
}) => ProductFormInput(
  name: name,
  description: description,
  categoryId: category,
  price: price,
  currency: currency,
);

void main() {
  group('price amount parsing (text, never double)', () {
    test('accepts 1, 2 and 3 decimals and whole numbers', () {
      for (final raw in ['10', '10.5', '10.50', '10.125', '0', '0.001']) {
        final p = parsePriceAmount(raw);
        expect(p.issue, isNull, reason: raw);
        expect(p.amount!.text, raw, reason: 'the entered text is kept');
      }
    });
    test('numeric equality ignores trailing zeros without doubles', () {
      expect(parsePriceAmount('10.50').amount, parsePriceAmount('10.5').amount);
      expect(
        parsePriceAmount('10.500').amount,
        parsePriceAmount('10.5').amount,
      );
      expect(
        parsePriceAmount('10.51').amount,
        isNot(parsePriceAmount('10.5').amount),
      );
    });
    test('rejects four decimals, never rounds', () {
      expect(
        parsePriceAmount('10.1234').issue,
        ProductIssue.priceTooManyDecimals,
      );
      expect(
        parsePriceAmount('0.0005').issue,
        ProductIssue.priceTooManyDecimals,
      );
    });
    test('rejects negatives and non numeric text', () {
      expect(parsePriceAmount('-1').issue, ProductIssue.priceNegative);
      expect(parsePriceAmount('-0.5').issue, ProductIssue.priceNegative);
      for (final raw in ['', 'abc', '1,5', '1e3', '1.', '.5', '1 000', r'$5']) {
        expect(
          parsePriceAmount(raw).issue,
          ProductIssue.priceInvalid,
          reason: raw,
        );
      }
    });
    test('rejects amounts beyond numeric(14,3)', () {
      expect(parsePriceAmount('99999999999.999').issue, isNull);
      expect(
        parsePriceAmount('100000000000').issue,
        ProductIssue.priceTooLarge,
      );
    });
    test('Arabic-Indic digits and separator are normalized to ASCII', () {
      final p = parsePriceAmount('١٢٫٥٠');
      expect(p.amount!.text, '12.50');
    });
    test('JSON number keeps every accepted decimal', () {
      expect(
        jsonEncode({'v': parsePriceAmount('10').amount!.jsonNumber}),
        '{"v":10}',
      );
      expect(
        jsonEncode({'v': parsePriceAmount('10.5').amount!.jsonNumber}),
        '{"v":10.5}',
      );
      expect(
        jsonEncode({'v': parsePriceAmount('10.50').amount!.jsonNumber}),
        '{"v":10.5}',
      );
      expect(
        jsonEncode({'v': parsePriceAmount('10.125').amount!.jsonNumber}),
        '{"v":10.125}',
      );
      expect(
        jsonEncode({'v': parsePriceAmount('0.001').amount!.jsonNumber}),
        '{"v":0.001}',
      );
      expect(
        jsonEncode({
          'v': parsePriceAmount('99999999999.999').amount!.jsonNumber,
        }),
        '{"v":99999999999.999}',
      );
    });
  });

  group('currency shape', () {
    test('three uppercase letters only', () {
      expect(isCurrencyShape('EGP'), isTrue);
      expect(
        isCurrencyShape('XYZ'),
        isTrue,
        reason: 'shape only, not ISO membership',
      );
      for (final bad in ['eg', 'EGPP', 'E1P', '', 'egp']) {
        expect(isCurrencyShape(bad), isFalse, reason: bad);
      }
    });
  });

  group('shared validation (create and edit)', () {
    test('name required, trimmed, at most 200', () {
      expect(
        validateProductInput(_in(name: '  ')).issues[ProductField.name],
        ProductIssue.nameEmpty,
      );
      expect(
        validateProductInput(_in(name: 'x' * 201)).issues[ProductField.name],
        ProductIssue.nameTooLong,
      );
      final ok = validateProductInput(_in(name: '  ${'x' * 200}  '));
      expect(ok.ok, isTrue);
      expect(ok.draft!.name.length, 200);
    });
    test('description optional, at most 5000, empty becomes null', () {
      expect(validateProductInput(_in()).draft!.description, isNull);
      expect(
        validateProductInput(_in(description: 'y' * 5001))
            .issues[ProductField.description],
        ProductIssue.descriptionTooLong,
      );
      expect(validateProductInput(_in(description: 'y' * 5000)).ok, isTrue);
    });
    test('category must be a UUID when present', () {
      expect(validateProductInput(_in(category: _cat)).ok, isTrue);
      expect(
        validateProductInput(_in(category: 'cat-1'))
            .issues[ProductField.category],
        ProductIssue.categoryInvalid,
      );
    });
    test('price pair table', () {
      // null/null valid
      expect(validateProductInput(_in()).ok, isTrue);
      // value + valid currency valid
      final both = validateProductInput(_in(price: '10.5', currency: 'egp'));
      expect(both.ok, isTrue);
      expect(both.draft!.currency, 'EGP', reason: 'uppercased');
      // value + null invalid
      expect(
        validateProductInput(_in(price: '10')).issues[ProductField.currency],
        ProductIssue.priceNeedsCurrency,
      );
      // null + value invalid
      expect(
        validateProductInput(_in(currency: 'EGP')).issues[ProductField.price],
        ProductIssue.currencyNeedsPrice,
      );
      // negative + valid currency invalid
      expect(
        validateProductInput(_in(price: '-1', currency: 'EGP'))
            .issues[ProductField.price],
        ProductIssue.priceNegative,
      );
      // four decimals + valid currency invalid
      expect(
        validateProductInput(_in(price: '1.2345', currency: 'EGP'))
            .issues[ProductField.price],
        ProductIssue.priceTooManyDecimals,
      );
      // bad currency shape
      expect(
        validateProductInput(_in(price: '1', currency: 'EG'))
            .issues[ProductField.currency],
        ProductIssue.currencyInvalid,
      );
    });
    test(
      'create JSON: optional fields only when filled, price is a number',
      () {
        final min = validateProductInput(_in()).draft!;
        expect(min.toCreateJson(), {'name': 'Shoe'});
        final full = validateProductInput(
          _in(
            description: 'd',
            category: _cat,
            price: '10.125',
            currency: 'USD',
          ),
        ).draft!;
        final json = full.toCreateJson();
        expect(json['priceAmount'], isA<num>());
        expect(
          jsonEncode(json),
          contains('"priceAmount":10.125'),
          reason: 'unquoted JSON number',
        );
        expect(jsonEncode(json), contains('"priceCurrency":"USD"'));
      },
    );
  });

  group('PriceAmount value semantics', () {
    test('equality, hashCode and toString use the exact value', () {
      final a = parsePriceAmount('12.500').amount!;
      final b = parsePriceAmount('12.5').amount!;
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('PriceAmount('));
    });
    test('Persian digits parse to the same value', () {
      expect(parsePriceAmount('١۲.۵').amount, parsePriceAmount('12.5').amount);
    });
  });
}
