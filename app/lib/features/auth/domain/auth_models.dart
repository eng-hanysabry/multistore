/// Auth domain models (M2). Field names come from the live API contract:
/// api/.../auth-service.ts (AuthTokens) and api/.../auth.dtos.ts; the
/// OpenAPI DTO schemas are empty (recorded IP-6 gap), so parsing is strict
/// and unknown shapes are rejected by the data layer. Models never log
/// token values.
library;

/// The single role of a session (IP-7 M1). A session is exactly one of
/// these; there is no composite role. The role of a NEW session always comes
/// from the API response, never from the mode the client asked for.
enum AuthRole {
  customer('CUSTOMER'),
  merchant('MERCHANT'),

  /// Server-assigned, never requested (IP-8). The API returns this role for
  /// an account whose `is_super_admin` flag is set, whatever mode the client
  /// asked for. It is the only role admitted to the Admin area, and every
  /// admin operation is still authorized by the backend on its own.
  superAdmin('SUPER_ADMIN');

  const AuthRole(this.wire);

  /// The value used by the API (`mode` in the login request, `role` in
  /// AuthTokensResponseDto).
  final String wire;

  /// Strict parse: only the documented values; anything else (including
  /// null) is unknown and must never be treated as any role.
  static AuthRole? tryParse(Object? value) {
    for (final role in values) {
      if (role.wire == value) return role;
    }
    return null;
  }
}

/// Token pair returned by login, verify-email and refresh.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.accessTokenExpiresIn,
    required this.refreshToken,
    this.role = AuthRole.customer,
  });

  final String accessToken;

  /// Seconds until the access token expires (server sends 900).
  final int accessTokenExpiresIn;
  final String refreshToken;

  /// Role reported by the API. The constructor default exists only for
  /// legacy IP-6 sessions persisted before `role` existed (customer only);
  /// [tryParse] never defaults: a missing or unknown role is rejected.
  final AuthRole role;

  /// Strict parse; returns null on any shape violation so the data layer can
  /// map to InvalidDataError instead of trusting a partial body.
  static AuthTokens? tryParse(Map<String, dynamic> json) {
    final access = json['accessToken'];
    final expires = json['accessTokenExpiresIn'];
    final refresh = json['refreshToken'];
    final role = AuthRole.tryParse(json['role']);
    if (role == null) return null;
    if (access is! String || access.isEmpty) return null;
    if (expires is! int || expires <= 0) return null;
    if (refresh is! String || refresh.length != 36) return null;
    return AuthTokens(
      accessToken: access,
      accessTokenExpiresIn: expires,
      refreshToken: refresh,
      role: role,
    );
  }

  /// Serialization for tests and diagnostics of the wire shape.
  Map<String, Object> toJson() => {
    'accessToken': accessToken,
    'accessTokenExpiresIn': accessTokenExpiresIn,
    'refreshToken': refreshToken,
    'role': role.wire,
  };

  @override
  String toString() => 'AuthTokens(role: ${role.wire})';
}
