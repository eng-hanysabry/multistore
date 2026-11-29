import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_error_view.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/paged_list_view.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/price_text.dart';
import 'package:multistore_app/features/favorites/favorites.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// M1C: published products with cursor pagination, optional category filter,
/// load more and pull-to-refresh. Filter changes are a new provider instance:
/// the cursor resets and stale results are discarded by disposal (M1C).
class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key, required this.tenantCode, this.categoryId});

  final String tenantCode;
  final String? categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final args = ProductsArgs(
      tenantCode: tenantCode,
      filter: ProductsFilter(categoryId: categoryId),
    );
    final state = ref.watch(productsProvider(args));
    final notifier = ref.read(productsProvider(args).notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.productsTitle)),
      body: _body(context, l10n, state, notifier),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    PagedState<Product> state,
    ProductsNotifier notifier,
  ) {
    if (state.initialLoading) return const LoadingView();
    final error = state.error;
    if (error != null) {
      return catalogErrorView(context, error, onRetry: notifier.refresh);
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [EmptyView(title: l10n.productsEmpty)],
        ),
      );
    }
    return PagedListView<Product>(
      state: state,
      onRefresh: notifier.refresh,
      onLoadMore: notifier.loadMore,
      retryLabel: l10n.retry,
      errorText: (e) =>
          e is AppError ? errorMessage(l10n, e) : l10n.errorGeneric,
      itemBuilder: (context, product) => ListTile(
        title: Text(product.name),
        subtitle: PriceText(
          amount: product.priceAmount,
          currency: product.priceCurrency,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FavoriteButton(tenantCode: tenantCode, productId: product.id),
            const Icon(Icons.arrow_forward),
          ],
        ),
        onTap: () =>
            context.push(AppRoutes.productDetailsPath(tenantCode, product.id)),
      ),
    );
  }
}
