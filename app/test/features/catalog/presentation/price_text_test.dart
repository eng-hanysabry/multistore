import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/price_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations_en.dart';
import 'package:multistore_app/l10n/generated/app_localizations_ar.dart';

void main() {
  final en = AppLocalizationsEn();
  final ar = AppLocalizationsAr();

  group('formatPrice (M1G)', () {
    test('en: symbol-first, grouped, scale preserved', () {
      expect(
        formatPrice(
          locale: 'en',
          amount: '1234567.890',
          currency: 'EGP',
          l10n: en,
        ),
        'E£1,234,567.890',
      );
    });

    test('ar: symbol-after, digits preserved', () {
      final out = formatPrice(
        locale: 'ar',
        amount: '123.450',
        currency: 'EGP',
        l10n: ar,
      );
      expect(out, startsWith('123.450 '));
      expect(out, contains('123.450'));
    });

    test('max NUMERIC(14,3) value loses nothing', () {
      expect(
        formatPrice(
          locale: 'en',
          amount: '99999999999.999',
          currency: 'USD',
          l10n: en,
        ),
        contains('99,999,999,999.999'),
      );
    });

    test('trailing zeros survive (no float conversion)', () {
      expect(
        formatPrice(locale: 'en', amount: '10.000', currency: 'EGP', l10n: en),
        'E£10.000',
      );
    });

    test('other currencies resolve their symbol', () {
      expect(
        formatPrice(locale: 'en', amount: '5.500', currency: 'USD', l10n: en),
        '\$5.500',
      );
    });

    test('null amount and null currency', () {
      expect(
        formatPrice(locale: 'en', amount: null, currency: 'EGP', l10n: en),
        en.priceUnavailable,
      );
      expect(
        formatPrice(locale: 'en', amount: '42.100', currency: null, l10n: en),
        '42.100',
      );
      expect(
        formatPrice(locale: 'en', amount: '42.100', currency: '', l10n: en),
        '42.100',
      );
    });

    test('invalid amount text shows the placeholder, never crashes', () {
      expect(
        formatPrice(locale: 'en', amount: 'abc', currency: 'EGP', l10n: en),
        en.priceUnavailable,
      );
      expect(
        formatPrice(locale: 'ar', amount: 'abc', currency: 'EGP', l10n: ar),
        ar.priceUnavailable,
      );
    });
  });
}
