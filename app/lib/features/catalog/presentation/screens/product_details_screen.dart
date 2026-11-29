import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/app_network_image.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/features/catalog/domain/catalog_models.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_error_view.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';
import 'package:multistore_app/features/catalog/presentation/widgets/price_text.dart';
import 'package:multistore_app/features/favorites/favorites.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Resolves the product's D3 `imageUrl` against the configured API base URL
/// (M1F): relative contract paths keep the base's path prefix via [Uri]
/// resolution; absolute URLs are accepted only on the API origin. Returns
/// null for unresolvable or foreign URLs (empty-image state, never a fetch).
String? resolveProductImageUrl(String apiBaseUrl, String? imageUrl) {
  if (imageUrl == null) return null;
  final base = Uri.tryParse(apiBaseUrl);
  if (base == null) return null;
  return resolveImageUrl(base, imageUrl)?.toString();
}

/// M1E: product details with exactly the fields the API provides. A draft,
/// other-tenant or unknown product is the server's 404, shown as a
/// not-available state (no existence detail). The image never blocks the
/// details (M1F).
class ProductDetailsScreen extends ConsumerWidget {
  const ProductDetailsScreen({
    super.key,
    required this.tenantCode,
    required this.productId,
  });

  final String tenantCode;
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final asyncProduct = ref.watch(
      productProvider((tenantCode: tenantCode, productId: productId)),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.productsTitle),
        actions: [FavoriteButton(tenantCode: tenantCode, productId: productId)],
      ),
      body: switch (asyncProduct) {
        AsyncLoading() => const LoadingView(),
        AsyncError(:final error) => catalogErrorView(
          context,
          error is AppError ? error : const UnexpectedError(),
          onRetry: () => ref.invalidate(
            productProvider((tenantCode: tenantCode, productId: productId)),
          ),
          notFoundTitle: l10n.productNotFoundTitle,
          notFoundMessage: null,
          onNotFoundBack: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.productsPath(tenantCode));
            }
          },
        ),
        AsyncData(:final value) => _details(context, ref, l10n, value),
      },
    );
  }

  Widget _details(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Product product,
  ) {
    final environment = ref.watch(environmentProvider);
    final imageUrl = resolveProductImageUrl(
      environment.apiBaseUrl,
      product.imageUrl,
    );
    return RefreshIndicator(
      onRefresh: () => ref.refresh(
        productProvider((tenantCode: tenantCode, productId: productId)).future,
      ),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: screenPadding(),
        children: [
          SizedBox(
            height: 240,
            width: double.infinity,
            child: AppNetworkImage(
              url: imageUrl,
              errorLabel: l10n.imageUnavailable,
            ),
          ),
          const SizedBox(height: Spacing.md),
          Text(product.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Spacing.sm),
          PriceText(
            amount: product.priceAmount,
            currency: product.priceCurrency,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (product.description != null &&
              product.description!.isNotEmpty) ...[
            const SizedBox(height: Spacing.md),
            Text(product.description!),
          ],
        ],
      ),
    );
  }
}
