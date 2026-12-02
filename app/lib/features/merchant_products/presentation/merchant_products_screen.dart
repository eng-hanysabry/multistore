import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_store_gate.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

enum _Filter { all, draft, published }

/// `/m/:tenantCode/products` (IP-7 M3). Search and the status filter are
/// LOCAL over the loaded list: the API has no search and no pagination.
class MerchantProductsScreen extends ConsumerWidget {
  const MerchantProductsScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return MerchantStoreGate(
      tenantCode: tenantCode,
      title: l10n.merchantProductsTitle,
      builder: (_) => _ProductsBody(tenantCode: tenantCode),
    );
  }
}

class _ProductsBody extends ConsumerStatefulWidget {
  const _ProductsBody({required this.tenantCode});

  final String tenantCode;

  @override
  ConsumerState<_ProductsBody> createState() => _ProductsBodyState();
}

class _ProductsBodyState extends ConsumerState<_ProductsBody> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MerchantProduct> _visible(List<MerchantProduct> all) {
    final q = _query.trim().toLowerCase();
    return all
        .where((p) {
          final okFilter = switch (_filter) {
            _Filter.all => true,
            _Filter.draft => p.isDraft,
            _Filter.published => p.isPublished,
          };
          return okFilter && (q.isEmpty || p.name.toLowerCase().contains(q));
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tenant = widget.tenantCode;
    final state = ref.watch(merchantProductsProvider(tenant));
    final notifier = ref.read(merchantProductsProvider(tenant).notifier);
    if (state.status == MerchantProductsStatus.accessRevoked) {
      goRevoked(context);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantProductsTitle)),
        body: LoadingView(label: l10n.merchantProductsLoading),
      );
    }
    final ready = state.status == MerchantProductsStatus.ready;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantProductsTitle)),
      floatingActionButton: ready
          ? FloatingActionButton.extended(
              key: const Key('productCreateButton'),
              onPressed: () =>
                  context.go(AppRoutes.merchantProductNewPath(tenant)),
              icon: const Icon(Icons.add),
              label: Text(l10n.merchantProductCreate),
            )
          : null,
      body: switch (state.status) {
        MerchantProductsStatus.idle || MerchantProductsStatus.loading =>
          LoadingView(label: l10n.merchantProductsLoading),
        MerchantProductsStatus.error => ErrorView(
          key: const Key('productsError'),
          message: productFailureText(
            l10n,
            state.failure ??
                const ProductFailure(ProductFailureKind.unexpected),
          ),
          retryLabel: l10n.retry,
          onRetry: notifier.load,
        ),
        MerchantProductsStatus.accessRevoked => const SizedBox.shrink(),
        MerchantProductsStatus.ready => _list(l10n, state, notifier),
      },
    );
  }

  Widget _list(
    AppLocalizations l10n,
    MerchantProductsState state,
    MerchantProductsNotifier notifier,
  ) {
    if (state.products.isEmpty) {
      return RefreshIndicator(
        onRefresh: notifier.load,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: EmptyView(
                key: const Key('productsEmpty'),
                title: l10n.merchantProductsEmptyTitle,
                message: l10n.merchantProductsEmptyMessage,
              ),
            ),
          ),
        ),
      );
    }
    final shown = _visible(state.products);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
          child: TextField(
            key: const Key('productsSearchField'),
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.merchantProductsSearchHint,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            children: [
              for (final f in _Filter.values)
                ChoiceChip(
                  key: Key('productsFilter_${f.name}'),
                  label: Text(switch (f) {
                    _Filter.all => l10n.merchantProductsFilterAll,
                    _Filter.draft => l10n.merchantProductsFilterDraft,
                    _Filter.published => l10n.merchantProductsFilterPublished,
                  }),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: notifier.load,
            child: shown.isEmpty
                ? ListView(
                    key: const Key('productsNoMatches'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.all(24),
                        child: Text(l10n.merchantProductsNoMatches),
                      ),
                    ],
                  )
                : ListView(
                    key: const Key('productsList'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsetsDirectional.only(bottom: 88),
                    children: [for (final p in shown) _tile(l10n, p)],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _tile(AppLocalizations l10n, MerchantProduct p) {
    final price = p.priceAmount == null || p.priceCurrency == null
        ? null
        : l10n.merchantProductPriceValue(p.priceAmount!, p.priceCurrency!);
    return ListTile(
      key: Key('productTile_${p.id}'),
      title: Text(isolateBidi(p.name)),
      subtitle: price == null ? null : Text(price),
      trailing: Chip(
        key: Key('productStatus_${p.id}'),
        label: Text(productStatusText(l10n, p.status)),
      ),
      onTap: () =>
          context.go(AppRoutes.merchantProductPath(widget.tenantCode, p.id)),
    );
  }
}
