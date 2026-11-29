import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/data/favorites_api.dart';
import 'package:multistore_app/features/favorites/data/favorites_dtos.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';

class FavoritesRepositoryImpl implements FavoritesRepository {
  FavoritesRepositoryImpl(this._api);

  final FavoritesApi _api;

  @override
  Future<CatalogPage<FavoriteEntry>> listFavorites(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) async {
    final json = await _api.listFavorites(
      tenantCode,
      limit: limit,
      cursor: cursor,
    );
    return favoritesPageFromJson(json);
  }

  @override
  Future<void> addFavorite(String tenantCode, String productId) {
    return _api.addFavorite(tenantCode, productId);
  }

  @override
  Future<void> removeFavorite(String tenantCode, String productId) {
    return _api.removeFavorite(tenantCode, productId);
  }
}
