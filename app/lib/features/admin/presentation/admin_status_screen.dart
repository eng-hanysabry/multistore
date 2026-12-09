import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/admin/application/admin_providers.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/presentation/admin_access_denied_view.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// S6 (spec 19.3): database readiness, the RLS canary and the mail circuit
/// state. The read itself is not audited, and it never calls Gmail.
class AdminStatusScreen extends ConsumerWidget {
  const AdminStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.adminStatusTitle),
        actions: [
          IconButton(
            key: const Key('adminStatusRefresh'),
            tooltip: l10n.adminRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: session.isSuperAdmin
                ? ref.read(adminStatusProvider.notifier).refresh
                : null,
          ),
        ],
      ),
      body: _body(ref, l10n, session),
    );
  }

  Widget _body(WidgetRef ref, AppLocalizations l10n, SessionState session) {
    if (session.status == SessionStatus.restoring) {
      return const LoadingView();
    }
    if (!session.isSuperAdmin) {
      return const AdminAccessDeniedView();
    }
    final state = ref.watch(adminStatusProvider);
    return switch (state.status) {
      AdminListStatus.loading => const LoadingView(),
      AdminListStatus.denied => const AdminAccessDeniedView(),
      AdminListStatus.error => ErrorView(
        message: adminFailureText(
          l10n,
          state.failure ?? const AdminFailure(AdminFailureKind.unexpected),
        ),
        retryLabel: l10n.retry,
        onRetry: ref.read(adminStatusProvider.notifier).refresh,
      ),
      AdminListStatus.ready => _rows(l10n, state),
    };
  }

  Widget _rows(AppLocalizations l10n, AdminStatusState state) {
    final value = state.value;
    if (value == null) {
      return EmptyView(title: l10n.adminStatusTitle);
    }
    final canary = switch (value.rlsCanary) {
      'ok' => l10n.adminStatusCanaryOk,
      'failed' => l10n.adminStatusCanaryFailed,
      _ => l10n.adminStatusCanaryUnknown,
    };
    final mail = value.mailOk
        ? l10n.adminStatusMailOk
        : '${l10n.adminStatusMailDegraded}'
              '${value.mailReason == null ? '' : ' (${value.mailReason})'}';
    return ListView(
      children: [
        ListTile(
          key: const Key('adminStatusDatabase'),
          leading: Icon(value.databaseUp ? Icons.check_circle : Icons.error),
          title: Text(l10n.adminStatusDatabase),
          subtitle: Text(
            value.databaseUp ? l10n.adminStatusUp : l10n.adminStatusDown,
          ),
        ),
        ListTile(
          key: const Key('adminStatusCanary'),
          leading: Icon(
            value.rlsCanary == 'ok' ? Icons.check_circle : Icons.error_outline,
          ),
          title: Text(l10n.adminStatusCanary),
          subtitle: Text(canary),
        ),
        ListTile(
          key: const Key('adminStatusMail'),
          leading: Icon(
            value.mailOk ? Icons.check_circle : Icons.warning_amber,
          ),
          title: Text(l10n.adminStatusMail),
          subtitle: Text(mail),
        ),
      ],
    );
  }
}
