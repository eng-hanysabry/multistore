/// Secure token storage abstraction (M0E, reshaped for M2 B5). The
/// access/refresh pair plus its expiry metadata is ONE logical session
/// record: a crash mid-rotation can never persist half a pair.
/// Implementations must never log token values.
library;

/// Thrown by [TokenStorage] operations; carries no sensitive data.
class TokenStorageError implements Exception {
  const TokenStorageError();

  @override
  String toString() => 'TokenStorageError';
}

/// One persisted session: both tokens plus `accessTokenExpiresIn`, kept for
/// session management per the M2 auto-login amendment.
class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.accessTokenExpiresIn,
    required this.refreshToken,
    this.role,
  });

  final String accessToken;
  final int accessTokenExpiresIn;
  final String refreshToken;

  /// Wire role (`CUSTOMER` / `MERCHANT`). Null only for legacy IP-6 records
  /// written before roles existed; those restore as Customer, never Merchant.
  final String? role;

  @override
  String toString() =>
      'StoredSession(role: $role, expiresIn: $accessTokenExpiresIn)';
}

abstract class TokenStorage {
  /// The stored session, or null when absent or unreadable-as-a-session.
  Future<StoredSession?> readSession();

  /// Atomically replaces the stored session record.
  Future<void> writeSession(StoredSession session);

  Future<void> clear();
}
