import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/branding/branding.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Store home (M1A, M4): keyed by the route's tenant code. Store branding
/// (display name, colors, logo) comes from the public store-profile
/// endpoint; while it loads, on 404 and on network failure the neutral
/// default theme and title apply unchanged. No invented name, colors or
/// logo. Tenant validity still surfaces as the 404-safe state of the first
/// catalog request (categories/products).
class StoreHomeScreen extends ConsumerWidget {
  const StoreHomeScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    // Branding (M4): loaded profile, or null while loading / on 404 / on
    // failure; every non-data path keeps the default theme and title.
    final profile = ref.watch(storeProfileProvider(tenantCode)).value;
    final baseTheme = Theme.of(context);
    final theme = tenantTheme(baseTheme, profile);
    final title = profile != null && profile.displayName.isNotEmpty
        ? profile.displayName
        : l10n.storeHomeTitle(tenantCode);
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) =>
            _home(context, ref, l10n, session, profile, title),
      ),
    );
  }

  Widget _home(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SessionState session,
    StoreProfile? profile,
    String title,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (session.session != null)
            IconButton(
              key: const Key('profileOpenButton'),
              tooltip: l10n.profileTitle,
              icon: const Icon(Icons.person_outline),
              onPressed: () => context.push(AppRoutes.profilePath(tenantCode)),
            ),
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
            if (profile?.logoUrl != null) ...[
              StoreLogo(logoUrl: profile!.logoUrl),
              const SizedBox(height: Spacing.sm),
            ],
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
            const SizedBox(height: Spacing.sm),
            _NavTile(
              key: const Key('favoritesNavTile'),
              icon: Icons.favorite_border,
              label: l10n.favoritesTitle,
              onTap: () => context.push(AppRoutes.favoritesPath(tenantCode)),
            ),
            const SizedBox(height: Spacing.sm),
            _NavTile(
              key: const Key('contactStoreNavTile'),
              icon: Icons.contact_page_outlined,
              label: l10n.contactStoreTitle,
              onTap: () => context.push(AppRoutes.contactStorePath(tenantCode)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    super.key,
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
