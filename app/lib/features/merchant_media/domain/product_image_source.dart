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
}
