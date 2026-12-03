import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_api.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_dtos.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_repository_impl.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';

Map<String, Object?> _json({
  Object? name = 'Acme',
  Object? primary = '#112233',
  Object? secondary,
  Object? logo,
}) => {
  'displayName': name,
  'primaryColor': primary,
  'secondaryColor': secondary,
  'logoMediaId': logo,
  'updatedAt': '2026-12-01T10:00:00.000Z',
};

void main() {
  group('DTO', () {
    test('parses the full shape', () {
      final b = merchantBrandingFromJson(
        _json(secondary: '#AABBCC', logo: 'm1'),
      );
      expect(b.displayName, 'Acme');
      expect(b.primaryColor, '#112233');
      expect(b.secondaryColor, '#AABBCC');
      expect(b.logoMediaId, 'm1');
      expect(b.updatedAt, isNotNull);
    });
    test('null secondary and logo are fine', () {
      final b = merchantBrandingFromJson(_json());
      expect(b.secondaryColor, isNull);
      expect(b.logoMediaId, isNull);
    });
    test('contract deviations are InvalidDataError', () {
      for (final j in [
        _json(name: 1),
        _json(name: null),
        _json(primary: 'blue'),
        _json(primary: null),
        _json(secondary: '#12'),
        _json(secondary: 5),
        _json(logo: 5),
      ]) {
        expect(
          () => merchantBrandingFromJson(j),
          throwsA(isA<InvalidDataError>()),
          reason: '$j',
        );
      }
    });
    test('PATCH body is the whole record with explicit nulls', () {
      expect(
        brandingUpdateBody(
          const BrandingInput(displayName: 'A', primaryColor: '#000000'),
          logoMediaId: 'm1',
        ),
        {
          'displayName': 'A',
          'primaryColor': '#000000',
          'secondaryColor': null,
          'logoMediaId': 'm1',
        },
      );
    });
  });

  group('repository over the real ApiClient', () {
    late FakeBrandingBackend backend;
    late MerchantBrandingRepositoryImpl repo;
    setUp(() {
      backend = FakeBrandingBackend();
      final adapter = FakeHttpAdapter()..handler = backend.handle;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = adapter;
      repo = MerchantBrandingRepositoryImpl(
        MerchantBrandingApi(ApiClient(dio)),
      );
    });

    test('GET with no record (empty body) is null', () async {
      expect(await repo.get('acme'), isNull);
    });
    test('GET with a record', () async {
      backend.setRecord();
      expect((await repo.get('acme'))!.displayName, 'Acme');
    });
    test('the tenant code is only a path segment', () async {
      backend.setRecord();
      await repo.get('acme');
      expect(backend.seen.single.path, '/t/acme/merchant/branding');
    });
    test('PATCH keeps the logo that was read', () async {
      backend.setRecord(logo: 'm1');
      final saved = await repo.update(
        'acme',
        const BrandingInput(displayName: 'New', primaryColor: '#000000'),
        logoMediaId: 'm1',
      );
      expect(saved.logoMediaId, 'm1');
      expect(saved.secondaryColor, isNull);
      expect(backend.record!['logoMediaId'], 'm1');
    });
    test('backend 400 surfaces as an ApiError', () async {
      expect(
        () => repo.update(
          'acme',
          const BrandingInput(displayName: '', primaryColor: '#000000'),
        ),
        throwsA(isA<ApiError>()),
      );
    });
  });
}
