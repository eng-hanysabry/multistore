import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_logo/data/store_logo_dto.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

void main() {
  Map<String, Object?> valid() => {
    'id': '66666666-6666-4666-8666-000000000001',
    'kind': 'STORE_LOGO',
    'status': 'ACTIVE',
    'contentType': 'image/webp',
    'byteSize': 1234,
    'widthPx': 512,
    'heightPx': 512,
    'createdAt': '2026-12-04T18:30:00.000Z',
    'logoUrl': '/t/acme/branding/logo',
  };

  group('storeLogoFromJson', () {
    test('parses a contract body', () {
      final logo = storeLogoFromJson(valid());
      expect(logo.id, '66666666-6666-4666-8666-000000000001');
      expect(logo.contentType, 'image/webp');
      expect(logo.byteSize, 1234);
      expect(logo.widthPx, 512);
      expect(logo.createdAt, isNotNull);
    });

    test('a wrong kind is refused (never shown as the logo)', () {
      expect(
        () => storeLogoFromJson({...valid(), 'kind': 'PRODUCT_IMAGE'}),
        throwsA(isA<InvalidDataError>()),
      );
    });

    test('a non-ACTIVE status is refused (no unconfirmed success)', () {
      expect(
        () => storeLogoFromJson({...valid(), 'status': 'UPLOADING'}),
        throwsA(isA<InvalidDataError>()),
      );
    });

    test('a missing id is refused', () {
      final body = valid()..remove('id');
      expect(() => storeLogoFromJson(body), throwsA(isA<InvalidDataError>()));
    });

    test('a non-map body is refused', () {
      expect(() => storeLogoFromJson('x'), throwsA(isA<InvalidDataError>()));
    });
  });

  group('BRANDING_REQUIRED failure mapping', () {
    test('maps the 409 code to its own kind', () {
      const error = ApiError(
        status: 409,
        code: 'BRANDING_REQUIRED',
        message: 'Required.',
      );
      final failure = mediaFailureFrom(error);
      expect(failure.kind, MediaFailureKind.brandingRequired);
      expect(failure.definitive, isTrue);
      expect(failure.outcomeUnknown, isFalse);
      expect(failure.fileRefused, isFalse);
    });
  });
}
