import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the favorites contract operations (M3). Paths are
/// joined onto the configured API base URL (prefix included) by [ApiClient];
/// the tenant code comes from the route, never from a body or query.
class FavoritesApi {
  FavoritesApi(this._client);

  final ApiClient _client;

  /// FavoritesController_list: GET /t/{tenantCode}/me/favorites with
  /// limit (1..50) and opaque cursor (max 400 chars per the server DTO).
  Future<Map<String, dynamic>> listFavorites(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) {
    assert(limit == null || (limit >= 1 && limit <= 50));
    assert(cursor == null || (cursor.isNotEmpty && cursor.length <= 400));
    return _client.getJson(
      '/t/$tenantCode/me/favorites',
      queryParameters: {
        if (limit != null) 'limit': '$limit',
        'cursor': ?cursor,
      },
    );
  }

  /// FavoritesController_add: PUT /t/{tenantCode}/me/favorites/{productId}.
  Future<void> addFavorite(String tenantCode, String productId) {
    return _client.putJson('/t/$tenantCode/me/favorites/$productId');
  }

  /// FavoritesController_remove:
  /// DELETE /t/{tenantCode}/me/favorites/{productId} (204).
  Future<void> removeFavorite(String tenantCode, String productId) {
    return _client.deleteNoContent('/t/$tenantCode/me/favorites/$productId');
  }
}
