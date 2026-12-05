import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_logo/domain/store_logo.dart';

/// Parses the 201 answer of POST /t/{tenantCode}/merchant/branding/logo.
/// A body that does not match the contract is an [InvalidDataError], never a
/// half-filled record: kind must be STORE_LOGO and status ACTIVE, so a
/// wrong-kind or unconfirmed answer can never be shown as the store logo.
StoreLogo storeLogoFromJson(Object? json) {
  if (json is! Map<String, dynamic>) throw const InvalidDataError();
  final id = json['id'];
  final kind = json['kind'];
  final status = json['status'];
  final contentType = json['contentType'];
  if (id is! String || id.isEmpty) throw const InvalidDataError();
  if (kind != 'STORE_LOGO') throw const InvalidDataError();
  if (status != 'ACTIVE') throw const InvalidDataError();
  if (contentType is! String) throw const InvalidDataError();
  int? intOrNull(Object? v) => v is int ? v : null;
  final created = json['createdAt'];
  return StoreLogo(
    id: id,
    contentType: contentType,
    byteSize: intOrNull(json['byteSize']),
    widthPx: intOrNull(json['widthPx']),
    heightPx: intOrNull(json['heightPx']),
    createdAt: created is String ? DateTime.tryParse(created) : null,
  );
}
