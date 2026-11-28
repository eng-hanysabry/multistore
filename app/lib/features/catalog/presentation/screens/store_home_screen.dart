import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Store home (M1A, D1): neutral default theme, keyed by the route's tenant
/// code. No invented name, colors or logo; the branding endpoint is deferred
/// and NOT awaited. Tenant validity surfaces as the 404-safe state of the
/// first catalog request (categories/products).
class StoreHomeScreen extends ConsumerWidget {
  const StoreHomeScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.storeHomeTitle(tenantCode)),
        actions: [
          if (session.isCustomer)
            IconButton(
              key: const Key('authSignOutButton'),
              tooltip: l10n.authSignOut,
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await ref.read(sessionControllerProvider.notifier).signOut();
              },
            )
          else
            IconButton(
              key: const Key('authSignInButton'),
              tooltip: l10n.authSignIn,
              icon: const Icon(Icons.login),
              onPressed: () => context.push(
                AppRoutes.loginPath(
                  tenantCode,
                  from: AppRoutes.storePath(tenantCode),
                ),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: screenPadding(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NavTile(
              icon: Icons.category_outlined,
              label: l10n.categoriesTitle,
              onTap: () => context.push(AppRoutes.categoriesPath(tenantCode)),
            ),
            const SizedBox(height: Spacing.sm),
            _NavTile(
              icon: Icons.inventory_2_outlined,
              label: l10n.productsTitle,
              onTap: () => context.push(AppRoutes.productsPath(tenantCode)),
            ),
            const SizedBox(height: Spacing.sm),
            _NavTile(
              icon: Icons.search,
              label: l10n.searchTitle,
              onTap: () => context.push(AppRoutes.searchPath(tenantCode)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: const Icon(Icons.arrow_forward),
        onTap: onTap,
      ),
    );
  }
}
