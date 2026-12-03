/// Tiny persistent key/value store for small NON-SECRET records that must
/// survive a process restart (IP-7 M4: the context of a gallery pick that
/// Android may interrupt). Tokens use [TokenStorage]; do not put secrets or
/// file paths here. Implementations never log values.
library;

abstract class RecordStorage {
  /// The stored text, or null when absent. Plugin failures throw.
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}
