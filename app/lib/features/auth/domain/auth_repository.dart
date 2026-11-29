import 'package:multistore_app/features/auth/domain/auth_models.dart';

/// Auth operations against the API contract (M2, B2). Every method throws an
/// AppError from core/error; auth-specific failures arrive as ApiError with
/// the documented codes (INVALID_CREDENTIALS, EMAIL_NOT_VERIFIED,
/// CODE_INVALID, CODE_EXPIRED, CODE_TOO_MANY_ATTEMPTS, RESEND_COOLDOWN,
/// DAILY_CODE_CAP, TOKEN_INVALID).
abstract class AuthRepository {
  /// POST /auth/register → 201 {message}. Generic by contract: unknown
  /// addresses look exactly like known ones.
  Future<void> register({required String email, required String password});

  /// POST /auth/verify-email → 200 AuthTokens. Per the owner's M2 directive
  /// the caller shows verification success and continues to the login flow;
  /// the returned tokens are NOT persisted by the app.
  Future<AuthTokens> verifyEmail({required String email, required String code});

  /// POST /auth/resend-verification → 200 {message} (generic).
  Future<void> resendVerification({required String email});

  /// POST /auth/login → 200 AuthTokens. [mode] is sent explicitly (Customer
  /// entry → CUSTOMER, Merchant entry → MERCHANT). The response role must
  /// equal [mode]; otherwise the call fails with InvalidDataError and no
  /// session may be created.
  Future<AuthTokens> login({
    required String email,
    required String password,
    AuthRole mode = AuthRole.customer,
  });

  /// POST /auth/refresh → 200 AuthTokens (rotation; reuse revokes the
  /// session server-side). Only the single-flight coordinator calls this.
  Future<AuthTokens> refresh({required String refreshToken});

  /// POST /auth/logout → 204, always succeeds by contract.
  Future<void> logout({required String refreshToken});

  /// POST /auth/password/reset-request → 200 {message} (generic).
  Future<void> requestPasswordReset({required String email});

  /// POST /auth/password/reset-confirm → 204.
  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  });
}
