import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Maps auth-flow failures to localized, non-enumerating text (B3/B4/B9).
/// API codes come from auth-error.filter.ts; anything unknown stays generic.
/// Never includes server `message` details beyond the documented safe ones,
/// and never any token or account-existence hint.
String authErrorText(AppLocalizations l10n, AppError error) {
  return switch (error) {
    ConnectionError() => l10n.errorConnection,
    TimeoutError() => l10n.errorTimeout,
    RateLimitError(:final retryAfter) =>
      retryAfter == null
          ? l10n.rateLimitedTitle
          : l10n.rateLimitedWait(retryAfter.inSeconds),
    ApiError(:final code) => switch (code) {
      'INVALID_CREDENTIALS' => l10n.authInvalidCredentials,
      'EMAIL_NOT_VERIFIED' => l10n.authEmailNotVerified,
      'CODE_INVALID' => l10n.authCodeInvalidError,
      'CODE_EXPIRED' => l10n.authCodeExpired,
      'CODE_TOO_MANY_ATTEMPTS' => l10n.authCodeTooManyAttempts,
      'RESEND_COOLDOWN' => l10n.authResendCooldown(60),
      'DAILY_CODE_CAP' => l10n.authDailyCodeCap,
      _ => l10n.errorGeneric,
    },
    _ => l10n.errorGeneric,
  };
}
