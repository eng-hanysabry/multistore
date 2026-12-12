import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/admin/application/admin_providers.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/presentation/admin_access_denied_view.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/features/admin/presentation/admin_step_up_dialog.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// S4 (spec 19.3): grant or revoke a Merchant membership for the tenant in
/// the path. The API has no membership list endpoint, so the screen reports
/// the outcome of the action it performed instead of inventing a listing.
/// Both directions need a fresh D3 step-up.
class AdminMembershipsScreen extends ConsumerStatefulWidget {
  const AdminMembershipsScreen({super.key, required this.tenantId});

  final String tenantId;

  @override
  ConsumerState<AdminMembershipsScreen> createState() =>
      _AdminMembershipsScreenState();
}

class _AdminMembershipsScreenState
    extends ConsumerState<AdminMembershipsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userId = TextEditingController();
  AdminFailure? _failure;
  var _busy = false;

  @override
  void dispose() {
    _userId.dispose();
    super.dispose();
  }

  Future<void> _run({required bool grant}) async {
    final l10n = AppLocalizations.of(context);
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final actions = ref.read(adminActionsProvider.notifier);
    final password = await showAdminStepUpDialog(context);
    if (password == null || !mounted) {
      setState(() => _busy = false);
      return;
    }
    final stepUpFailure = await actions.stepUp(password);
    if (!mounted) return;
    if (stepUpFailure != null) {
      setState(() {
        _busy = false;
        _failure = stepUpFailure;
      });
      return;
    }
    final userId = _userId.text.trim();
    final failure = grant
        ? await actions.grantMembership(
            tenantId: widget.tenantId,
            userId: userId,
          )
        : await actions.revokeMembership(
            tenantId: widget.tenantId,
            userId: userId,
          );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (failure == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            grant ? l10n.adminMembershipGranted : l10n.adminMembershipRevoked,
          ),
        ),
      );
    }
  }

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!session.isSuperAdmin) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.adminMembershipsTitle)),
        body: const AdminAccessDeniedView(),
      );
    }
    final failure = _failure;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminMembershipsTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                key: const Key('adminMembershipUserIdField'),
                controller: _userId,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.adminMembershipUserId,
                ),
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) {
                    return l10n.adminMembershipUserIdRequired;
                  }
                  if (!_uuid.hasMatch(text)) {
                    return l10n.adminMembershipUserIdInvalid;
                  }
                  return null;
                },
              ),
              if (failure != null) ...[
                const SizedBox(height: 12),
                Text(
                  adminFailureText(l10n, failure),
                  key: const Key('adminMembershipError'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('adminMembershipGrantButton'),
                onPressed: _busy ? null : () => _run(grant: true),
                child: Text(l10n.adminMembershipGrant),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('adminMembershipRevokeButton'),
                onPressed: _busy ? null : () => _run(grant: false),
                child: Text(l10n.adminMembershipRevoke),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
