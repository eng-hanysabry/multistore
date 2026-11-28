import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Maps a typed [AppError] to a localized message (4.5 rule 5: translation
/// lives in ARB, keyed by machine-readable type/code).
String errorMessage(AppLocalizations l10n, AppError error) {
  return switch (error) {
    ConnectionError() => l10n.errorConnection,
    TimeoutError() => l10n.errorTimeout,
    _ => l10n.errorGeneric,
  };
}

/// Standard paged-screen error view: 429 shows the server-provided wait with
/// a manual retry; 404 shows the given not-found content (a store that does
/// not resolve, or an unavailable product) without any existence detail;
/// anything else is a generic error with retry. No automatic retries.
Widget catalogErrorView(
  BuildContext context,
  AppError error, {
  required VoidCallback onRetry,
  String? notFoundTitle,
  String? notFoundMessage,
  VoidCallback? onNotFoundBack,
}) {
  final l10n = AppLocalizations.of(context);
  if (error is RateLimitError) {
    return RateLimitView(
      title: l10n.rateLimitedTitle,
      waitLabel: l10n.rateLimitedWait,
      retryLabel: l10n.retry,
      waitSeconds: error.retryAfter?.inSeconds,
      onRetry: onRetry,
    );
  }
  if (error is ApiError && error.isNotFound) {
    return NotFoundView(
      title: notFoundTitle ?? l10n.storeNotFoundTitle,
      message: notFoundMessage ?? l10n.storeNotFoundMessage,
      backLabel: l10n.back,
      onBack: onNotFoundBack ?? () => context.go(AppRoutes.entry),
    );
  }
  return ErrorView(
    message: errorMessage(l10n, error),
    retryLabel: l10n.retry,
    onRetry: onRetry,
  );
}
