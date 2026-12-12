import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/features/auth/data/auth_api.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

import '../../../helpers/fake_http_adapter.dart';

/// IP-8: the API assigns SUPER_ADMIN to a flagged account whatever mode the
/// client asked for. The client accepts that answer and still fails closed on
/// any other unexpected role.
void main() {
  late FakeHttpAdapter adapter;
  late AuthApi api;

  Map<String, Object> tokens(String role) => {
    'accessToken': 'access-1',
    'accessTokenExpiresIn': 900,
    'refreshToken': '12345678-1234-1234-1234-123456789012',
    'role': role,
  };

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = buildDio(const Environment(apiBaseUrl: 'https://api.test'));
    dio.httpClientAdapter = adapter;
    api = AuthApi(ApiClient(dio));
  });

  test('a CUSTOMER request answered with SUPER_ADMIN is accepted', () async {
    adapter.onPost('/auth/login', FakeResponse(200, tokens('SUPER_ADMIN')));
    final result = await api.login(
      email: 'admin@example.test',
      password: 'password123',
    );
    expect(result.role, AuthRole.superAdmin);
    expect(adapter.bodiesSeen.single, {
      'email': 'admin@example.test',
      'password': 'password123',
      'mode': 'CUSTOMER',
    });
  });

  test('a MERCHANT request answered with SUPER_ADMIN is accepted', () async {
    adapter.onPost('/auth/login', FakeResponse(200, tokens('SUPER_ADMIN')));
    final result = await api.login(
      email: 'admin@example.test',
      password: 'password123',
      mode: AuthRole.merchant,
    );
    expect(result.role, AuthRole.superAdmin);
  });

  test(
    'a CUSTOMER request answered with MERCHANT still fails closed',
    () async {
      adapter.onPost('/auth/login', FakeResponse(200, tokens('MERCHANT')));
      await expectLater(
        api.login(email: 'a@b.co', password: 'password123'),
        throwsA(isA<InvalidDataError>()),
      );
    },
  );

  test('an unknown role is rejected at parse time', () async {
    adapter.onPost('/auth/login', FakeResponse(200, tokens('ROOT')));
    await expectLater(
      api.login(email: 'a@b.co', password: 'password123'),
      throwsA(isA<InvalidDataError>()),
    );
  });
}
