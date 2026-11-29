import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/features/auth/data/auth_api.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

import '../../../helpers/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late AuthApi api;

  const tokens = {
    'accessToken': 'access-1',
    'accessTokenExpiresIn': 900,
    'refreshToken': '12345678-1234-1234-1234-123456789012',
    'role': 'CUSTOMER',
  };

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = buildDio(const Environment(apiBaseUrl: 'https://api.test'));
    dio.httpClientAdapter = adapter;
    api = AuthApi(ApiClient(dio));
  });

  group('request shapes (contract B2)', () {
    test('register posts email+password only', () async {
      adapter.onPost(
        '/auth/register',
        const FakeResponse(201, {'message': 'm'}),
      );
      await api.register(email: 'a@b.co', password: 'password123');
      expect(adapter.bodiesSeen.single, {
        'email': 'a@b.co',
        'password': 'password123',
      });
    });

    test('verify-email posts email+6-digit code', () async {
      adapter.onPost('/auth/verify-email', const FakeResponse(200, tokens));
      final t = await api.verifyEmail(email: 'a@b.co', code: '123456');
      expect(adapter.bodiesSeen.single, {'email': 'a@b.co', 'code': '123456'});
      expect(t.accessToken, 'access-1');
      expect(t.accessTokenExpiresIn, 900);
      expect(t.refreshToken.length, 36);
    });

    test('refresh and logout post refreshToken', () async {
      adapter.onPost('/auth/refresh', const FakeResponse(200, tokens));
      adapter.onPost('/auth/logout', const FakeResponse(204, ''));
      await api.refresh(refreshToken: 'r' * 36);
      await api.logout(refreshToken: 'r' * 36);
      expect(adapter.bodiesSeen[0], {'refreshToken': 'r' * 36});
      expect(adapter.bodiesSeen[1], {'refreshToken': 'r' * 36});
    });

    test('reset request and confirm shapes', () async {
      adapter.onPost(
        '/auth/password/reset-request',
        const FakeResponse(200, {'message': 'm'}),
      );
      adapter.onPost(
        '/auth/password/reset-confirm',
        const FakeResponse(204, ''),
      );
      await api.requestPasswordReset(email: 'a@b.co');
      await api.confirmPasswordReset(
        email: 'a@b.co',
        code: '123456',
        newPassword: 'password123',
      );
      expect(adapter.bodiesSeen[0], {'email': 'a@b.co'});
      expect(adapter.bodiesSeen[1], {
        'email': 'a@b.co',
        'code': '123456',
        'newPassword': 'password123',
      });
    });
  });

  group('response and error mapping', () {
    test('malformed token body is InvalidDataError, never a session', () {
      adapter.onPost(
        '/auth/login',
        const FakeResponse(200, {'accessToken': 'only'}),
      );
      expect(
        () => api.login(email: 'a@b.co', password: 'x'),
        throwsA(isA<InvalidDataError>()),
      );
    });

    test('401 INVALID_CREDENTIALS maps to ApiError with the code', () {
      adapter.onPost(
        '/auth/login',
        const FakeResponse(401, {
          'code': 'INVALID_CREDENTIALS',
          'message': 'Invalid email or password.',
          'requestId': 'r1',
        }),
      );
      expect(
        () => api.login(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<ApiError>()
              .having((e) => e.status, 'status', 401)
              .having((e) => e.code, 'code', 'INVALID_CREDENTIALS'),
        ),
      );
    });

    test('403 EMAIL_NOT_VERIFIED keeps its code', () {
      adapter.onPost(
        '/auth/login',
        const FakeResponse(403, {
          'code': 'EMAIL_NOT_VERIFIED',
          'message': 'Verify your email before signing in.',
        }),
      );
      expect(
        () => api.login(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'EMAIL_NOT_VERIFIED'),
        ),
      );
    });

    test('429 RESEND_COOLDOWN with Retry-After parses the wait', () {
      adapter.onPost(
        '/auth/resend-verification',
        const FakeResponse(
          429,
          {'code': 'RESEND_COOLDOWN', 'message': 'wait'},
          headers: {'retry-after': '60'},
        ),
      );
      expect(
        () => api.resendVerification(email: 'a@b.co'),
        throwsA(
          isA<RateLimitError>().having(
            (e) => e.retryAfter?.inSeconds,
            'retryAfter',
            60,
          ),
        ),
      );
    });

    test('AuthTokens.tryParse strictness', () {
      expect(AuthTokens.tryParse(tokens), isNotNull);
      expect(AuthTokens.tryParse({'accessToken': 'a'}), isNull);
      expect(
        AuthTokens.tryParse({
          'accessToken': 'a',
          'accessTokenExpiresIn': 900,
          'refreshToken': 'short',
        }),
        isNull,
      );
      expect(
        AuthTokens.tryParse({
          'accessToken': 'a',
          'accessTokenExpiresIn': '900',
          'refreshToken': '12345678-1234-1234-1234-123456789012',
        }),
        isNull,
      );
    });
  });
}
