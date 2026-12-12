/// C8 profile and settings models (baseline 18.2 C8, 20.1 "profile, settings").
///
/// The supported set is deliberately small and fixed by the backend contract:
/// the account email (read-only), a display name and the app language. No
/// account, notification, password or security field is modelled here.
library;

/// The app languages Phase 1 ships: [ar] renders right-to-left and [en]
/// left-to-right. The wire values are the ones `PATCH /me` accepts.
enum ProfileLocale {
  ar('ar'),
  en('en');

  const ProfileLocale(this.wire);

  /// The value used on the wire and in the persisted language record.
  final String wire;

  /// The locale for [value], or null when it is not one of the supported
  /// languages (an unknown stored value is ignored, never guessed).
  static ProfileLocale? tryParse(String? value) {
    for (final locale in ProfileLocale.values) {
      if (locale.wire == value) return locale;
    }
    return null;
  }
}

/// The Customer's own profile as the API reports it.
class Profile {
  const Profile({
    required this.email,
    required this.displayName,
    required this.locale,
  });

  final String email;

  /// Null means no display name is set (the server stores null, not '').
  final String? displayName;

  final ProfileLocale locale;
}

/// Why a profile read or write failed, in terms the UI can localize. The
/// screen never shows a raw server message.
enum ProfileFailureKind {
  /// The session is gone or was revoked (401).
  unauthenticated,

  /// The server rejected the value (400 VALIDATION).
  validation,

  /// No connection, or the request timed out.
  connection,

  /// 429 with a server-provided wait.
  rateLimited,

  /// Anything else, including a body that did not match the contract.
  unexpected,
}

class ProfileFailure implements Exception {
  const ProfileFailure(this.kind, {this.reason});

  final ProfileFailureKind kind;

  /// The machine-readable server code when it is known (for example
  /// `VALIDATION`); never a user-facing sentence.
  final String? reason;

  @override
  String toString() => 'ProfileFailure($kind)';
}

/// Reads and writes the signed-in user's own profile. Identity comes from the
/// session token; no user id is ever passed in.
abstract class ProfileRepository {
  Future<Profile> load();

  /// Saves [displayName]; null clears it on the server.
  Future<Profile> saveDisplayName(String? displayName);

  Future<Profile> saveLocale(ProfileLocale locale);
}
