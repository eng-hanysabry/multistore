import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// Strict parse of one CategoryRecord. A wrong shape is [InvalidDataError]:
/// an unknown status or a missing id/name is never guessed.
MerchantCategory merchantCategoryFromJson(Object? json) {
  if (json is! Map<String, dynamic>) throw const InvalidDataError();
  final id = json['id'];
  final name = json['name'];
  final status = CategoryStatus.fromWire(json['status']);
  if (id is! String || id.isEmpty || name is! String || status == null) {
    throw const InvalidDataError();
  }
  return MerchantCategory(
    id: id,
    name: name,
    status: status,
    publishedAt: _date(json['publishedAt']),
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );
}

/// One invalid item rejects the whole list: a partial list would be shown as
/// complete.
List<MerchantCategory> merchantCategoriesFromJson(List<Object?> json) =>
    json.map(merchantCategoryFromJson).toList(growable: false);
