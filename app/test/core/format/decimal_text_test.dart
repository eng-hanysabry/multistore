import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/format/decimal_text.dart';

void main() {
  group('DecimalText.tryParse', () {
    test('accepts plain decimal text up to 3 fraction digits', () {
      expect(DecimalText.tryParse('0'), isNotNull);
      expect(DecimalText.tryParse('123.450'), isNotNull);
      expect(DecimalText.tryParse('99999999999.999'), isNotNull);
      expect(DecimalText.tryParse(' 12.5 '), isNotNull);
    });

    test('rejects floats-in-disguise, exponents, and over-precision', () {
      expect(DecimalText.tryParse('1.2345'), isNull);
      expect(DecimalText.tryParse('1e3'), isNull);
      expect(DecimalText.tryParse('abc'), isNull);
      expect(DecimalText.tryParse(''), isNull);
      expect(DecimalText.tryParse('.5'), isNull);
      expect(DecimalText.tryParse('12.'), isNull);
      // numeric(14,3): 11 integer digits max.
      expect(DecimalText.tryParse('100000000000.000'), isNull);
    });

    test('negative values keep their sign', () {
      final parsed = DecimalText.tryParse('-42.070')!;
      expect(parsed.negative, isTrue);
      expect(
        parsed.format(groupSeparator: ',', decimalSeparator: '.'),
        '-42.070',
      );
    });
  });

  group('DecimalText.format', () {
    test('groups thousands without touching digits', () {
      expect(
        DecimalText.tryParse('1234567.890')!
            .format(groupSeparator: ',', decimalSeparator: '.'),
        '1,234,567.890',
      );
    });

    test('preserves trailing zeros (scale) exactly', () {
      expect(
        DecimalText.tryParse('123.450')!
            .format(groupSeparator: ',', decimalSeparator: '.'),
        '123.450',
      );
      expect(
        DecimalText.tryParse('10.000')!
            .format(groupSeparator: ' ', decimalSeparator: ','),
        '10,000',
      );
    });

    test('small values and no fraction', () {
      expect(
        DecimalText.tryParse('5')!
            .format(groupSeparator: ',', decimalSeparator: '.'),
        '5',
      );
      expect(
        DecimalText.tryParse('999')!
            .format(groupSeparator: ',', decimalSeparator: '.'),
        '999',
      );
      expect(
        DecimalText.tryParse('1000')!
            .format(groupSeparator: ',', decimalSeparator: '.'),
        '1,000',
      );
    });
  });
}
