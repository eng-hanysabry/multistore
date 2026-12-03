import 'dart:typed_data';

import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';

/// An image the user selected and that passed local validation but is not
/// uploaded yet. It lives in memory only (never a stored path). It survives a
/// recoverable failure so the user does not have to pick it again.
class PendingImage {
  const PendingImage({
    required this.id,
    required this.bytes,
    required this.kind,
    this.replaceMediaId,
  });

  /// Identifies one user intent (selection): the idempotency key follows it.
  final int id;
  final Uint8List bytes;
  final ImageKind kind;

  /// Set when this image replaces an existing one; null for a new image.
  final String? replaceMediaId;

  bool get isReplace => replaceMediaId != null;
}
