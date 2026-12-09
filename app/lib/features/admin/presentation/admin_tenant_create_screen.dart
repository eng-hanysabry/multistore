import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/admin/application/admin_providers.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/presentation/admin_access_denied_view.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// S2 (spec 19.3): provision a tenant. The code is the public store code, so
/// it is sent once and the backend decides whether it is free.
///
/// The two fields are backed by controllers owned by this State (never
/// created in build), so typed values survive keyboard dismissal and list
/// scrolling (playbook UI-012).
class AdminTenantCreateScreen extends ConsumerStatefulWidget {
  const AdminTenantCreateScreen({super.key});

  @override
  ConsumerState<AdminTenantCreateScreen> createState() =>
      _AdminTenantCreateScreenState();
}

class _AdminTenantCreateScreenState
    extends ConsumerState<AdminTenantCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  AdminFailure? _failure;
  var _submitting = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    final result = await ref
        .read(adminActionsProvider.notifier)
        .createTenant(code: _code.text.trim(), name: _name.text.trim());
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _failure = result.failure;
    });
    if (result.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.adminCreateTenantDone)),
      );
      context.go('/admin');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!session.isSuperAdmin) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.adminCreateTenantTitle)),
        body: const AdminAccessDeniedView(),
      );
    }
    final failure = _failure;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminCreateTenantTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.adminCreateTenantHint),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('adminCreateTenantCodeField'),
                controller: _code,
                autofocus: true,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: l10n.adminCreateTenantCode,
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty
                    ? l10n.adminCreateTenantCodeRequired
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('adminCreateTenantNameField'),
                controller: _name,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: l10n.adminCreateTenantName,
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty
                    ? l10n.adminCreateTenantNameRequired
                    : null,
              ),
              if (failure != null) ...[
                const SizedBox(height: 12),
                Text(
                  adminFailureText(l10n, failure),
                  key: const Key('adminCreateTenantError'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('adminCreateTenantSubmit'),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.adminCreateTenantTitle),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
