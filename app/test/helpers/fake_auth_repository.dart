import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/domain/auth_repository.dart';

/// Scripted [AuthRepository] for M2 tests: records calls, replays queued
/// results, never touches the network.
class FakeAuthRepository implements AuthRepository {
  final calls = <String>[];
  final logoutTokens = <String>[];
  final loginModes = <AuthRole>[];
  AuthTokens? nextTokens;
  AppError? nextError;

  static const sampleTokens = AuthTokens(
    accessToken: 'access-1',
    accessTokenExpiresIn: 900,
    refreshToken: '12345678-1234-1234-1234-123456789012',
  );

  Future<AuthTokens> _tokens(String call) async {
    calls.add(call);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    return nextTokens ?? sampleTokens;
  }

  @override
  Future<AuthTokens> login({
    required String email,
    required String password,
    AuthRole mode = AuthRole.customer,
  }) {
    loginModes.add(mode);
    return _tokens('login');
  }

  @override
  Future<AuthTokens> verifyEmail({
    required String email,
    required String code,
  }) => _tokens('verifyEmail');

  @override
  Future<AuthTokens> refresh({required String refreshToken}) =>
      _tokens('refresh');

  @override
  Future<void> register({
    required String email,
    required String password,
  }) async => calls.add('register');

  @override
  Future<void> resendVerification({required String email}) async =>
      calls.add('resendVerification');

  @override
  Future<void> logout({required String refreshToken}) async {
    calls.add('logout');
    logoutTokens.add(refreshToken);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
  }

  @override
  Future<void> requestPasswordReset({required String email}) async =>
      calls.add('requestPasswordReset');

  @override
  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async => calls.add('confirmPasswordReset');
}
