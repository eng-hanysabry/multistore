import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

String? _optionalString(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  throw const InvalidDataError();
}

/// Strict parse of one ProductRecord. priceAmount is the backend's decimal
/// STRING or null (a JSON number here would also be accepted as text, never
/// as a double the app computes with). A wrong shape is [InvalidDataError].
MerchantProduct merchantProductFromJson(Object? json) {
  if (json is! Map<String, dynamic>) throw const InvalidDataError();
  final id = json['id'];
  final name = json['name'];
  final status = ProductStatus.fromWire(json['status']);
  if (id is! String || id.isEmpty || name is! String || status == null) {
    throw const InvalidDataError();
  }
  final rawAmount = json['priceAmount'];
  final String? amount;
  if (rawAmount == null) {
    amount = null;
  } else if (rawAmount is String) {
    amount = rawAmount;
  } else if (rawAmount is num) {
    amount = rawAmount.toString();
  } else {
    throw const InvalidDataError();
  }
  return MerchantProduct(
    id: id,
    name: name,
    status: status,
    categoryId: _optionalString(json['categoryId']),
    description: _optionalString(json['description']),
    priceAmount: amount,
    priceCurrency: _optionalString(json['priceCurrency']),
    publishedAt: _date(json['publishedAt']),
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );
}

/// One invalid item rejects the whole list: a partial list would be shown as
/// complete.
List<MerchantProduct> merchantProductsFromJson(List<Object?> json) =>
    json.map(merchantProductFromJson).toList(growable: false);
