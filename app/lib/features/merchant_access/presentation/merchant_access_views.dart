import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Access Denied for a Customer session opening a Merchant route (IP-7 M1 §7).
/// The Customer session is untouched: nothing is logged out and no Merchant
/// request is made.
class MerchantAccessDeniedView extends StatelessWidget {
  const MerchantAccessDeniedView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantAccessDeniedTitle)),
      body: NotFoundView(
        key: const Key('merchantAccessDenied'),
        title: l10n.merchantAccessDeniedTitle,
        message: l10n.merchantAccessDeniedMessage,
        backLabel: l10n.merchantAccessDeniedBack,
        onBack: onBack,
      ),
    );
  }
}

/// Generic "store not available" for a tenant the backend did not list. It
/// never echoes the requested code or name, so an unauthorized store's
/// existence is not disclosed.
class MerchantStoreUnavailableView extends StatelessWidget {
  const MerchantStoreUnavailableView({super.key, required this.onBackToStores});

  final VoidCallback onBackToStores;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantStoreNotFoundTitle)),
      body: NotFoundView(
        key: const Key('merchantStoreNotFound'),
        title: l10n.merchantStoreNotFoundTitle,
        message: l10n.merchantStoreNotFoundMessage,
        backLabel: l10n.merchantBackToStores,
        onBack: onBackToStores,
      ),
    );
  }
}

/// Inline banner used on store selection after a membership loss.
class MerchantRevokedBanner extends StatelessWidget {
  const MerchantRevokedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: screenPadding(),
      child: Row(
        children: [
          const Icon(Icons.info_outline),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              l10n.merchantAccessRevokedMessage,
              key: const Key('merchantRevokedBanner'),
            ),
          ),
        ],
      ),
    );
  }
}
