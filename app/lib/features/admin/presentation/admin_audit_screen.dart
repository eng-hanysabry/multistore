import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/admin/application/admin_providers.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/domain/admin_models.dart';
import 'package:multistore_app/features/admin/presentation/admin_access_denied_view.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// S5 (spec 19.3): read the audit log. Reading is itself an audited action,
/// so the screen loads on entry and on an explicit filter change or refresh,
/// never on a timer. The row shows who/what/when/outcome; the API never sends
/// the stored detail.
class AdminAuditScreen extends ConsumerWidget {
  const AdminAuditScreen({super.key});

  static const _outcomes = <String?>[null, 'ALLOWED', 'REJECTED', 'FAILED'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminAuditTitle)),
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
    final state = ref.watch(adminAuditProvider);
    return switch (state.status) {
      AdminListStatus.loading => const LoadingView(),
      AdminListStatus.denied => const AdminAccessDeniedView(),
      AdminListStatus.error => ErrorView(
        message: adminFailureText(
          l10n,
          state.failure ?? const AdminFailure(AdminFailureKind.unexpected),
        ),
        retryLabel: l10n.retry,
        onRetry: ref.read(adminAuditProvider.notifier).refresh,
      ),
      AdminListStatus.ready => _list(context, ref, l10n, state),
    };
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    AdminAuditState state,
  ) {
    final notifier = ref.read(adminAuditProvider.notifier);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            children: [
              for (final outcome in _outcomes)
                ChoiceChip(
                  key: Key('adminAuditFilter_${outcome ?? 'ALL'}'),
                  label: Text(_outcomeLabel(l10n, outcome)),
                  selected: state.filter.outcome == outcome,
                  onSelected: (_) => notifier.applyFilter(
                    state.filter.copyWith(
                      outcome: outcome,
                      clearOutcome: outcome == null,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (state.entries.isEmpty)
          Expanded(
            child: EmptyView(
              key: const Key('adminAuditEmpty'),
              title: l10n.adminAuditEmpty,
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: state.entries.length + (state.hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                if (index >= state.entries.length) {
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: state.loadingMore
                          ? const CircularProgressIndicator()
                          : TextButton(
                              key: const Key('adminAuditLoadMore'),
                              onPressed: notifier.loadMore,
                              child: Text(l10n.adminLoadMore),
                            ),
                    ),
                  );
                }
                return _tile(context, l10n, state.entries[index]);
              },
            ),
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    AdminAuditEntry entry,
  ) {
    final material = MaterialLocalizations.of(context);
    final when =
        '${material.formatShortDate(entry.occurredAt)} '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(entry.occurredAt))}';
    return ListTile(
      key: Key('adminAuditEntry_${entry.id}'),
      title: Text(entry.action),
      subtitle: Text('${_outcomeLabel(l10n, entry.outcome)} · $when'),
      trailing: entry.actorUserId == null
          ? null
          : Tooltip(
              message: '${l10n.adminAuditActor}: ${entry.actorUserId}',
              child: const Icon(Icons.person_outline),
            ),
    );
  }

  String _outcomeLabel(AppLocalizations l10n, String? outcome) =>
      switch (outcome) {
        'ALLOWED' => l10n.adminAuditAllowed,
        'REJECTED' => l10n.adminAuditRejected,
        'FAILED' => l10n.adminAuditFailed,
        _ => l10n.adminAuditAll,
      };
}
