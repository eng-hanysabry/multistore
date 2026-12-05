import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';
import 'package:multistore_app/features/merchant_access/presentation/merchant_access_views.dart';
import 'package:multistore_app/features/merchant_access/presentation/merchant_error_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m/stores` (IP-7 M1 §6): only the stores the backend listed, with
/// loading, success, empty, error and retry states. `access=revoked` (or a
/// 403/404 on reload) shows the membership-loss banner above the list.
/// IP-7 M8 (F-6): a still-restoring session shows loading, never a
/// temporary Access Denied.
class StoreSelectionScreen extends ConsumerWidget {
  const StoreSelectionScreen({super.key, this.accessRevoked = false});

  /// Set by the route when the user arrives after losing access.
  final bool accessRevoked;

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
    final revoked = accessRevoked || tenants.accessRevoked;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
      body: switch (tenants.status) {
        MerchantTenantsStatus.denied => MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        ),
        MerchantTenantsStatus.loading => LoadingView(
          label: l10n.merchantLoading,
        ),
        MerchantTenantsStatus.error => ErrorView(
          message: merchantErrorText(
            l10n,
            tenants.error ?? const UnexpectedError(),
          ),
          retryLabel: l10n.retry,
          onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
        ),
        MerchantTenantsStatus.ready => _list(context, ref, l10n, revoked),
      },
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    bool revoked,
  ) {
    final tenants = ref.watch(merchantTenantsProvider).tenants;
    if (tenants.isEmpty) {
      return Column(
        children: [
          if (revoked) const MerchantRevokedBanner(),
          Expanded(
            child: EmptyView(
              key: const Key('merchantStoresEmpty'),
              title: l10n.merchantStoresEmptyTitle,
              message: l10n.merchantStoresEmptyMessage,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (revoked) const MerchantRevokedBanner(),
        Padding(
          padding: screenPadding(),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(l10n.merchantStoresHint),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: ref.read(merchantTenantsProvider.notifier).refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                for (final tenant in tenants)
                  ListTile(
                    key: Key('merchantStoreTile_${tenant.tenantCode}'),
                    title: Text(tenant.name),
                    subtitle: Text(l10n.merchantStoreCode(tenant.tenantCode)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go(
                      AppRoutes.merchantStorePath(tenant.tenantCode),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
