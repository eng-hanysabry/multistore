import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Shown when the session is not a Super Admin session, or when the backend
/// refuses an admin operation for this account (revoked flag, disabled
/// account, ended session). The app makes no further admin calls from here;
/// the backend already refused, and the guard is only a UX boundary.
class AdminAccessDeniedView extends StatelessWidget {
  const AdminAccessDeniedView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NotFoundView(
      key: const Key('adminAccessDenied'),
      title: l10n.adminAccessDeniedTitle,
      message: l10n.adminAccessDeniedMessage,
      backLabel: l10n.back,
      onBack: () => context.go(AppRoutes.entry),
    );
  }
}
