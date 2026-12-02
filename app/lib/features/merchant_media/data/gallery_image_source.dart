import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';

/// Gallery picker over image_picker. Gallery only: no camera, so the app
/// needs no camera permission (Android uses the system photo picker).
/// The size is read BEFORE the file is loaded into memory; the local path and
/// name are never exposed. maxWidth/maxHeight keep a picked photo inside the
/// backend's 4000 px limit (smaller images are untouched).
class GalleryImageSource implements ProductImageSource {
  GalleryImageSource({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const double maxSide = 4000;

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
      if (await file.length() > maxImageBytes) {
        return const PickOutcome.tooLarge();
      }
      return PickOutcome.picked(await file.readAsBytes());
    } on PlatformException {
      return const PickOutcome.unavailable();
    } on Exception {
      return const PickOutcome.unavailable();
    }
  }
}
