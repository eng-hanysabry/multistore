import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:multistore_app/features/merchant_media/data/gallery_image_source.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';

import '../../../helpers/fake_media_backend.dart';

/// The real [ImagePicker] over a fake platform: this is the code that joins
/// the app to image_picker, not a fake [ProductImageSource].
class _FakePlatform extends ImagePickerPlatform {
  XFile? file;
  Object? pickThrows;
  final List<ImagePickerOptions> options = [];
  final List<ImageSource> sources = [];
  LostDataResponse lost = LostDataResponse.empty();
  Object? lostThrows;
  int lostCalls = 0;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    this.options.add(options);
    if (pickThrows != null) throw pickThrows!;
    return file;
  }

  /// One-time like the real plugin: the data is cleared once returned.
  @override
  Future<LostDataResponse> getLostData() async {
    lostCalls++;
    if (lostThrows != null) throw lostThrows!;
    final out = lost;
    lost = LostDataResponse.empty();
    return out;
  }
}

XFile _x(Uint8List bytes) => XFile.fromData(bytes, name: 'IMG_secret_name.jpg');

void main() {
  late _FakePlatform platform;
  late GalleryImageSource android;

  setUp(() {
    platform = _FakePlatform();
    ImagePickerPlatform.instance = platform;
    android = GalleryImageSource(isAndroid: true);
  });

  group('pickFromGallery', () {
    test('opens the gallery only, with the 4000 px cap, no camera', () async {
      platform.file = _x(tinyPng);
      await android.pickFromGallery();
      expect(platform.sources, [ImageSource.gallery]);
      expect(platform.options.single.maxWidth, 4000);
      expect(platform.options.single.maxHeight, 4000);
      expect(platform.options.single.requestFullMetadata, isFalse);
    });

    for (final (name, bytes) in <(String, Uint8List)>[
      ('PNG', tinyPng),
      ('JPEG', fakeJpeg()),
      ('WebP', fakeWebp()),
    ]) {
      test('a valid $name is returned as bytes only', () async {
        platform.file = _x(bytes);
        final out = await android.pickFromGallery();
        expect(out.status, PickStatus.picked);
        expect(out.bytes, bytes);
        expect(validateImage(out.bytes!.length, out.bytes), isNull);
      });
    }

    test('cancelling is cancelled', () async {
      platform.file = null;
      expect((await android.pickFromGallery()).status, PickStatus.cancelled);
    });

    test('a PlatformException is "unavailable"', () async {
      platform.pickThrows = PlatformException(code: 'photo_access_denied');
      expect((await android.pickFromGallery()).status, PickStatus.unavailable);
    });

    test('a file over 5 MB is refused before it is read', () async {
      platform.file = _x(Uint8List(maxImageBytes + 1));
      final out = await android.pickFromGallery();
      expect(out.status, PickStatus.tooLarge);
      expect(out.bytes, isNull);
    });

    test(
      'exactly 5 MB is accepted by the adapter (the type check is later)',
      () async {
        platform.file = _x(Uint8List(maxImageBytes));
        expect((await android.pickFromGallery()).status, PickStatus.picked);
      },
    );

    test('bytes that are not an image still reach the validator', () async {
      platform.file = _x(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]));
      final out = await android.pickFromGallery();
      expect(out.status, PickStatus.picked);
      expect(
        validateImage(out.bytes!.length, out.bytes),
        ImageIssue.unsupportedType,
      );
    });
  });

  group('lost data recovery (Android)', () {
    test('only Android supports it', () async {
      expect(android.supportsLostDataRecovery, isTrue);
      final other = GalleryImageSource(isAndroid: false);
      expect(other.supportsLostDataRecovery, isFalse);
      platform.lost = LostDataResponse(
        file: _x(tinyPng),
        type: RetrieveType.image,
      );
      expect((await other.recoverLostPick()).status, PickStatus.cancelled);
      expect(platform.lostCalls, 0, reason: 'never called where unsupported');
    });

    test('a recovered image comes back as bytes', () async {
      platform.lost = LostDataResponse(
        file: _x(tinyPng),
        type: RetrieveType.image,
      );
      final out = await android.recoverLostPick();
      expect(out.status, PickStatus.picked);
      expect(out.bytes, tinyPng);
    });

    test('a media-type answer is accepted too', () async {
      platform.lost = LostDataResponse(
        file: _x(fakeJpeg()),
        type: RetrieveType.media,
      );
      expect((await android.recoverLostPick()).status, PickStatus.picked);
    });

    test('an empty response is "nothing was lost"', () async {
      expect((await android.recoverLostPick()).status, PickStatus.cancelled);
    });

    test('a response with an exception is "unavailable"', () async {
      platform.lost = LostDataResponse(
        exception: PlatformException(code: 'invalid_image'),
        type: RetrieveType.image,
      );
      expect((await android.recoverLostPick()).status, PickStatus.unavailable);
    });

    test('a response with no file is "nothing was lost"', () async {
      platform.lost = LostDataResponse(type: RetrieveType.image);
      expect((await android.recoverLostPick()).status, PickStatus.cancelled);
    });

    test('a lost video is ignored', () async {
      platform.lost = LostDataResponse(
        file: _x(tinyPng),
        type: RetrieveType.video,
      );
      expect((await android.recoverLostPick()).status, PickStatus.cancelled);
    });

    test('an oversized recovered file is refused', () async {
      platform.lost = LostDataResponse(
        file: _x(Uint8List(maxImageBytes + 1)),
        type: RetrieveType.image,
      );
      expect((await android.recoverLostPick()).status, PickStatus.tooLarge);
    });

    test('it is one time: the second call finds nothing', () async {
      platform.lost = LostDataResponse(
        file: _x(tinyPng),
        type: RetrieveType.image,
      );
      expect((await android.recoverLostPick()).status, PickStatus.picked);
      expect((await android.recoverLostPick()).status, PickStatus.cancelled);
      expect(platform.lostCalls, 2);
    });

    test('plugin errors never escape', () async {
      platform.lostThrows = PlatformException(code: 'boom');
      expect((await android.recoverLostPick()).status, PickStatus.unavailable);
      platform.lostThrows = UnimplementedError();
      expect((await android.recoverLostPick()).status, PickStatus.unavailable);
    });
  });
}
