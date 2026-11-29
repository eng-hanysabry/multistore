import 'package:multistore_app/features/auth/data/auth_api.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/domain/auth_repository.dart';

/// [AuthRepository] over [AuthApi]. No extra mapping: the API layer already
/// throws typed AppErrors and strict-parsed models.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._api);

  final AuthApi _api;

  @override
  Future<void> register({required String email, required String password}) =>
      _api.register(email: email, password: password);

  @override
  Future<AuthTokens> verifyEmail({
    required String email,
    required String code,
  }) => _api.verifyEmail(email: email, code: code);

  @override
  Future<void> resendVerification({required String email}) =>
      _api.resendVerification(email: email);

  @override
  Future<AuthTokens> login({
    required String email,
    required String password,
    AuthRole mode = AuthRole.customer,
  }) => _api.login(email: email, password: password, mode: mode);

  @override
  Future<AuthTokens> refresh({required String refreshToken}) =>
      _api.refresh(refreshToken: refreshToken);

  @override
  Future<void> logout({required String refreshToken}) =>
      _api.logout(refreshToken: refreshToken);

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _api.requestPasswordReset(email: email);

  @override
  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) => _api.confirmPasswordReset(
    email: email,
    code: code,
    newPassword: newPassword,
  );
}
