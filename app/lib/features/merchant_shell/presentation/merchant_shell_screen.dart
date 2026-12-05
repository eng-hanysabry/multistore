import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart'
    show lostPickRecoveryProvider;
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m/:tenantCode` (IP-7 M1 §10): the initial Merchant shell. It shows the
/// store name, code, greeting, disabled future tiles, switch store and logout.
/// There is no dashboard API, so NO metric is invented: every tile is a
/// localized "Coming soon" placeholder.
///
/// The route parameter never grants access on its own: the store must be in
/// the list the backend returned. While the list loads (or reloads after a
/// switch) the shell shows loading and never the previous store.
///
/// IP-7 M8 (F-6): a still-restoring session shows loading, never a
/// temporary Access Denied; only a resolved non-Merchant session is denied.
class MerchantShellScreen extends ConsumerWidget {
  const MerchantShellScreen({super.key, required this.tenantCode});

  final String tenantCode;

  /// IP-7 M4: tells the user once about an image recovered after Android
  /// restarted the app (or that it could not be recovered). Only for the store
  /// the pick belongs to; the image itself waits on its product.
  void _maybeNotifyRecovery(BuildContext context, WidgetRef ref) {
    // Always the CURRENT state: the listener and the first build can both
    // schedule this, and only the first one finds the notice pending.
    final recovery = ref.read(lostPickRecoveryProvider);
    if (!recovery.noticePending) return;
    final pick = recovery.pick;
    if (pick != null && pick.context.tenantCode != tenantCode) return;
    final l10n = AppLocalizations.of(context);
    final recovered = ref.read(lostPickRecoveryProvider.notifier)
      ..noticeShown();
    if (pick == null) {
      recovered.consume();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.merchantMediaRecoveryFailed,
            key: const Key('mediaRecoveryFailedSnack'),
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n.merchantMediaRecoveredNotice,
          key: const Key('mediaRecoveredSnack'),
        ),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: l10n.merchantMediaRecoveredOpen,
          onPressed: () => context.go(
            AppRoutes.merchantProductPath(
              pick.context.tenantCode,
              pick.context.productId,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void notifyAfterFrame() =>
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) _maybeNotifyRecovery(context, ref);
        });
    ref.listen(lostPickRecoveryProvider, (_, next) => notifyAfterFrame());
    // Recovery can finish before this shell exists (the app starts at `/`):
    // a notice that is already pending is handled on the first build too.
    if (ref.read(lostPickRecoveryProvider).noticePending) notifyAfterFrame();
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
        body: LoadingView(label: l10n.merchantLoading),
      );
    }
    final store = ref.watch(merchantStoreProvider(tenantCode));
    switch (store.status) {
      case MerchantStoreStatus.denied:
        return MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        );
      case MerchantStoreStatus.loading:
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
          body: LoadingView(label: l10n.merchantLoading),
        );
      case MerchantStoreStatus.notFound:
        return MerchantStoreUnavailableView(
          onBackToStores: () => context.go(AppRoutes.merchantStores),
        );
      case MerchantStoreStatus.error:
        final error = store.error ?? const UnexpectedError();
        if (isTenantAccessLoss(error)) {
          // Membership lost: drop the tenant state, reload the list and send
          // the user back to store selection with the revoked banner.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            context.go(AppRoutes.merchantStoresRevokedPath);
          });
          return Scaffold(
            appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
            body: LoadingView(label: l10n.merchantLoading),
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantStoresTitle)),
          body: ErrorView(
            message: merchantErrorText(l10n, error),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantStoreStatus.ready:
        final tenant = store.tenant!;
        return Scaffold(
          appBar: AppBar(title: Text(tenant.name)),
          body: SafeArea(
            child: ListView(
              padding: screenPadding(),
              children: [
                Text(
                  l10n.merchantDashboardGreeting(tenant.name),
                  key: const Key('merchantShellGreeting'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.merchantStoreCode(tenant.tenantCode),
                  key: const Key('merchantShellCode'),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.merchantNavTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final tile in _tiles)
                  ListTile(
                    key: Key('merchantTile_${tile.id}'),
                    enabled: tile.route != null,
                    leading: Icon(tile.icon),
                    title: Text(tile.label(l10n)),
                    subtitle: tile.route == null
                        ? Text(l10n.merchantFeatureSoon)
                        : null,
                    onTap: tile.route == null
                        ? null
                        : () => context.go(tile.route!(tenant.tenantCode)),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  key: const Key('merchantSwitchStore'),
                  onPressed: () => context.go(AppRoutes.merchantStores),
                  child: Text(l10n.merchantSwitchStore),
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('merchantLogout'),
                  onPressed: () => _confirmLogout(context, ref),
                  child: Text(l10n.merchantLogout),
                ),
              ],
            ),
          ),
        );
    }
  }

  /// The six tools (IP-7 M1 §10). A tile without a route is a disabled
  /// "Coming soon" placeholder; Categories (IP-7 M2), Products (IP-7 M3)
  /// and Branding (IP-7 M5) open their screens.
  static const _tiles = [
    _MerchantTile(
      'categories',
      Icons.category_outlined,
      _categories,
      route: AppRoutes.merchantCategoriesPath,
    ),
    _MerchantTile(
      'products',
      Icons.inventory_2_outlined,
      _products,
      route: AppRoutes.merchantProductsPath,
    ),
    _MerchantTile('media', Icons.photo_library_outlined, _media),
    _MerchantTile(
      'branding',
      Icons.palette_outlined,
      _branding,
      route: AppRoutes.merchantBrandingPath,
    ),
    _MerchantTile(
      'contact',
      Icons.contact_phone_outlined,
      _contact,
      route: AppRoutes.merchantContactPath,
    ),
    _MerchantTile('logo', Icons.image_outlined, _logo),
  ];

  static String _categories(AppLocalizations l10n) =>
      l10n.merchantTileCategories;
  static String _products(AppLocalizations l10n) => l10n.merchantTileProducts;
  static String _media(AppLocalizations l10n) => l10n.merchantTileMedia;
  static String _branding(AppLocalizations l10n) => l10n.merchantTileBranding;
  static String _contact(AppLocalizations l10n) => l10n.merchantTileContact;
  static String _logo(AppLocalizations l10n) => l10n.merchantTileLogo;

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.merchantLogoutConfirmTitle),
        content: Text(l10n.merchantLogoutConfirmMessage),
        actions: [
          TextButton(
            key: const Key('merchantLogoutCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.merchantLogoutCancel),
          ),
          FilledButton(
            key: const Key('merchantLogoutConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.merchantLogout),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // The existing sign-out flow: local clear even if the server call fails,
    // plus the Merchant/tenant state dropped by the session watch.
    await ref.read(sessionControllerProvider.notifier).signOut();
    if (!context.mounted) return;
    context.go(AppRoutes.merchantLogin);
  }
}

class _MerchantTile {
  const _MerchantTile(this.id, this.icon, this.label, {this.route});

  final String id;
  final String Function(String tenantCode)? route;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
}
