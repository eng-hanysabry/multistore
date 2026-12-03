import 'package:multistore_app/core/error/app_error.dart';

/// What went wrong, in business terms, for a Merchant contact operation.
enum ContactFailureKind {
  validation,
  accessRevoked,
  network,
  rateLimited,
  unauthorized,
  invalidData,

  /// The save was superseded (store or session changed); never shown.
  cancelled,
  unexpected,
}

class ContactFailure {
  const ContactFailure(this.kind, {this.retryAfter});

  final ContactFailureKind kind;
  final Duration? retryAfter;

  /// The server may or may not have applied the save. PATCH replaces the full
  /// object, so repeating it is harmless, but a reload shows the truth.
  bool get outcomeUnknown =>
      kind == ContactFailureKind.network ||
      kind == ContactFailureKind.unexpected ||
      kind == ContactFailureKind.invalidData;

  @override
  String toString() => 'ContactFailure($kind)';
}

/// Maps a transport/API [error]. Access loss is decided by the caller through
/// the shared tenant helper BEFORE this runs.
ContactFailure contactFailureFrom(AppError error) {
  switch (error) {
    case ConnectionError() || TimeoutError():
      return const ContactFailure(ContactFailureKind.network);
    case RateLimitError(:final retryAfter):
      return ContactFailure(
        ContactFailureKind.rateLimited,
        retryAfter: retryAfter,
      );
    case InvalidDataError():
      return const ContactFailure(ContactFailureKind.invalidData);
    case ApiError():
      if (error.isUnauthorized) {
        return const ContactFailure(ContactFailureKind.unauthorized);
      }
      if (error.code == 'VALIDATION' || error.status == 400) {
        return const ContactFailure(ContactFailureKind.validation);
      }
      return const ContactFailure(ContactFailureKind.unexpected);
    case UnexpectedError():
      return const ContactFailure(ContactFailureKind.unexpected);
  }
}
