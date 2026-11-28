import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:multistore_app/core/storage/token_storage.dart';

/// [TokenStorage] over the platform keychain/keystore via
/// flutter_secure_storage (D4). Values are never logged; plugin failures map
/// to [TokenStorageError] with no detail.
///
/// M2 (B5): the session is ONE JSON record under a single key, so an app
/// crash mid-rotation can never persist half a token pair. A write either
/// lands the whole record or leaves the previous one intact.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _sessionKey = 'multistore.session.v1';

  @override
  Future<StoredSession?> readSession() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final access = decoded['accessToken'];
      final refresh = decoded['refreshToken'];
      final expires = decoded['accessTokenExpiresIn'];
      if (access is! String || refresh is! String || expires is! int) {
        return null;
      }
      return StoredSession(
        accessToken: access,
        accessTokenExpiresIn: expires,
        refreshToken: refresh,
      );
    } on FormatException {
      return null;
    } catch (_) {
      throw const TokenStorageError();
    }
  }

  @override
  Future<void> writeSession(StoredSession session) async {
    final record = jsonEncode({
      'accessToken': session.accessToken,
      'accessTokenExpiresIn': session.accessTokenExpiresIn,
      'refreshToken': session.refreshToken,
    });
    try {
      await _storage.write(key: _sessionKey, value: record);
    } catch (_) {
      throw const TokenStorageError();
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _sessionKey);
    } catch (_) {
      throw const TokenStorageError();
    }
  }
}
