import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';

/// Gallery picker over image_picker. Gallery only: no camera, so the app
/// needs no camera permission (Android uses the system photo picker).
/// The size is read BEFORE the file is loaded into memory; the local path and
/// name are never exposed. maxWidth/maxHeight keep a picked photo inside the
/// backend's 4000 px limit (smaller images are untouched).
///
/// Android can destroy the activity while the gallery is open. Then the
/// original [pickFromGallery] future never completes in the new process, and
/// [recoverLostPick] returns what the plugin kept (one time).
class GalleryImageSource implements ProductImageSource {
  GalleryImageSource({ImagePicker? picker, bool? isAndroid})
    : _picker = picker ?? ImagePicker(),
      _isAndroid =
          isAndroid ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final ImagePicker _picker;
  final bool _isAndroid;

  static const double maxSide = 4000;

  @override
  bool get supportsLostDataRecovery => _isAndroid;

  @override
  Future<PickOutcome> pickFromGallery() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxSide,
        maxHeight: maxSide,
        requestFullMetadata: false,
      );
      if (file == null) return const PickOutcome.cancelled();
      return await _read(file);
    } catch (_) {
      return const PickOutcome.unavailable();
    }
  }

  @override
  Future<PickOutcome> recoverLostPick() async {
    if (!_isAndroid) return const PickOutcome.cancelled();
    try {
      final lost = await _picker.retrieveLostData();
      if (lost.isEmpty) return const PickOutcome.cancelled();
      if (lost.exception != null) return const PickOutcome.unavailable();
      final type = lost.type;
      if (type != null && type == RetrieveType.video) {
        return const PickOutcome.cancelled();
      }
      final file = lost.file;
      if (file == null) return const PickOutcome.cancelled();
      return await _read(file);
    } catch (_) {
      return const PickOutcome.unavailable();
    }
  }

  Future<PickOutcome> _read(XFile file) async {
    if (await file.length() > maxImageBytes) {
      return const PickOutcome.tooLarge();
    }
    return PickOutcome.picked(await file.readAsBytes());
  }
}
