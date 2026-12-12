import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/domain/auth_repository.dart';

/// An in-memory session (M2; role added in IP-7 M1). Tokens are never
/// logged.
class AuthSession {
  const AuthSession({required this.tokens});

  final AuthTokens tokens;

  AuthRole get role => tokens.role;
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

/// Thrown when a refresh response reports a different role than the live
/// session. The rotation is NOT persisted (no silent upgrade or downgrade);
/// the refresh coordinator then ends the session.
class SessionRoleMismatch implements Exception {
  const SessionRoleMismatch();

  @override
  String toString() => 'SessionRoleMismatch';
}

/// Session lifecycle states (B12).
enum SessionStatus {
  /// Startup restoration has not finished; the app behaves as guest for
  /// routing but never blocks guest browsing.
  restoring,

  /// No session: guest browsing.
  guest,

  /// A Customer session is held in memory and secure storage.
  customer,

  /// A Merchant session (role received from the API) is held.
  merchant,

  /// A Super Admin session (role assigned by the API for a flagged account,
  /// IP-8) is held. The backend still authorizes every admin operation.
  superAdmin,
}

class SessionState {
  const SessionState._(this.status, this.session);

  const SessionState.restoring() : this._(SessionStatus.restoring, null);
  const SessionState.guest() : this._(SessionStatus.guest, null);
  const SessionState.customer(AuthSession session)
    : this._(SessionStatus.customer, session);

  final SessionStatus status;
  final AuthSession? session;

  const SessionState.merchant(AuthSession session)
    : this._(SessionStatus.merchant, session);

  const SessionState.superAdmin(AuthSession session)
    : this._(SessionStatus.superAdmin, session);

  bool get isCustomer => status == SessionStatus.customer;
  bool get isMerchant => status == SessionStatus.merchant;

  /// True only for a session the API reported as SUPER_ADMIN. Never inferred
  /// from anything cached on the client.
  bool get isSuperAdmin => status == SessionStatus.superAdmin;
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
    // A legacy IP-6 record has no role and is a Customer session. A record
    // with an unknown role is never trusted: clear it and start as guest.
    final storedRole = stored.role;
    final role = storedRole == null
        ? AuthRole.customer
        : AuthRole.tryParse(storedRole);
    if (role == null) {
      await _clearLocal();
      return;
    }
    // No refresh loop at startup: validity is discovered lazily on the first
    // authenticated request; a 401 then drives the single-flight refresh.
    state = _stateFor(
      AuthTokens(
        accessToken: stored.accessToken,
        accessTokenExpiresIn: stored.accessTokenExpiresIn,
        refreshToken: stored.refreshToken,
        role: role,
      ),
    );
  }

  SessionState _stateFor(AuthTokens tokens) {
    final session = AuthSession(tokens: tokens);
    return switch (tokens.role) {
      AuthRole.merchant => SessionState.merchant(session),
      AuthRole.superAdmin => SessionState.superAdmin(session),
      AuthRole.customer => SessionState.customer(session),
    };
  }

  /// Persist a token pair as ONE logical record and become a session of the
  /// role the API reported in [tokens] (Customer or Merchant).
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
          role: tokens.role.wire,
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
    state = _stateFor(tokens);
  }

  /// Persist a rotated pair after a successful single-flight refresh.
  /// The role must not change: a mismatch is rejected before anything is
  /// written (no silent role upgrade or downgrade).
  Future<void> sessionRotated(AuthTokens tokens) async {
    final current = state.session;
    if (current == null || current.role != tokens.role) {
      throw const SessionRoleMismatch();
    }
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
