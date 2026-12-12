import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';
import 'package:multistore_app/features/favorites/presentation/favorites_providers.dart';
import 'package:multistore_app/features/favorites/presentation/widgets/favorite_button.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Customer favorites screen (M3). The route guard already sends guests to
/// Login; this screen still renders a login prompt if the session becomes
/// guest while it is open (logout/revocation), instead of showing any
/// customer data.
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.favoritesTitle)),
      body: switch (session.status) {
        SessionStatus.restoring => const LoadingView(),
        // A Merchant session has no Customer favorites: it sees the same
        // sign-in prompt as a guest and no Customer request is made.
        SessionStatus.guest ||
        SessionStatus.merchant ||
        SessionStatus.superAdmin => _guestPrompt(context, l10n),
        SessionStatus.customer => _list(context, ref, l10n),
      },
    );
  }

  Widget _guestPrompt(BuildContext context, AppLocalizations l10n) {
    return EmptyView(title: l10n.favoritesLoginPrompt, message: null);
  }

  Widget _list(BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    final state = ref.watch(favoritesProvider(tenantCode));
    final notifier = ref.read(favoritesProvider(tenantCode).notifier);
    final list = state.list;
    if (list.initialLoading) return const LoadingView();
    final error = list.error;
    if (error != null) {
      return catalogErrorView(context, error, onRetry: notifier.refresh);
    }
    if (list.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [EmptyView(title: l10n.favoritesEmpty)],
        ),
      );
    }
    return PagedListView<FavoriteEntry>(
      state: list,
      onRefresh: notifier.refresh,
      onLoadMore: notifier.loadMore,
      retryLabel: l10n.retry,
      errorText: (e) =>
          e is AppError ? favoriteErrorMessage(l10n, e) : l10n.errorGeneric,
      itemBuilder: (context, entry) => ListTile(
        key: Key('favoriteItem_${entry.productId}'),
        title: Text(entry.name),
        subtitle: PriceText(
          amount: entry.priceAmount,
          currency: entry.priceCurrency,
        ),
        trailing: FavoriteButton(
          tenantCode: tenantCode,
          productId: entry.productId,
        ),
        onTap: () => context.push(
          AppRoutes.productDetailsPath(tenantCode, entry.productId),
        ),
      ),
    );
  }
}
