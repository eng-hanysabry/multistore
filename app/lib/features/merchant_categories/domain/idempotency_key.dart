import 'dart:math';

final Random _secure = Random.secure();

/// A random version-4 UUID for the Idempotency-Key header (backend accepts any
/// 1..max-length string). One key identifies one user intent: it is reused for
/// retries of the same intent and replaced for a new one.
String newIdempotencyKey() {
  final bytes = List<int>.generate(16, (_) => _secure.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int from, int to) => bytes
      .sublist(from, to)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
