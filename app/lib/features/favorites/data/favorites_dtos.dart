import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';

/// Contract-shaped parsing for the favorites operations. Any deviation from
/// the live response shape is an [InvalidDataError], never a guess (same
/// strictness as the catalog DTOs).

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

FavoriteEntry favoriteEntryFromJson(Map<String, dynamic> json) => FavoriteEntry(
  productId: _requiredString(json, 'productId'),
  createdAt: _requiredString(json, 'createdAt'),
  name: _requiredString(json, 'name'),
  description: _optionalString(json, 'description'),
  priceAmount: _optionalString(json, 'priceAmount'),
  priceCurrency: _optionalString(json, 'priceCurrency'),
);

CatalogPage<FavoriteEntry> favoritesPageFromJson(Map<String, dynamic> json) {
  final items = json['items'];
  final nextCursor = json['nextCursor'];
  if (items is! List) throw const InvalidDataError();
  if (nextCursor != null && nextCursor is! String) {
    throw const InvalidDataError();
  }
  return CatalogPage<FavoriteEntry>(
    items: [
      for (final item in items)
        if (item is Map<String, dynamic>)
          favoriteEntryFromJson(item)
        else
          throw const InvalidDataError(),
    ],
    nextCursor: nextCursor as String?,
  );
}
