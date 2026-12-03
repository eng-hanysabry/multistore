import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for a Merchant branding operation.
enum BrandingFailureKind {
  /// 400 / VALIDATION: the backend rejected the values.
  validation,

  /// The caller lost access to the store (403 or a tenant-level 404 confirmed
  /// by the shared tenant helper). Never shown as a network error.
  accessRevoked,

  /// No connection or timeout. The outcome of a save is unknown.
  network,

  /// 429.
  rateLimited,

  /// 401 that survived the shared refresh/logout path.
  unauthorized,

  /// The success body did not match the contract.
  invalidData,

  /// The save was superseded (store or session changed); never shown.
  cancelled,

  unexpected,
}

class BrandingFailure {
  const BrandingFailure(this.kind, {this.retryAfter});

  final BrandingFailureKind kind;
  final Duration? retryAfter;

  /// The server may or may not have applied the save. PATCH replaces the full
  /// record, so repeating it is harmless, but the screen should reload to show
  /// the truth.
  bool get outcomeUnknown =>
      kind == BrandingFailureKind.network ||
      kind == BrandingFailureKind.unexpected ||
      kind == BrandingFailureKind.invalidData;

  @override
  String toString() => 'BrandingFailure($kind)';
}

/// Maps a transport/API [error]. Access loss is decided by the caller through
/// the shared tenant helper BEFORE this runs.
BrandingFailure brandingFailureFrom(AppError error) {
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const BrandingFailure(BrandingFailureKind.network);
    case RateLimitError(:final retryAfter):
      return BrandingFailure(
        BrandingFailureKind.rateLimited,
        retryAfter: retryAfter,
      );
    case InvalidDataError():
      return const BrandingFailure(BrandingFailureKind.invalidData);
    case ApiError():
      if (error.isUnauthorized) {
        return const BrandingFailure(BrandingFailureKind.unauthorized);
      }
      if (error.code == 'VALIDATION' || error.status == 400) {
        return const BrandingFailure(BrandingFailureKind.validation);
      }
      return const BrandingFailure(BrandingFailureKind.unexpected);
    case UnexpectedError():
      return const BrandingFailure(BrandingFailureKind.unexpected);
  }
}
