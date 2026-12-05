import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';
import 'package:multistore_app/features/merchant_access/presentation/merchant_access_views.dart';
import 'package:multistore_app/features/merchant_access/presentation/merchant_error_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m` entry (IP-7 M1 §6): resolves what a signed-in merchant sees next. One
/// store opens it directly, several go to store selection, none shows a
/// localized empty state. A Customer session gets Access Denied and makes no
/// Merchant request at all. IP-7 M8 (F-6): a still-restoring session shows
/// loading, never a temporary Access Denied.
class MerchantEntryScreen extends ConsumerWidget {
  const MerchantEntryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
        body: LoadingView(label: l10n.merchantLoading),
      );
    }
    if (session.isCustomer) {
      return MerchantAccessDeniedView(
        onBack: () => context.go(AppRoutes.entry),
      );
    }
    final tenants = ref.watch(merchantTenantsProvider);
    switch (tenants.status) {
      case MerchantTenantsStatus.denied:
        return MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        );
      case MerchantTenantsStatus.loading:
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
          body: LoadingView(label: l10n.merchantLoading),
        );
      case MerchantTenantsStatus.error:
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
          body: ErrorView(
            message: merchantErrorText(
              l10n,
              tenants.error ?? const UnexpectedError(),
            ),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantTenantsStatus.ready:
        if (tenants.tenants.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
            body: EmptyView(
              key: const Key('merchantStoresEmpty'),
              title: l10n.merchantStoresEmptyTitle,
              message: l10n.merchantStoresEmptyMessage,
            ),
          );
        }
        // Exactly one store: open it. Several: let the merchant choose.
        final target = tenants.tenants.length == 1
            ? AppRoutes.merchantStorePath(tenants.tenants.single.tenantCode)
            : AppRoutes.merchantStores;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go(target);
        });
        return Scaffold(body: LoadingView(label: l10n.merchantLoading));
    }
  }
}
