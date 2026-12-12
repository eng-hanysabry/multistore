import 'package:dio/dio.dart';
import 'package:multistore_app/core/error/app_error.dart';

/// Maps transport failures to typed [AppError]s (M0B). Pure functions so they
/// can be unit-tested without a running Dio.
///
/// Sensitive-data rule: only the status code, the safe envelope fields
/// (`code`, `message`, `requestId`) and the `Retry-After` header are read.
/// Request headers, tokens and bodies are never copied into an [AppError].

/// Parses a `Retry-After` header value (delay-seconds form, the only form the
/// API sends per the contract) into a [Duration]. Returns null for absent or
/// malformed values: a wait is never invented (authorization M0B).
Duration? parseRetryAfter(String? headerValue) {
  if (headerValue == null) return null;
  final seconds = int.tryParse(headerValue.trim());
  if (seconds == null || seconds < 1) return null;
  return Duration(seconds: seconds);
}

/// Reads the safe error envelope `{code, message, requestId}` when present.
({String code, String message, String? requestId}) _envelope(
  Object? data, {
  required String fallbackCode,
  required String fallbackMessage,
}) {
  if (data is Map<String, dynamic>) {
    final code = data['code'];
    final message = data['message'];
    if (code is String && message is String) {
      final requestId = data['requestId'];
      return (
        code: code,
        message: message,
        requestId: requestId is String ? requestId : null,
      );
    }
  }
  return (code: fallbackCode, message: fallbackMessage, requestId: null);
}

/// Maps a [DioException] to an [AppError].
AppError mapDioException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const TimeoutError();
    case DioExceptionType.connectionError:
      return const ConnectionError();
    case DioExceptionType.cancel:
      // Cancellation is control flow, not a user-facing failure; callers treat
      // it as a stale request and never surface this value.
      return const UnexpectedError();
    case DioExceptionType.badResponse:
      final response = e.response;
      final status = response?.statusCode ?? 0;
      if (status == 429) {
        final retryHeader = response?.headers.value('retry-after');
        final data = response?.data;
        String? requestId;
        if (data is Map<String, dynamic> && data['requestId'] is String) {
          requestId = data['requestId'] as String;
        }
        return RateLimitError(
          retryAfter: parseRetryAfter(retryHeader),
          requestId: requestId,
        );
      }
      // 413/415 are the upload limits (IP-7 M4): the file itself was refused.
      // A 500 is an API error only when the envelope names STORAGE_FAILURE
      // (nothing was stored); every other 5xx stays unexpected.
      final data = response?.data;
      final storageFailure =
          status == 500 &&
          data is Map<String, dynamic> &&
          data['code'] == 'STORAGE_FAILURE';
      if (status == 401 ||
          status == 403 ||
          status == 404 ||
          status == 400 ||
          status == 409 ||
          status == 413 ||
          // IP-8: an admin operation whose privileged connection is not
          // configured or reachable answers a safe 503 (fails closed), and the
          // Admin screens must say so instead of showing a generic failure.
          status == 503 ||
          status == 415 ||
          storageFailure) {
        final env = _envelope(
          response?.data,
          fallbackCode: status == 404 ? 'NOT_FOUND' : 'UNKNOWN',
          fallbackMessage: 'Request failed.',
        );
        return ApiError(
          status: status,
          code: env.code,
          message: env.message,
          requestId: env.requestId,
        );
      }
      return const UnexpectedError();
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      return const UnexpectedError();
  }
}

/// True when [error] represents a cancelled (stale) request rather than a
/// failure worth showing. Cancellation uses [DioExceptionType.cancel].
bool isCancellation(Object error) =>
    error is DioException && error.type == DioExceptionType.cancel;
