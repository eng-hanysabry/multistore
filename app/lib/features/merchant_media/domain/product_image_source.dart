import 'dart:typed_data';

enum PickStatus { picked, cancelled, tooLarge, unavailable }

/// Result of asking the user for one image. Only the bytes leave the picker:
/// the local file path and file name are never kept, shown or sent.
class PickOutcome {
  const PickOutcome.picked(Uint8List this.bytes) : status = PickStatus.picked;
  const PickOutcome.cancelled() : status = PickStatus.cancelled, bytes = null;
  const PickOutcome.tooLarge() : status = PickStatus.tooLarge, bytes = null;
  const PickOutcome.unavailable()
    : status = PickStatus.unavailable,
      bytes = null;

  final PickStatus status;
  final Uint8List? bytes;
}

/// Where product images come from (the device gallery). Implementations
/// check the size BEFORE reading a file into memory.
abstract class ProductImageSource {
  Future<PickOutcome> pickFromGallery();

  /// True only where the platform can lose a pick: Android may destroy the
  /// activity while the gallery is open, and the answer of the original
  /// request never arrives (IP-7 M4).
  bool get supportsLostDataRecovery;

  /// One-time recovery of a pick lost to an activity restart. [PickOutcome.picked]
  /// carries the recovered bytes; [PickOutcome.cancelled] means nothing was
  /// lost; [PickOutcome.tooLarge] and [PickOutcome.unavailable] are refusals.
  /// Calling it again returns "nothing lost". Never throws.
  Future<PickOutcome> recoverLostPick();
}
