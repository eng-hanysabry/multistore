import 'package:dio/dio.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/error/error_mapper.dart';

/// Typed JSON access over the shared Dio (M0A). Guest catalog calls only:
/// no Authorization header is ever attached here.
class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  /// GETs [path] (joined onto the configured base URL, prefix included) and
  /// returns the decoded JSON object. Throws an [AppError] via [mapDioException]
  /// for transport/HTTP failures, or [InvalidDataError] when the body is not a
  /// JSON object. [cancelToken] lets callers drop stale requests (tenant or
  /// query switches).
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      throw const InvalidDataError();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// GETs [path] and returns the decoded JSON array (for endpoints whose
  /// contract is a bare array). Same error mapping as [getJson]; a body that
  /// is not a JSON array is [InvalidDataError].
  Future<List<Object?>> getJsonList(String path) async {
    try {
      final response = await _dio.get<Object?>(path);
      final data = response.data;
      if (data is List<Object?>) return data;
      throw const InvalidDataError();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// POSTs [path] with a JSON [body]. Returns the decoded JSON object, or an
  /// empty map for empty bodies (204 / zero-length 200). Throws an [AppError]
  /// via [mapDioException] for transport/HTTP failures, or [InvalidDataError]
  /// when a non-empty body is not a JSON object.
  ///
  /// [headers] adds per-request headers (for example `Idempotency-Key`); they
  /// are merged with, never replace, the shared Dio headers and interceptors.
  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        path,
        data: body,
        options: headers == null ? null : Options(headers: headers),
      );
      final data = response.data;
      if (data == null || (data is String && data.isEmpty)) {
        return const <String, dynamic>{};
      }
      if (data is Map<String, dynamic>) return data;
      throw const InvalidDataError();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// PATCHes [path] with a JSON [body]. Same empty-body and error handling as
  /// [postJson].
  Future<Map<String, dynamic>> patchJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.patch<Object?>(path, data: body);
      final data = response.data;
      if (data == null || (data is String && data.isEmpty)) {
        return const <String, dynamic>{};
      }
      if (data is Map<String, dynamic>) return data;
      throw const InvalidDataError();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// PUTs [path] with no body. Returns the decoded JSON object. Throws an
  /// [AppError] via [mapDioException] for transport/HTTP failures, or
  /// [InvalidDataError] when the body is not a JSON object.
  Future<Map<String, dynamic>> putJson(String path) async {
    try {
      final response = await _dio.put<Object?>(path);
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      throw const InvalidDataError();
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// DELETEs [path]; the body is ignored (the contract answers 204). Throws
  /// an [AppError] via [mapDioException] for transport/HTTP failures.
  Future<void> deleteNoContent(String path) async {
    try {
      await _dio.delete<Object?>(path);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }
}
