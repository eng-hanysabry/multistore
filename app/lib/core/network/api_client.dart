import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/error/error_mapper.dart';

/// Cancels one in-flight request. Features hold this instead of Dio's
/// CancelToken so they never import dio. A cancelled request surfaces as an
/// [UnexpectedError]; the caller checks [isCancelled] to tell the two apart.
class RequestCancel {
  final CancelToken _token = CancelToken();

  bool get isCancelled => _token.isCancelled;

  void cancel() {
    if (!_token.isCancelled) _token.cancel();
  }
}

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

  /// GETs [path] for a contract whose "nothing there yet" answer is an empty
  /// 200 (or JSON `null`): returns null for it, the decoded object otherwise.
  /// Any other body is [InvalidDataError]. Same error mapping as [getJson].
  Future<Map<String, dynamic>?> getJsonOrNull(
    String path, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Object?>(path, cancelToken: cancelToken);
      final data = response.data;
      if (data == null || (data is String && data.isEmpty)) return null;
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
  /// [headers] adds per-request headers (for example `Idempotency-Key`).
  /// [cancel] aborts the request at the transport exactly like the other
  /// verbs: a cancelled request surfaces as an [UnexpectedError] the caller
  /// tells apart via [RequestCancel.isCancelled]. Cancellation does not
  /// prove the server did not apply the delete; the outcome is unknown.
  Future<void> deleteNoContent(
    String path, {
    Map<String, String>? headers,
    RequestCancel? cancel,
  }) async {
    try {
      await _dio.delete<Object?>(
        path,
        options: headers == null ? null : Options(headers: headers),
        cancelToken: cancel?._token,
      );
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// GETs raw bytes (for example an image). The shared interceptors attach
  /// the session token, so tenant and draft visibility are decided by the
  /// backend for this caller. An empty body is [InvalidDataError].
  Future<Uint8List> getBytes(
    String path, {
    Map<String, String>? queryParameters,
    RequestCancel? cancel,
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        queryParameters: queryParameters,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Accept': 'image/*'},
        ),
        cancelToken: cancel?._token,
      );
      final data = response.data;
      if (data == null || data.isEmpty) throw const InvalidDataError();
      return data is Uint8List ? data : Uint8List.fromList(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// POSTs one file as `multipart/form-data` under the part name [field]. The
  /// body is a FormData the auth interceptor clones before it resends it
  /// after a token refresh. Returns the decoded JSON object; an empty body is
  /// an empty map. Longer send/receive timeouts than the JSON calls: the
  /// backend decodes and re-encodes the image before it answers.
  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String field,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    Map<String, String>? headers,
    void Function(int sent, int total)? onSendProgress,
    RequestCancel? cancel,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      final form = FormData.fromMap({
        field: MultipartFile.fromBytes(
          bytes,
          filename: filename,
          contentType: DioMediaType.parse(mimeType),
        ),
      });
      final response = await _dio.post<Object?>(
        path,
        data: form,
        options: Options(
          headers: headers,
          sendTimeout: timeout,
          receiveTimeout: timeout,
        ),
        cancelToken: cancel?._token,
        onSendProgress: onSendProgress,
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
}
