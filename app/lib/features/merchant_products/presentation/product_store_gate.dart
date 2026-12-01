import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Navigates to store selection once access loss is confirmed. The notifier
/// never navigates; the screen does.
void goRevoked(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    context.go(AppRoutes.merchantStoresRevokedPath);
  });
}

/// The M2 screen preamble, shared by the product screens: Loading (never
/// Access Denied) while the session restores, Access Denied for a non-Merchant
/// session, and the child only once the backend-listed tenant list confirms
/// the store.
class MerchantStoreGate extends ConsumerWidget {
  const MerchantStoreGate({
    super.key,
    required this.tenantCode,
    required this.title,
    required this.builder,
  });

  final String tenantCode;
  final String title;
  final Widget Function(BuildContext context) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    Widget loading() => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: LoadingView(label: l10n.merchantProductsLoading),
    );
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) return loading();
    if (!session.isMerchant) {
      return MerchantAccessDeniedView(
        onBack: () => context.go(AppRoutes.entry),
      );
    }
    final store = ref.watch(merchantStoreProvider(tenantCode));
    switch (store.status) {
      case MerchantStoreStatus.denied:
        return MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        );
      case MerchantStoreStatus.loading:
        return loading();
      case MerchantStoreStatus.notFound:
        return MerchantStoreUnavailableView(
          onBackToStores: () => context.go(AppRoutes.merchantStores),
        );
      case MerchantStoreStatus.error:
        final error = store.error ?? const UnexpectedError();
        if (isTenantAccessLoss(error)) {
          goRevoked(context);
          return loading();
        }
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ErrorView(
            message: merchantErrorText(l10n, error),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantStoreStatus.ready:
        return builder(context);
    }
  }
}
