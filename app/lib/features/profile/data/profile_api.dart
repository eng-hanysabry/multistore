import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the C8 profile contract: `GET /me` and `PATCH /me`.
/// Paths are joined onto the configured API base URL by [ApiClient], and the
/// shared auth interceptor attaches the session token; no user id is sent.
class ProfileApi {
  ProfileApi(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> read() => _client.getJson('/me');

  Future<Map<String, dynamic>> patch(Map<String, dynamic> body) =>
      _client.patchJson('/me', body);
}
