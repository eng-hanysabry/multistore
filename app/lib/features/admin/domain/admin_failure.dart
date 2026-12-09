import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for one admin operation (IP-8 Phase 4).
///
/// The vocabulary mirrors the admin error codes the API answers with
/// (`UNAUTHENTICATED`, `FORBIDDEN`, `STEP_UP_REQUIRED`, `NOT_FOUND`,
/// `VALIDATION`, `CONFLICT`, `INVALID_STATE`, `UNAVAILABLE`) so the screens can
/// say something true without ever showing a server message or a stack trace.
enum AdminFailureKind {
  /// 401 that survived the shared refresh path: the session is gone.
  unauthenticated,

  /// 403 FORBIDDEN: the account may not perform admin operations (the flag was
  /// revoked, the account was disabled, the session was ended, or the role was
  /// never a Super Admin). The Admin area must stop, not retry.
  forbidden,

  /// 403 STEP_UP_REQUIRED: re-enter the password, then repeat the operation.
  stepUpRequired,

  /// 404: the record is gone.
  notFound,

  /// 400: the request was rejected by the admin parser.
  validation,

  /// 409 CONFLICT: the record already exists.
  conflict,

  /// 409 INVALID_STATE: the record is not in a state that allows this.
  invalidState,

  /// 503: the admin database is not configured or not reachable. Fails closed.
  unavailable,

  /// No connection or a timeout. A write's outcome is unknown.
  network,

  /// 429.
  rateLimited,

  /// The success body did not match the contract.
  invalidData,

  unexpected,
}

class AdminFailure {
  const AdminFailure(this.kind, {this.retryAfter});

  final AdminFailureKind kind;
  final Duration? retryAfter;

  /// The operation needs a fresh password re-entry (D3) before it can run.
  bool get needsStepUp => kind == AdminFailureKind.stepUpRequired;

  /// The Admin area itself is no longer usable for this session: the screens
  /// show Access Denied and make no further calls.
  bool get isAccessLoss =>
      kind == AdminFailureKind.forbidden ||
      kind == AdminFailureKind.unauthenticated;

  /// The server may or may not have applied the write: reload before
  /// reporting success or failure to the operator.
  bool get outcomeUnknown =>
      kind == AdminFailureKind.network ||
      kind == AdminFailureKind.unexpected ||
      kind == AdminFailureKind.invalidData;

  @override
  String toString() => 'AdminFailure($kind)';
}

/// Maps a transport/API [error] to an [AdminFailure].
AdminFailure adminFailureFrom(AppError error) {
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const AdminFailure(AdminFailureKind.network);
    case RateLimitError(:final retryAfter):
      return AdminFailure(
        AdminFailureKind.rateLimited,
        retryAfter: retryAfter,
      );
    case InvalidDataError():
      return const AdminFailure(AdminFailureKind.invalidData);
    case ApiError():
      switch (error.code) {
        case 'STEP_UP_REQUIRED':
          return const AdminFailure(AdminFailureKind.stepUpRequired);
        case 'FORBIDDEN':
          return const AdminFailure(AdminFailureKind.forbidden);
        case 'UNAUTHENTICATED':
          return const AdminFailure(AdminFailureKind.unauthenticated);
        case 'NOT_FOUND':
          return const AdminFailure(AdminFailureKind.notFound);
        case 'VALIDATION':
          return const AdminFailure(AdminFailureKind.validation);
        case 'CONFLICT':
          return const AdminFailure(AdminFailureKind.conflict);
        case 'INVALID_STATE':
          return const AdminFailure(AdminFailureKind.invalidState);
        case 'UNAVAILABLE':
          return const AdminFailure(AdminFailureKind.unavailable);
      }
      // The status alone decides when the envelope is missing or generic.
      return switch (error.status) {
        400 => const AdminFailure(AdminFailureKind.validation),
        401 => const AdminFailure(AdminFailureKind.unauthenticated),
        403 => const AdminFailure(AdminFailureKind.forbidden),
        404 => const AdminFailure(AdminFailureKind.notFound),
        409 => const AdminFailure(AdminFailureKind.conflict),
        503 => const AdminFailure(AdminFailureKind.unavailable),
        _ => const AdminFailure(AdminFailureKind.unexpected),
      };
    case UnexpectedError():
      return const AdminFailure(AdminFailureKind.unexpected);
  }
}
