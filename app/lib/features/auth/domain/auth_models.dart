/// Auth domain models (M2). Field names come from the live API contract:
/// api/.../auth-service.ts (AuthTokens) and api/.../auth.dtos.ts; the
/// OpenAPI DTO schemas are empty (recorded IP-6 gap), so parsing is strict
/// and unknown shapes are rejected by the data layer. Models never log
/// token values.
library;

/// Token pair returned by login, verify-email and refresh.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.accessTokenExpiresIn,
    required this.refreshToken,
  });

  final String accessToken;

  /// Seconds until the access token expires (server sends 900).
  final int accessTokenExpiresIn;
  final String refreshToken;

  /// Strict parse; returns null on any shape violation so the data layer can
  /// map to InvalidDataError instead of trusting a partial body.
  static AuthTokens? tryParse(Map<String, dynamic> json) {
    final access = json['accessToken'];
    final expires = json['accessTokenExpiresIn'];
    final refresh = json['refreshToken'];
    if (access is! String || access.isEmpty) return null;
    if (expires is! int || expires <= 0) return null;
    if (refresh is! String || refresh.length != 36) return null;
    return AuthTokens(
      accessToken: access,
      accessTokenExpiresIn: expires,
      refreshToken: refresh,
    );
  }

  @override
  String toString() => 'AuthTokens(expiresIn: $accessTokenExpiresIn)';
}
