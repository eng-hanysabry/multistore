import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_error_view.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/paged_list_view.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/price_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// M1D: server-side search via the public products endpoint's `q` parameter.
/// Debounced, capped at the contract's maxLength 100, no empty-query
/// requests; a query change is a new provider instance, so stale results of
/// the previous query are discarded and cursors are never shared between
/// queries. No client-side filtering, no automatic 429 retry.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  ConsumerState<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends ConsumerState<SearchScreen> {
  static const debounce = Duration(milliseconds: 400);
  static const maxQueryLength = 100; // contract: q maxLength 100

  final _controller = TextEditingController();
  Timer? _debounceTimer;
  String _query = '';

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!mounted) return;
      setState(() => _query = value.trim());
    });
  }

  /// Applies the debounced query immediately (tests and keyboard submit).
  void submitNow() {
    _debounceTimer?.cancel();
    setState(() => _query = _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.searchTitle)),
      body: Padding(
        padding: screenPadding(),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              decoration: InputDecoration(hintText: l10n.searchHint),
              inputFormatters: [
                LengthLimitingTextInputFormatter(maxQueryLength),
              ],
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (_) => submitNow(),
            ),
            const SizedBox(height: Spacing.sm),
            Expanded(child: _results(l10n)),
          ],
        ),
      ),
    );
  }

  Widget _results(AppLocalizations l10n) {
    if (_query.isEmpty) {
      // No request is sent for an empty query (M1D).
      return EmptyView(title: l10n.searchIdle);
    }
    final args = ProductsArgs(
      tenantCode: widget.tenantCode,
      filter: ProductsFilter(q: _query),
    );
    final state = ref.watch(productsProvider(args));
    final notifier = ref.read(productsProvider(args).notifier);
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
          children: [EmptyView(title: l10n.searchEmpty)],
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
        onTap: () => context.push(
          AppRoutes.productDetailsPath(widget.tenantCode, product.id),
        ),
      ),
    );
  }
}
