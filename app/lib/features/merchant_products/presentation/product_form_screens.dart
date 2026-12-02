import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_form.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_store_gate.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m/:tenantCode/products/new`. Creates a DRAFT; on a confirmed success it
/// opens the new product's details. On failure the form keeps its values.
class MerchantProductCreateScreen extends ConsumerWidget {
  const MerchantProductCreateScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return MerchantStoreGate(
      tenantCode: tenantCode,
      title: l10n.merchantProductCreateTitle,
      builder: (_) {
        final state = ref.watch(merchantProductCreateProvider(tenantCode));
        if (state.status == ProductCreateStatus.accessRevoked) {
          goRevoked(context);
          return Scaffold(
            appBar: AppBar(title: Text(l10n.merchantProductCreateTitle)),
            body: LoadingView(label: l10n.merchantProductsLoading),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.merchantProductCreateTitle),
            leading: BackButton(
              onPressed: () =>
                  context.go(AppRoutes.merchantProductsPath(tenantCode)),
            ),
          ),
          body: ProductForm(
            tenantCode: tenantCode,
            submitLabel: l10n.merchantProductCreateSubmit,
            onSubmit: ref
                .read(merchantProductCreateProvider(tenantCode).notifier)
                .create,
            onDone: (product) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.merchantProductCreated)),
              );
              if (product != null) {
                context.go(
                  AppRoutes.merchantProductPath(tenantCode, product.id),
                );
              }
            },
          ),
        );
      },
    );
  }
}

/// Edit form, pushed over the details screen (DRAFT only). It pops with
/// `true` after the API confirmed the change.
class MerchantProductEditScreen extends ConsumerWidget {
  const MerchantProductEditScreen({
    super.key,
    required this.tenantCode,
    required this.product,
  });

  final String tenantCode;
  final MerchantProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ref0 = ProductRef(tenantCode, product.id);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantProductEditTitle)),
      body: ProductForm(
        tenantCode: tenantCode,
        initial: product,
        submitLabel: l10n.merchantProductSaveSubmit,
        onSubmit: (input) async {
          final result = await ref
              .read(merchantProductProvider(ref0).notifier)
              .update(input);
          if (result.failure?.kind == ProductFailureKind.accessRevoked &&
              context.mounted) {
            Navigator.of(context).pop(false);
          }
          return result;
        },
        onDone: (_) => Navigator.of(context).pop(true),
      ),
    );
  }
}
