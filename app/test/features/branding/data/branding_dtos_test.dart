import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/branding/data/branding_dtos.dart';
import 'package:multistore_app/features/branding/data/branding_repository_impl.dart';
import 'package:multistore_app/features/branding/data/store_profile_api.dart';

import '../../../helpers/fake_http_adapter.dart';

void main() {
  test('parses the full live store-profile shape', () {
    final profile = storeProfileFromJson({
      'displayName': 'Tea Shop',
      'primaryColor': '#112233',
      'secondaryColor': '#aabbcc',
      'logoUrl': '/t/s1/branding/logo',
      'contactDetails': {
        'phone': '+201012345678',
        'whatsapp': '201012345678',
        'email': 'shop@example.com',
      },
    });
    expect(profile.displayName, 'Tea Shop');
    expect(profile.primaryColor, '#112233');
    expect(profile.secondaryColor, '#aabbcc');
    expect(profile.logoUrl, '/t/s1/branding/logo');
    expect(profile.contactDetails.phone, '+201012345678');
  });

  test('missing optional values become safe defaults', () {
    final profile = storeProfileFromJson({
      'displayName': '',
      'primaryColor': '',
      'secondaryColor': null,
      'logoUrl': null,
      'contactDetails': <String, dynamic>{},
    });
    expect(profile.displayName, '');
    expect(profile.primaryColor, isNull);
    expect(profile.secondaryColor, isNull);
    expect(profile.logoUrl, isNull);
    expect(profile.contactDetails.isEmpty, isTrue);
  });

  test('invalid color values never crash; they fall back to null', () {
    final profile = storeProfileFromJson({
      'displayName': 'X',
      'primaryColor': 'red',
      'secondaryColor': '#12345',
      'logoUrl': null,
      'contactDetails': <String, dynamic>{},
    });
    expect(profile.primaryColor, isNull);
    expect(profile.secondaryColor, isNull);
  });

  test('rejects structural violations', () {
    expect(
      () => storeProfileFromJson({'primaryColor': '#112233'}),
      throwsA(isA<InvalidDataError>()),
    );
    expect(
      () => storeProfileFromJson({
        'displayName': 'X',
        'primaryColor': '#112233',
        'contactDetails': {'fax': '123'},
      }),
      throwsA(isA<InvalidDataError>()),
    );
    expect(
      () => storeProfileFromJson({'displayName': 'X', 'primaryColor': 42}),
      throwsA(isA<InvalidDataError>()),
    );
  });

  group('repository over fake transport', () {
    late FakeHttpAdapter adapter;
    late BrandingRepositoryImpl repository;

    setUp(() {
      adapter = FakeHttpAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = adapter;
      repository = BrandingRepositoryImpl(StoreProfileApi(ApiClient(dio)));
    });

    test(
      '404 response means no published profile (null), not a failure',
      () async {
        adapter.onGet(
          '/t/s1/store-profile',
          const FakeResponse(404, {
            'code': 'NOT_FOUND',
            'message': 'Not found.',
          }),
        );
        expect(await repository.getStoreProfile('s1'), isNull);
      },
    );

    test('network failure surfaces as a typed error', () async {
      adapter.onGet('/t/s1/store-profile', const FakeResponse(500, {}));
      expect(
        () => repository.getStoreProfile('s1'),
        throwsA(isA<UnexpectedError>()),
      );
    });

    test('200 parses through', () async {
      adapter.onGet(
        '/t/s1/store-profile',
        const FakeResponse(200, {
          'displayName': 'Tea Shop',
          'primaryColor': '#112233',
          'secondaryColor': null,
          'logoUrl': '/t/s1/branding/logo',
          'contactDetails': <String, dynamic>{},
        }),
      );
      final profile = await repository.getStoreProfile('s1');
      expect(profile?.displayName, 'Tea Shop');
      expect(adapter.requests.single.path, '/t/s1/store-profile');
    });
  });
}
