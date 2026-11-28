/// Secure token storage abstraction (M0E). Exists so M2 auth can persist
/// access/refresh tokens safely; M0/M1 writes no tokens and runs no auth
/// logic. Implementations must never log token values.
library;

/// Thrown by [TokenStorage] operations; carries no sensitive data.
class TokenStorageError implements Exception {
  const TokenStorageError();

  @override
  String toString() => 'TokenStorageError';
}

abstract class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> writeTokens({
    required String accessToken,
    required String refreshToken,
  });
  Future<void> clear();
}
