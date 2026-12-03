import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media.dart';

/// Parses one media object. A body that does not match the contract is an
/// [InvalidDataError], never a half-filled item. [productId] is the product
/// the request was for: a record that names another product is refused, so a
/// wrong-product answer can never be shown as this product's image.
MerchantMedia merchantMediaFromJson(Object? json, {required String productId}) {
  if (json is! Map<String, dynamic>) throw const InvalidDataError();
  final id = json['id'];
  final owner = json['productId'];
  final contentType = json['contentType'];
  if (id is! String || id.isEmpty) throw const InvalidDataError();
  if (owner is! String || owner != productId) throw const InvalidDataError();
  if (contentType is! String) throw const InvalidDataError();
  int? intOrNull(Object? v) => v is int ? v : null;
  final created = json['createdAt'];
  return MerchantMedia(
    id: id,
    productId: owner,
    contentType: contentType,
    byteSize: intOrNull(json['byteSize']),
    widthPx: intOrNull(json['widthPx']),
    heightPx: intOrNull(json['heightPx']),
    createdAt: created is String ? DateTime.tryParse(created) : null,
  );
}

/// The list answers every row of the product, including ones that are not
/// usable (UPLOADING, FAILED, ORPHANED). Only ACTIVE images are returned.
List<MerchantMedia> merchantMediaListFromJson(
  List<Object?> json, {
  required String productId,
}) {
  final out = <MerchantMedia>[];
  for (final item in json) {
    if (item is! Map<String, dynamic>) throw const InvalidDataError();
    if (item['status'] != 'ACTIVE') continue;
    out.add(merchantMediaFromJson(item, productId: productId));
  }
  return out;
}
