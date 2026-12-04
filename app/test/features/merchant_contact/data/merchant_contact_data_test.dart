import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_api.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_dtos.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_repository_impl.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';

import '../../../helpers/fake_contact_backend.dart';
import '../../../helpers/fake_http_adapter.dart';

void main() {
  group('DTO parsing', () {
    test('parses all three channels', () {
      final c = merchantContactFromJson({
        'phone': '+201098055971',
        'whatsapp': '201098055971',
        'email': 'a@b.co',
      });
      expect(c.phone, '+201098055971');
      expect(c.whatsapp, '201098055971');
      expect(c.email, 'a@b.co');
    });
    test('{} is an empty contact', () {
      expect(merchantContactFromJson({}).isEmpty, isTrue);
    });
    test('a partial object keeps the others null', () {
      final c = merchantContactFromJson({'email': 'a@b.co'});
      expect(c.phone, isNull);
      expect(c.whatsapp, isNull);
    });
    test('wrong type or unknown key is InvalidDataError', () {
      for (final j in <Map<String, dynamic>>[
        {'phone': 5},
        {'email': true},
        {'whatsapp': <String>[]},
        {'website': 'https://x.co'},
      ]) {
        expect(
          () => merchantContactFromJson(j),
          throwsA(isA<InvalidDataError>()),
          reason: '$j',
        );
      }
    });
  });

  group('request serialization (full replacement, omitted = cleared)', () {
    test('all kept: all three are sent', () {
      expect(
        merchantContactBody(
          const MerchantContact(
            phone: '0123456789',
            whatsapp: '0123456780',
            email: 'a@b.co',
          ),
        ),
        {'phone': '0123456789', 'whatsapp': '0123456780', 'email': 'a@b.co'},
      );
    });
    test('a cleared channel is omitted, never null or empty', () {
      final body = merchantContactBody(
        const MerchantContact(whatsapp: '0123456780', email: 'a@b.co'),
      );
      expect(body, {'whatsapp': '0123456780', 'email': 'a@b.co'});
      expect(body.containsKey('phone'), isFalse);
      expect(body.values.any((v) => v == null || v == ''), isFalse);
    });
    test('everything cleared is {}', () {
      expect(merchantContactBody(const MerchantContact()), <String, dynamic>{});
    });
  });

  group('repository over the real ApiClient', () {
    late FakeContactBackend backend;
    late MerchantContactRepositoryImpl repo;
    setUp(() {
      backend = FakeContactBackend();
      final adapter = FakeHttpAdapter()..handler = backend.handle;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = adapter;
      repo = MerchantContactRepositoryImpl(MerchantContactApi(ApiClient(dio)));
    });

    test('GET with nothing stored is an empty contact', () async {
      expect((await repo.get('acme')).isEmpty, isTrue);
    });
    test('GET with data; tenant code is only a path segment', () async {
      backend.setStored(phone: '0123456789');
      expect((await repo.get('acme')).phone, '0123456789');
      expect(backend.seen.single.path, '/t/acme/merchant/store/contact');
    });
    test('an empty body parses as an empty contact', () async {
      backend.failNext('GET', const FakeResponse(200, ''));
      expect((await repo.get('acme')).isEmpty, isTrue);
    });
    test('replace sends the final state and returns the stored one', () async {
      backend.setStored(phone: '0123456789', email: 'a@b.co');
      final saved = await repo.replace(
        'acme',
        const MerchantContact(email: 'a@b.co'),
      );
      expect(saved.phone, isNull);
      expect(backend.stored, {'email': 'a@b.co'});
      expect(backend.seen.last.body, {'email': 'a@b.co'});
    });
    test('backend 400 surfaces as an ApiError', () async {
      expect(
        () => repo.replace('acme', const MerchantContact(phone: '12')),
        throwsA(isA<ApiError>()),
      );
    });
  });
}
