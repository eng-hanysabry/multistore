import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/admin/application/admin_providers.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/domain/admin_models.dart';
import 'package:multistore_app/features/admin/presentation/admin_access_denied_view.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/features/admin/presentation/admin_step_up_dialog.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// S1 (list tenants) with S3 (suspend or reactivate) on each row (spec 19.3).
///
/// The screen is a UX boundary only: the backend refuses every call this
/// session may not make, and a refusal that means "no longer an admin" stops
/// the area instead of retrying.
class AdminTenantsScreen extends ConsumerWidget {
  const AdminTenantsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.adminTenantsTitle),
        actions: [
          IconButton(
            key: const Key('adminAuditAction'),
            tooltip: l10n.adminAuditTitle,
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => context.go(AppRoutes.adminAudit),
          ),
          IconButton(
            key: const Key('adminStatusAction'),
            tooltip: l10n.adminStatusTitle,
            icon: const Icon(Icons.monitor_heart_outlined),
            onPressed: () => context.go(AppRoutes.adminStatus),
          ),
        ],
      ),
      floatingActionButton: session.isSuperAdmin
          ? FloatingActionButton.extended(
              key: const Key('adminCreateTenant'),
              onPressed: () => context.go(AppRoutes.adminTenantNew),
              icon: const Icon(Icons.add),
              label: Text(l10n.adminCreateTenantTitle),
            )
          : null,
      body: _body(context, ref, l10n, session),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SessionState session,
  ) {
    if (session.status == SessionStatus.restoring) {
      return const LoadingView();
    }
    if (!session.isSuperAdmin) {
      return const AdminAccessDeniedView();
    }
    final state = ref.watch(adminTenantsProvider);
    return switch (state.status) {
      AdminListStatus.loading => const LoadingView(),
      AdminListStatus.denied => const AdminAccessDeniedView(),
      AdminListStatus.error => ErrorView(
        message: adminFailureText(
          l10n,
          state.failure ?? const AdminFailure(AdminFailureKind.unexpected),
        ),
        retryLabel: l10n.retry,
        onRetry: ref.read(adminTenantsProvider.notifier).refresh,
      ),
      AdminListStatus.ready => _list(context, ref, l10n, state),
    };
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    AdminTenantsState state,
  ) {
    if (state.tenants.isEmpty) {
      return EmptyView(
        key: const Key('adminTenantsEmpty'),
        title: l10n.adminTenantsEmpty,
      );
    }
    final notifier = ref.read(adminTenantsProvider.notifier);
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.tenants.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index >= state.tenants.length) {
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: state.loadingMore
                    ? const CircularProgressIndicator()
                    : TextButton(
                        key: const Key('adminTenantsLoadMore'),
                        onPressed: notifier.loadMore,
                        child: Text(l10n.adminLoadMore),
                      ),
              ),
            );
          }
          return _tile(context, ref, l10n, state.tenants[index]);
        },
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    AdminTenant tenant,
  ) {
    final statusLabel = tenant.isActive
        ? l10n.adminTenantActive
        : l10n.adminTenantSuspended;
    return ListTile(
      key: Key('adminTenantTile_${tenant.code}'),
      title: Text(tenant.name),
      subtitle: Text('${tenant.code} · $statusLabel'),
      onTap: () =>
          context.go(AppRoutes.adminMemberships(tenant.id)),
      trailing: PopupMenuButton<String>(
        key: Key('adminTenantMenu_${tenant.code}'),
        onSelected: (value) => _changeStatus(
          context,
          ref,
          l10n,
          tenant,
          value,
        ),
        itemBuilder: (context) => [
          PopupMenuItem<String>(
            key: Key('adminTenantAction_${tenant.code}'),
            value: tenant.isActive ? 'SUSPENDED' : 'ACTIVE',
            child: Text(
              tenant.isActive ? l10n.adminSuspend : l10n.adminReactivate,
            ),
          ),
        ],
      ),
    );
  }

  /// S3 needs a fresh D3 step-up. The password is asked for first, then the
  /// write runs; a write that still answers STEP_UP_REQUIRED (the window
  /// expired in between) asks once more instead of silently failing.
  Future<void> _changeStatus(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    AdminTenant tenant,
    String status,
  ) async {
    final actions = ref.read(adminActionsProvider.notifier);
    final password = await showAdminStepUpDialog(context);
    if (password == null || !context.mounted) return;
    final stepUpFailure = await actions.stepUp(password);
    if (!context.mounted) return;
    if (stepUpFailure != null) {
      _report(context, l10n, stepUpFailure);
      return;
    }
    final result = await actions.setTenantStatus(
      tenantId: tenant.id,
      status: status,
    );
    if (!context.mounted) return;
    final failure = result.failure;
    if (failure == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.adminTenantStatusChanged)),
      );
      return;
    }
    if (failure.needsStepUp) {
      await _changeStatus(context, ref, l10n, tenant, status);
      return;
    }
    _report(context, l10n, failure);
  }

  void _report(BuildContext context, AppLocalizations l10n, AdminFailure failure) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(adminFailureText(l10n, failure))),
    );
  }
}
