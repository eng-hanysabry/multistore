import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_branding/domain/branding_failure.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';
import 'package:multistore_app/core/error/app_error.dart';

void main() {
  group('name rule (1..200, no other rule)', () {
    test('empty rejected', () {
      expect(validateBrandingName(''), BrandingNameIssue.empty);
    });
    test('1 and 200 accepted, 201 rejected', () {
      expect(validateBrandingName('a'), isNull);
      expect(validateBrandingName('a' * 200), isNull);
      expect(validateBrandingName('a' * 201), BrandingNameIssue.tooLong);
    });
    test('whitespace-only and markup are not judged by the client', () {
      expect(validateBrandingName(' '), isNull);
      expect(validateBrandingName('<b>x</b>'), isNull);
    });
  });

  group('color rule (#RRGGBB, case-insensitive)', () {
    test('valid forms', () {
      for (final v in ['#000000', '#FFFFFF', '#1a73e8', '#1A73E8']) {
        expect(isHexColor(v), isTrue, reason: v);
      }
    });
    test('invalid forms', () {
      for (final v in [
        '',
        '000000',
        '#FFF',
        '#GGGGGG',
        '#1234567',
        '#12345',
        ' #123456',
        '#123456 ',
        'red',
        '#12345G',
      ]) {
        expect(isHexColor(v), isFalse, reason: v);
      }
    });
    test('primary is required, secondary optional', () {
      expect(validatePrimaryColor(''), BrandingColorIssue.empty);
      expect(validatePrimaryColor('#12'), BrandingColorIssue.badFormat);
      expect(validatePrimaryColor('#123456'), isNull);
      expect(validateSecondaryColor(''), isNull);
      expect(validateSecondaryColor('#12'), BrandingColorIssue.badFormat);
      expect(validateSecondaryColor('#ABCDEF'), isNull);
    });
    test('parseHexRgb', () {
      expect(parseHexRgb('#FF0080'), 0xFF0080);
      expect(parseHexRgb('nope'), isNull);
    });
  });

  group('contrast', () {
    test('black on white is 21:1, same color is 1:1', () {
      expect(contrastRatio(0x000000, 0xFFFFFF), closeTo(21, 0.01));
      expect(contrastRatio(0x777777, 0x777777), closeTo(1, 0.001));
    });
    test('known WCAG value: #777777 on white is about 4.48', () {
      expect(contrastRatio(0x777777, 0xFFFFFF), closeTo(4.48, 0.02));
    });
    test('very light colors are low contrast on white', () {
      expect(contrastRatio(0xFFFF99, 0xFFFFFF), lessThan(3));
    });
  });

  test('sameValues compares colors case-insensitively', () {
    const b = MerchantBranding(
      displayName: 'A',
      primaryColor: '#abcdef',
      secondaryColor: null,
    );
    expect(b.sameValues('A', '#ABCDEF', ''), isTrue);
    expect(b.sameValues('A', '#ABCDEF', '#000000'), isFalse);
    expect(b.sameValues('B', '#ABCDEF', null), isFalse);
  });

  group('failure mapping', () {
    test('kinds', () {
      expect(
        brandingFailureFrom(const ConnectionError()).kind,
        BrandingFailureKind.network,
      );
      expect(
        brandingFailureFrom(const TimeoutError()).kind,
        BrandingFailureKind.network,
      );
      expect(
        brandingFailureFrom(
          const RateLimitError(retryAfter: Duration(seconds: 3)),
        ).retryAfter,
        const Duration(seconds: 3),
      );
      expect(
        brandingFailureFrom(const InvalidDataError()).kind,
        BrandingFailureKind.invalidData,
      );
      expect(
        brandingFailureFrom(const UnexpectedError()).kind,
        BrandingFailureKind.unexpected,
      );
    });
    test('outcomeUnknown only for network/unexpected/invalidData', () {
      expect(
        const BrandingFailure(BrandingFailureKind.network).outcomeUnknown,
        isTrue,
      );
      expect(
        const BrandingFailure(BrandingFailureKind.validation).outcomeUnknown,
        isFalse,
      );
    });
  });
}
