/// Favorites domain models (M3). Pure Dart; no Flutter, no dio, no
/// presentation code, no platform storage (boundary rule domain-pure).
/// Shapes mirror the live favorites contract:
/// `Page<FavoriteEntry> = {items, nextCursor}`,
/// FavoriteEntry = {productId, createdAt, name, description|null,
/// priceAmount|null, priceCurrency|null}.
library;

import 'package:multistore_app/features/catalog/catalog.dart';

/// One favorites-list entry: the favorite plus the public product fields the
/// server joins in (unpublished or deleted products are never sent).
class FavoriteEntry {
  const FavoriteEntry({
    required this.productId,
    required this.createdAt,
    required this.name,
    this.description,
    this.priceAmount,
    this.priceCurrency,
  });

  final String productId;
  final String createdAt;
  final String name;
  final String? description;

  /// Exact decimal text from numeric(14,3); never a double.
  final String? priceAmount;
  final String? priceCurrency;
}

/// Customer favorites port (M3). Every call runs under the route's tenant
/// code and the verified session token; guests have no favorites.
abstract class FavoritesRepository {
  /// FavoritesController_list: GET /t/{tenantCode}/me/favorites.
  /// [limit] is 1..50 (server default 20); [cursor] is the opaque
  /// nextCursor of a previous page.
  Future<CatalogPage<FavoriteEntry>> listFavorites(
    String tenantCode, {
    int? limit,
    String? cursor,
  });

  /// FavoritesController_add: PUT /t/{tenantCode}/me/favorites/{productId}.
  /// Idempotent on the server (200 whether created or already present).
  Future<void> addFavorite(String tenantCode, String productId);

  /// FavoritesController_remove: DELETE /t/{tenantCode}/me/favorites/{productId}.
  /// Idempotent on the server (204 even when the row did not exist).
  Future<void> removeFavorite(String tenantCode, String productId);
}
