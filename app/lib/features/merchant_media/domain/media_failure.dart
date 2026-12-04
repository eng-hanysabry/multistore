import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for a product image operation.
enum MediaFailureKind {
  /// 400 VALIDATION (malformed request).
  validation,

  /// 400 INVALID_IMAGE: the file is not a decodable image.
  invalidImage,

  /// 415 UNSUPPORTED_MEDIA_TYPE.
  unsupportedType,

  /// 413 PAYLOAD_TOO_LARGE (over 5 MB).
  tooLarge,

  /// 400 DIMENSIONS_TOO_LARGE (over 4000 px).
  dimensionsTooLarge,

  /// 409 MEDIA_ON_PUBLISHED_PRODUCT: unpublish first.
  mediaOnPublished,

  /// 409 BRANDING_REQUIRED (IP-7 M7): the store has no branding record yet,
  /// so a logo cannot be attached. Save the branding first.
  brandingRequired,

  /// 409 IDEMPOTENCY_CONFLICT.
  idempotencyConflict,

  /// 500 STORAGE_FAILURE: nothing was stored, retry is safe.
  storageFailure,

  /// 404: the product or the image does not exist.
  notFound,

  /// Access to the store was lost (confirmed by the shared tenant helper).
  accessRevoked,

  /// No connection or timeout: the outcome of a write is unknown.
  network,

  /// 429.
  rateLimited,

  /// 401 that survived the shared refresh/logout path.
  unauthorized,

  /// The success body did not match the contract.
  invalidData,

  /// The user cancelled while the request was in flight: the outcome is
  /// unknown until the list is reloaded.
  cancelled,

  unexpected,
}

class MediaFailure {
  const MediaFailure(this.kind, {this.retryAfter});

  final MediaFailureKind kind;
  final Duration? retryAfter;

  /// The server may or may not have applied the write: retry with the SAME
  /// idempotency key (or reload first).
  bool get outcomeUnknown =>
      kind == MediaFailureKind.network ||
      kind == MediaFailureKind.unexpected ||
      kind == MediaFailureKind.invalidData ||
      kind == MediaFailureKind.cancelled;

  /// The file itself was refused: sending the same file again cannot work.
  bool get fileRefused =>
      kind == MediaFailureKind.invalidImage ||
      kind == MediaFailureKind.unsupportedType ||
      kind == MediaFailureKind.tooLarge ||
      kind == MediaFailureKind.dimensionsTooLarge;

  /// The server answered definitively: the idempotency key must not be reused.
  bool get definitive =>
      !outcomeUnknown && kind != MediaFailureKind.rateLimited;

  /// The server state differs from what the screen showed: reload.
  bool get needsReload =>
      kind == MediaFailureKind.mediaOnPublished ||
      kind == MediaFailureKind.notFound ||
      kind == MediaFailureKind.cancelled;

  /// The product itself is stale on screen (for example it was published
  /// meanwhile): the product screen must reload too.
  bool get productStale =>
      kind == MediaFailureKind.mediaOnPublished ||
      kind == MediaFailureKind.notFound;

  @override
  String toString() => 'MediaFailure($kind)';
}

/// Maps a transport/API [error]. Tenant access loss (403, tenant-level 404) is
/// decided by the caller through the shared tenant helper BEFORE this runs; a
/// 404 reaching here is a missing product or image. [cancelled] marks a
/// request the user cancelled.
MediaFailure mediaFailureFrom(AppError error, {bool cancelled = false}) {
  if (cancelled) return const MediaFailure(MediaFailureKind.cancelled);
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const MediaFailure(MediaFailureKind.network);
    case RateLimitError(:final retryAfter):
      return MediaFailure(MediaFailureKind.rateLimited, retryAfter: retryAfter);
    case InvalidDataError():
      return const MediaFailure(MediaFailureKind.invalidData);
    case ApiError():
      if (error.isUnauthorized) {
        return const MediaFailure(MediaFailureKind.unauthorized);
      }
      switch (error.code) {
        case 'VALIDATION':
          return const MediaFailure(MediaFailureKind.validation);
        case 'INVALID_IMAGE':
          return const MediaFailure(MediaFailureKind.invalidImage);
        case 'UNSUPPORTED_MEDIA_TYPE':
          return const MediaFailure(MediaFailureKind.unsupportedType);
        case 'PAYLOAD_TOO_LARGE':
          return const MediaFailure(MediaFailureKind.tooLarge);
        case 'DIMENSIONS_TOO_LARGE':
          return const MediaFailure(MediaFailureKind.dimensionsTooLarge);
        case 'MEDIA_ON_PUBLISHED_PRODUCT':
          return const MediaFailure(MediaFailureKind.mediaOnPublished);
        case 'BRANDING_REQUIRED':
          return const MediaFailure(MediaFailureKind.brandingRequired);
        case 'IDEMPOTENCY_CONFLICT':
          return const MediaFailure(MediaFailureKind.idempotencyConflict);
        case 'STORAGE_FAILURE':
          return const MediaFailure(MediaFailureKind.storageFailure);
        case 'NOT_FOUND':
          return const MediaFailure(MediaFailureKind.notFound);
      }
      // Gateways and the multipart parser answer without the API envelope.
      switch (error.status) {
        case 413:
          return const MediaFailure(MediaFailureKind.tooLarge);
        case 415:
          return const MediaFailure(MediaFailureKind.unsupportedType);
        case 400:
          return const MediaFailure(MediaFailureKind.validation);
        case 404:
          return const MediaFailure(MediaFailureKind.notFound);
      }
      return const MediaFailure(MediaFailureKind.unexpected);
    case UnexpectedError():
      return const MediaFailure(MediaFailureKind.unexpected);
  }
}
