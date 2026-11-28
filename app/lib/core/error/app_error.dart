/// Typed application errors (M0B). Every failure the UI can hit is one of these;
/// widgets map them to localized strings by type and machine-readable code.
/// Errors never carry request headers, tokens or other sensitive data.
sealed class AppError {
  const AppError();
}

/// The API answered with the standard error envelope `{code, message, requestId}`
/// or with an HTTP status we understand (401/404/unexpected 5xx).
class ApiError extends AppError {
  const ApiError({
    required this.status,
    required this.code,
    required this.message,
    this.requestId,
  });

  final int status;

  /// Machine-readable API code (for example `NOT_FOUND`, `VALIDATION`).
  /// `UNKNOWN` when the body did not carry a parseable envelope.
  final String code;
  final String message;
  final String? requestId;

  bool get isNotFound => status == 404;
  bool get isUnauthorized => status == 401;

  @override
  String toString() => 'ApiError($status, $code)';
}

/// HTTP 429. [retryAfter] is parsed from the `Retry-After` response header and
/// is null when the header was absent or malformed: a wait is never invented.
class RateLimitError extends AppError {
  const RateLimitError({this.retryAfter, this.requestId});

  final Duration? retryAfter;
  final String? requestId;

  @override
  String toString() => 'RateLimitError(${retryAfter?.inSeconds}s)';
}

/// No connection to the server (DNS, socket, offline).
class ConnectionError extends AppError {
  const ConnectionError();

  @override
  String toString() => 'ConnectionError';
}

/// Connect/send/receive timeout.
class TimeoutError extends AppError {
  const TimeoutError();

  @override
  String toString() => 'TimeoutError';
}

/// The response body was not the shape the contract defines.
class InvalidDataError extends AppError {
  const InvalidDataError();

  @override
  String toString() => 'InvalidDataError';
}

/// Anything else, including unexpected statuses and unknown failures.
class UnexpectedError extends AppError {
  const UnexpectedError();

  @override
  String toString() => 'UnexpectedError';
}
