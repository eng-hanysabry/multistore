import 'package:multistore_app/features/auth/domain/auth_models.dart';

/// Single-flight refresh coordinator (B7, mandatory).
///
/// When several requests see 401 at once, exactly ONE refresh operation runs;
/// every other caller awaits the same Future. The old refresh token is sent
/// at most once per rotation: after a success the stored pair is the new one
/// and late callers must compare access tokens instead of refreshing again
/// (handled by the interceptor). After a failure the in-flight slot clears,
/// but the old token is never reused automatically: callers see the failure,
/// the session is cleared by the failure handler, and recovery means login.
class RefreshCoordinator {
  RefreshCoordinator({
    required this.refreshCall,
    required this.onSuccess,
    required this.onFailure,
  });

  final Future<AuthTokens> Function(String refreshToken) refreshCall;
  final Future<void> Function(AuthTokens tokens) onSuccess;
  final Future<void> Function() onFailure;

  Future<bool>? _inFlight;

  /// True while a refresh is running (test visibility).
  bool get isRefreshing => _inFlight != null;

  /// Run or join the single refresh for [refreshToken]. Resolves true when a
  /// rotation was persisted, false when refresh failed (session cleared).
  Future<bool> refresh(String refreshToken) {
    final running = _inFlight;
    if (running != null) return running;
    final future = _run(refreshToken);
    _inFlight = future;
    return future;
  }

  Future<bool> _run(String refreshToken) async {
    try {
      final tokens = await refreshCall(refreshToken);
      // Persist the rotated pair BEFORE any original request is retried, so
      // a crash afterwards never mixes an old access token with a new
      // refresh token (B5 single-record write).
      await onSuccess(tokens);
      return true;
    } catch (_) {
      // Any failure (TOKEN_INVALID, reuse revocation, or a network cut where
      // rotation is ambiguous) ends the session: the old refresh token is
      // never sent again automatically (B7).
      await onFailure();
      return false;
    } finally {
      _inFlight = null;
    }
  }
}
