import 'package:multistore_app/core/storage/token_storage.dart';

/// In-memory [TokenStorage] for M2 tests: same contract, no platform
/// channels. [failWrites]/[failReads] simulate plugin failures; [written]
/// records every record written so tests can assert a single atomic pair.
class FakeTokenStorage implements TokenStorage {
  StoredSession? session;
  var clearCalls = 0;
  var failWrites = false;
  var failReads = false;
  final written = <StoredSession>[];

  /// When set, [readSession] waits for it (lets a test configure the Dio
  /// adapter before startup restoration finishes).
  Future<void>? readGate;

  @override
  Future<StoredSession?> readSession() async {
    final gate = readGate;
    if (gate != null) await gate;
    if (failReads) throw const TokenStorageError();
    return session;
  }

  @override
  Future<void> writeSession(StoredSession session) async {
    if (failWrites) throw const TokenStorageError();
    this.session = session;
    written.add(session);
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    session = null;
  }
}
