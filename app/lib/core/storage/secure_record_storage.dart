import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:multistore_app/core/storage/record_storage.dart';

/// [RecordStorage] over the existing flutter_secure_storage dependency (no new
/// package). It is the only persistent store the project has; the records it
/// holds are small and non-secret.
class SecureRecordStorage implements RecordStorage {
  SecureRecordStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
