import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

/// Thin HTTP layer for the auth endpoints (M2, B2). Paths, methods, field
/// names and status codes come from api/.../auth.controller.ts +
/// auth.dtos.ts + auth-service.ts. Bodies carry exactly the DTO fields;
/// nothing else is sent and no response field is invented.
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  Future<void> register({required String email, required String password}) =>
      _client.postJson('/auth/register', {
        'email': email,
        'password': password,
      });

  Future<AuthTokens> verifyEmail({
    required String email,
    required String code,
  }) async {
    final tokens = _tokens(
      await _client.postJson('/auth/verify-email', {
        'email': email,
        'code': code,
      }),
    );
    // Verification always yields a Customer session (IP-7 4.7).
    if (tokens.role != AuthRole.customer) throw const InvalidDataError();
    return tokens;
  }

  Future<void> resendVerification({required String email}) =>
      _client.postJson('/auth/resend-verification', {'email': email});

  Future<AuthTokens> login({
    required String email,
    required String password,
    AuthRole mode = AuthRole.customer,
  }) async {
    final tokens = _tokens(
      await _client.postJson('/auth/login', {
        'email': email,
        'password': password,
        'mode': mode.wire,
      }),
    );
    // The API-reported role is authoritative: a response whose role differs
    // from the requested mode fails closed (no silent role switch).
    if (tokens.role != mode) throw const InvalidDataError();
    return tokens;
  }

  Future<AuthTokens> refresh({required String refreshToken}) async => _tokens(
    await _client.postJson('/auth/refresh', {'refreshToken': refreshToken}),
  );

  Future<void> logout({required String refreshToken}) =>
      _client.postJson('/auth/logout', {'refreshToken': refreshToken});

  Future<void> requestPasswordReset({required String email}) =>
      _client.postJson('/auth/password/reset-request', {'email': email});

  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) => _client.postJson('/auth/password/reset-confirm', {
    'email': email,
    'code': code,
    'newPassword': newPassword,
  });

  AuthTokens _tokens(Map<String, dynamic> body) {
    final tokens = AuthTokens.tryParse(body);
    if (tokens == null) throw const InvalidDataError();
    return tokens;
  }
}
