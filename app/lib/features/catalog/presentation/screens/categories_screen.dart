import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_error_view.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/paged_list_view.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// M1B: published categories of the route's tenant, with loading / success /
/// empty / error / 429 states. An unknown tenant surfaces here as the
/// 404-safe store-not-found state (no existence detail).
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(categoriesProvider(tenantCode));
    final notifier = ref.read(categoriesProvider(tenantCode).notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.categoriesTitle)),
      body: _body(context, l10n, state, notifier),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    PagedState<Category> state,
    CategoriesNotifier notifier,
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
          children: [EmptyView(title: l10n.categoriesEmpty)],
        ),
      );
    }
    return PagedListView<Category>(
      state: state,
      onRefresh: notifier.refresh,
      onLoadMore: notifier.loadMore,
      retryLabel: l10n.retry,
      errorText: (e) =>
          e is AppError ? errorMessage(l10n, e) : l10n.errorGeneric,
      itemBuilder: (context, category) => ListTile(
        title: Text(category.name),
        trailing: const Icon(Icons.arrow_forward),
        onTap: () => context.push(
          AppRoutes.productsPath(tenantCode, categoryId: category.id),
        ),
      ),
    );
  }
}
