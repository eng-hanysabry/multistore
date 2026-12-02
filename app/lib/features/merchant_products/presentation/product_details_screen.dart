import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_form_screens.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_store_gate.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m/:tenantCode/products/:id`. The status shown always comes from a
/// backend response; actions follow the status (DRAFT: edit, delete,
/// publish; PUBLISHED: unpublish) and no success is shown before the API
/// confirmed it.
class MerchantProductDetailsScreen extends ConsumerWidget {
  const MerchantProductDetailsScreen({
    super.key,
    required this.tenantCode,
    required this.productId,
  });

  final String tenantCode;
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return MerchantStoreGate(
      tenantCode: tenantCode,
      title: l10n.merchantProductDetailsTitle,
      builder: (_) => _DetailsBody(
        tenantCode: tenantCode,
        ref0: ProductRef(tenantCode, productId),
      ),
    );
  }
}

class _DetailsBody extends ConsumerWidget {
  const _DetailsBody({required this.tenantCode, required this.ref0});

  final String tenantCode;
  final ProductRef ref0;

  void _back(BuildContext context) =>
      context.go(AppRoutes.merchantProductsPath(tenantCode));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantProductProvider(ref0));
    final notifier = ref.read(merchantProductProvider(ref0).notifier);
    AppBar bar() => AppBar(
      title: Text(l10n.merchantProductDetailsTitle),
      leading: BackButton(onPressed: () => _back(context)),
    );
    switch (state.status) {
      case ProductDetailStatus.accessRevoked:
        goRevoked(context);
        return Scaffold(
          appBar: bar(),
          body: LoadingView(label: l10n.merchantProductDetailsLoading),
        );
      case ProductDetailStatus.idle || ProductDetailStatus.loading:
        return Scaffold(
          appBar: bar(),
          body: LoadingView(label: l10n.merchantProductDetailsLoading),
        );
      case ProductDetailStatus.deleted:
        // Navigation happens in the delete handler; this frame is transient.
        return Scaffold(
          appBar: bar(),
          body: LoadingView(label: l10n.merchantProductDetailsLoading),
        );
      case ProductDetailStatus.error:
        final failure =
            state.failure ??
            const ProductFailure(ProductFailureKind.unexpected);
        return Scaffold(
          appBar: bar(),
          body: ErrorView(
            key: const Key('productDetailsError'),
            message: productFailureText(l10n, failure),
            retryLabel: l10n.retry,
            onRetry: notifier.load,
          ),
        );
      case ProductDetailStatus.ready:
        return _ready(context, ref, l10n, state, notifier);
    }
  }

  Widget _ready(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    ProductDetailState state,
    MerchantProductNotifier notifier,
  ) {
    final p = state.product!;
    final categories = ref.watch(merchantCategoriesProvider(tenantCode));
    final String categoryText;
    if (p.categoryId == null) {
      categoryText = l10n.merchantProductNoCategory;
    } else {
      final match = categories.categories
          .where((c) => c.id == p.categoryId)
          .firstOrNull;
      categoryText = match == null
          ? l10n.merchantProductCategoryUnknown
          : isolateBidi(match.name);
    }
    final price = p.priceAmount == null || p.priceCurrency == null
        ? l10n.merchantProductNoPrice
        : l10n.merchantProductPriceValue(p.priceAmount!, p.priceCurrency!);
    final mediaKey = MediaRef(tenantCode, p.id);
    final media = ref.watch(merchantMediaProvider(mediaKey));
    // Another write (image or product) is running: product actions wait.
    final busy = state.busy || media.busy;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.merchantProductDetailsTitle),
        leading: BackButton(onPressed: () => _back(context)),
      ),
      body: RefreshIndicator(
        onRefresh: notifier.load,
        child: ListView(
          key: const Key('productDetails'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.all(16),
          children: [
            Text(
              isolateBidi(p.name),
              key: const Key('productDetailName'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Chip(
              key: const Key('productDetailStatus'),
              label: Text(productStatusText(l10n, p.status)),
            ),
            const SizedBox(height: 16),
            _row(
              l10n.merchantProductDetailsDescription,
              p.description == null
                  ? l10n.merchantProductNoDescription
                  : isolateBidi(p.description!),
              const Key('productDetailDescription'),
            ),
            _row(
              l10n.merchantProductDetailsCategory,
              categoryText,
              const Key('productDetailCategory'),
            ),
            _row(
              l10n.merchantProductDetailsPrice,
              price,
              const Key('productDetailPrice'),
            ),
            if (p.publishedAt != null)
              _row(
                l10n.merchantProductDetailsPublished,
                formatProductDate(p.publishedAt!),
                const Key('productDetailPublishedAt'),
              ),
            if (p.createdAt != null)
              _row(
                l10n.merchantProductDetailsCreated,
                formatProductDate(p.createdAt!),
                const Key('productDetailCreatedAt'),
              ),
            if (p.updatedAt != null)
              _row(
                l10n.merchantProductDetailsUpdated,
                formatProductDate(p.updatedAt!),
                const Key('productDetailUpdatedAt'),
              ),
            const SizedBox(height: 16),
            ProductMediaSection(
              tenantCode: tenantCode,
              productId: p.id,
              editable: p.canEdit,
              locked: state.busy,
              onChanged: notifier.refreshQuietly,
              onProductStale: notifier.refreshQuietly,
            ),
            const SizedBox(height: 16),
            if (state.busy) const LinearProgressIndicator(),
            if (p.canPublish &&
                media.status == MerchantMediaStatus.ready &&
                media.items.isEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 8),
                child: Text(
                  l10n.merchantProductPublishNeedsImage,
                  key: const Key('productPublishNeedsImage'),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (p.canEdit)
                  OutlinedButton(
                    key: const Key('productActionEdit'),
                    onPressed: busy ? null : () => _edit(context, p),
                    child: Text(l10n.merchantProductEdit),
                  ),
                if (p.canPublish)
                  FilledButton(
                    key: const Key('productActionPublish'),
                    onPressed: busy
                        ? null
                        : () => _publish(context, l10n, notifier),
                    child: Text(l10n.merchantProductPublish),
                  ),
                if (p.canUnpublish)
                  FilledButton(
                    key: const Key('productActionUnpublish'),
                    onPressed: busy
                        ? null
                        : () => _unpublish(context, l10n, notifier, p),
                    child: Text(l10n.merchantProductUnpublish),
                  ),
                if (p.canDelete)
                  TextButton(
                    key: const Key('productActionDelete'),
                    onPressed: busy
                        ? null
                        : () => _delete(context, l10n, notifier, p),
                    child: Text(l10n.merchantProductDelete),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, Key key) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        Text(value, key: key),
      ],
    ),
  );

  Future<void> _edit(BuildContext context, MerchantProduct p) async {
    final l10n = AppLocalizations.of(context);
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            MerchantProductEditScreen(tenantCode: tenantCode, product: p),
      ),
    );
    if (saved == true && context.mounted) {
      _snack(context, l10n.merchantProductUpdated);
    }
  }

  Future<void> _publish(
    BuildContext context,
    AppLocalizations l10n,
    MerchantProductNotifier notifier,
  ) async {
    final result = await notifier.publish();
    if (!context.mounted) return;
    _report(context, l10n, result, l10n.merchantProductPublished);
  }

  Future<void> _unpublish(
    BuildContext context,
    AppLocalizations l10n,
    MerchantProductNotifier notifier,
    MerchantProduct p,
  ) async {
    final ok = await _confirm(
      context,
      title: l10n.merchantProductUnpublishConfirmTitle,
      message: l10n.merchantProductUnpublishConfirmMessage(isolateBidi(p.name)),
      confirmLabel: l10n.merchantProductUnpublish,
      confirmKey: const Key('productConfirmUnpublish'),
      l10n: l10n,
    );
    if (!ok || !context.mounted) return;
    final result = await notifier.unpublish();
    if (!context.mounted) return;
    _report(context, l10n, result, l10n.merchantProductUnpublished);
  }

  Future<void> _delete(
    BuildContext context,
    AppLocalizations l10n,
    MerchantProductNotifier notifier,
    MerchantProduct p,
  ) async {
    final ok = await _confirm(
      context,
      title: l10n.merchantProductDeleteConfirmTitle,
      message: l10n.merchantProductDeleteConfirmMessage(isolateBidi(p.name)),
      confirmLabel: l10n.merchantProductDelete,
      confirmKey: const Key('productConfirmDelete'),
      l10n: l10n,
    );
    if (!ok || !context.mounted) return;
    final result = await notifier.delete();
    if (!context.mounted) return;
    if (result.ok) {
      _snack(context, l10n.merchantProductDeleted);
      context.go(AppRoutes.merchantProductsPath(tenantCode));
      return;
    }
    _report(context, l10n, result, l10n.merchantProductDeleted);
  }

  /// Success text only after the API confirmed it; failures show their own
  /// localized reason. An ignored duplicate tap says nothing.
  void _report(
    BuildContext context,
    AppLocalizations l10n,
    ProductActionResult result,
    String successText,
  ) {
    if (result.ignored) return;
    if (result.ok) {
      _snack(context, successText);
    } else if (result.failure != null &&
        result.failure!.kind != ProductFailureKind.accessRevoked) {
      _snack(
        context,
        productFailureText(l10n, result.failure!),
        key: const Key('productFailureSnack'),
      );
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required Key confirmKey,
    required AppLocalizations l10n,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            key: const Key('productConfirmCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.merchantProductCancel),
          ),
          FilledButton(
            key: confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  void _snack(BuildContext context, String text, {Key? key}) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(key: key, content: Text(text)));
  }
}
