import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:multistore_app/core/storage/token_storage.dart';

/// [TokenStorage] over the platform keychain/keystore via
/// flutter_secure_storage (D4). Values are never logged; plugin failures map
/// to [TokenStorageError] with no detail.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _accessKey = 'multistore.access_token';
  static const _refreshKey = 'multistore.refresh_token';

  @override
  Future<String?> readAccessToken() async {
    try {
      return await _storage.read(key: _accessKey);
    } catch (_) {
      throw const TokenStorageError();
    }
  }

  @override
  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _refreshKey);
    } catch (_) {
      throw const TokenStorageError();
    }
  }

  @override
  Future<void> writeTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    try {
      await _storage.write(key: _accessKey, value: accessToken);
      await _storage.write(key: _refreshKey, value: refreshToken);
    } catch (_) {
      throw const TokenStorageError();
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _accessKey);
      await _storage.delete(key: _refreshKey);
    } catch (_) {
      throw const TokenStorageError();
    }
  }
}
