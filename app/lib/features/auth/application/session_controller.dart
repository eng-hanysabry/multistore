import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/domain/auth_repository.dart';

/// An in-memory customer session (M2). Tokens are never logged.
class AuthSession {
  const AuthSession({required this.tokens});

  final AuthTokens tokens;

  String get accessToken => tokens.accessToken;
  String get refreshToken => tokens.refreshToken;

  @override
  String toString() => 'AuthSession()';
}

/// Thrown when a verified/login token pair could not be persisted as one
/// logical record. [serverLogoutCompleted] reports whether the best-effort
/// server-side logout of the orphaned refresh token succeeded (it can fail
/// on a network cut; the 30-day server session expiry is the backstop).
class SessionPersistError implements Exception {
  const SessionPersistError({required this.serverLogoutCompleted});

  final bool serverLogoutCompleted;

  @override
  String toString() => 'SessionPersistError';
}

/// Session lifecycle states (B12).
enum SessionStatus {
  /// Startup restoration has not finished; the app behaves as guest for
  /// routing but never blocks guest browsing.
  restoring,

  /// No session: guest browsing.
  guest,

  /// A session is held in memory and secure storage.
  customer,
}

class SessionState {
  const SessionState._(this.status, this.session);

  const SessionState.restoring() : this._(SessionStatus.restoring, null);
  const SessionState.guest() : this._(SessionStatus.guest, null);
  const SessionState.customer(AuthSession session)
    : this._(SessionStatus.customer, session);

  final SessionStatus status;
  final AuthSession? session;

  bool get isCustomer => status == SessionStatus.customer;
}

/// Owns the session lifecycle (B5, B12, auto-login amendment): restore at
/// startup (no refresh at startup), persist after login / verify-email /
/// refresh rotation, clear on logout or final refresh failure. Dependencies
/// come from providers at call time so tests override them and the Dio
/// construction graph stays acyclic. Never logs tokens, codes or
/// Authorization headers.
class SessionController extends Notifier<SessionState> {
  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _auth => ref.read(authRepositoryProvider);

  @override
  SessionState build() {
    Future.microtask(_restore);
    return const SessionState.restoring();
  }

  /// Latest in-memory session for the Dio interceptor (sync read).
  AuthSession? get currentSession => state.session;

  Future<void> _restore() async {
    StoredSession? stored;
    try {
      stored = await _storage.readSession();
    } on TokenStorageError {
      stored = null; // Unreadable storage must not fake a session (B12).
    }
    if (!ref.mounted) return;
    if (stored == null) {
      state = const SessionState.guest();
      return;
    }
    // No refresh loop at startup: validity is discovered lazily on the first
    // authenticated request; a 401 then drives the single-flight refresh.
    state = SessionState.customer(
      AuthSession(
        tokens: AuthTokens(
          accessToken: stored.accessToken,
          accessTokenExpiresIn: stored.accessTokenExpiresIn,
          refreshToken: stored.refreshToken,
        ),
      ),
    );
  }

  /// Persist a token pair as ONE logical record and become Customer.
  ///
  /// If secure storage fails, the user is NOT authenticated: the orphaned
  /// refresh token gets one best-effort server logout (no automatic retry),
  /// the state stays guest, and a [SessionPersistError] reports whether that
  /// logout completed. No partial session can exist (B5 single-record).
  Future<void> adoptSession(AuthTokens tokens) async {
    try {
      await _storage.writeSession(
        StoredSession(
          accessToken: tokens.accessToken,
          accessTokenExpiresIn: tokens.accessTokenExpiresIn,
          refreshToken: tokens.refreshToken,
        ),
      );
    } on TokenStorageError {
      var logoutCompleted = false;
      try {
        await _auth.logout(refreshToken: tokens.refreshToken);
        logoutCompleted = true;
      } catch (_) {
        // Network failure: local state is still guest; the server-side
        // session expires on its own. Reported via the error flag.
      }
      if (ref.mounted) state = const SessionState.guest();
      throw SessionPersistError(serverLogoutCompleted: logoutCompleted);
    }
    if (!ref.mounted) return;
    state = SessionState.customer(AuthSession(tokens: tokens));
  }

  /// Persist a rotated pair after a successful single-flight refresh.
  Future<void> sessionRotated(AuthTokens tokens) async {
    await adoptSession(tokens);
  }

  /// Server-side logout, then local clear (B8). The local session is always
  /// cleared, even when the network call fails: the UI must never look
  /// signed-in when the user asked to leave. Network failure means the
  /// server-side revocation may not have happened (local logout only);
  /// the 30-day server-side session expiry is the backstop.
  Future<void> signOut() async {
    final session = state.session;
    if (session != null) {
      try {
        await _auth.logout(refreshToken: session.refreshToken);
      } catch (_) {
        // See doc comment: local logout proceeds; nothing sensitive to log.
      }
    }
    await _clearLocal();
  }

  /// Final refresh failure or reuse detection: clear without a server call
  /// (the server already revoked or the token is dead). B7.
  Future<void> sessionRevoked() => _clearLocal();

  Future<void> _clearLocal() async {
    try {
      await _storage.clear();
    } on TokenStorageError {
      // Best effort; in-memory state is still cleared below.
    }
    if (!ref.mounted) return;
    state = const SessionState.guest();
  }
}
