import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';

/// Contract-shaped parsing (M1 contract tests cover these fixtures). Any
/// deviation from the contract shape is an [InvalidDataError], never a guess.

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw const InvalidDataError();
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value;
  throw const InvalidDataError();
}

Category categoryFromJson(Map<String, dynamic> json) => Category(
  id: _requiredString(json, 'id'),
  name: _requiredString(json, 'name'),
);

Product productFromJson(Map<String, dynamic> json) => Product(
  id: _requiredString(json, 'id'),
  name: _requiredString(json, 'name'),
  description: _optionalString(json, 'description'),
  priceAmount: _optionalString(json, 'priceAmount'),
  priceCurrency: _optionalString(json, 'priceCurrency'),
  categoryId: _optionalString(json, 'categoryId'),
  publishedAt: _optionalString(json, 'publishedAt'),
  imageUrl: _optionalString(json, 'imageUrl'),
);

CatalogPage<T> pageFromJson<T>(
  Map<String, dynamic> json,
  T Function(Map<String, dynamic> json) parseItem,
) {
  final items = json['items'];
  final nextCursor = json['nextCursor'];
  if (items is! List) throw const InvalidDataError();
  if (nextCursor != null && nextCursor is! String) {
    throw const InvalidDataError();
  }
  return CatalogPage<T>(
    items: [
      for (final item in items)
        if (item is Map<String, dynamic>)
          parseItem(item)
        else
          throw const InvalidDataError(),
    ],
    nextCursor: nextCursor as String?,
  );
}
