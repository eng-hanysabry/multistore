import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/favorites/presentation/favorites_providers.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized favorites error text (M3). Kept local to the feature; the
/// catalog error view stays untouched.
String favoriteErrorMessage(AppLocalizations l10n, AppError error) {
  return switch (error) {
    ConnectionError() => l10n.errorConnection,
    TimeoutError() => l10n.errorTimeout,
    _ => l10n.errorGeneric,
  };
}

/// Add/remove favorite button (M3), shared by product cards, product
/// details and the favorites screen so every surface shows the same state.
///
/// - Customer: reflects the shared favorites state; the tap is confirmed by
///   the server before the icon changes, and a failure shows a snackbar
///   without any fake success. Re-tapping while a request is in flight is
///   disabled.
/// - Guest: never calls the API; the tap opens Login with the current
///   location as `from`, keeping the tenant context (D8).
class FavoriteButton extends ConsumerWidget {
  const FavoriteButton({
    super.key,
    required this.tenantCode,
    required this.productId,
  });

  final String tenantCode;
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (!session.isCustomer) {
      return IconButton(
        key: Key('favoriteButton_$productId'),
        tooltip: l10n.favoriteAdd,
        icon: const Icon(Icons.favorite_border),
        onPressed: () {
          final from = GoRouterState.of(context).uri.toString();
          context.push(AppRoutes.loginPath(tenantCode, from: from));
        },
      );
    }
    final favorites = ref.watch(favoritesProvider(tenantCode));
    final isFavorite = favorites.favoriteIds.contains(productId);
    final pending = favorites.pendingToggles.contains(productId);
    return IconButton(
      key: Key('favoriteButton_$productId'),
      tooltip: isFavorite ? l10n.favoriteRemove : l10n.favoriteAdd,
      icon: pending
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
      onPressed: pending
          ? null
          : () async {
              try {
                await ref
                    .read(favoritesProvider(tenantCode).notifier)
                    .toggleFavorite(productId);
              } on AppError catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(favoriteErrorMessage(l10n, e))),
                  );
                }
              }
            },
    );
  }
}
