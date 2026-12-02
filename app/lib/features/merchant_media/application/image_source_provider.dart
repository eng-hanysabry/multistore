import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/features/merchant_media/data/gallery_image_source.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';

/// The device gallery. Tests override it.
final productImageSourceProvider = Provider<ProductImageSource>(
  (ref) => GalleryImageSource(),
);
