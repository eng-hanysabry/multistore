import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/auth/presentation/auth_error_text.dart';
import 'package:multistore_app/features/auth/presentation/widgets/auth_fields.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Registration (B3). On success the response is generic by contract; the
/// user goes to Verify Email with their address prefilled.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _submitting = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .register(email: _email.text.trim(), password: _password.text);
      if (!mounted) return;
      context.go(
        AppRoutes.verifyEmailPath(widget.tenantCode, _email.text.trim()),
      );
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorText(AppLocalizations.of(context), e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.authRegisterTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              authEmailField(controller: _email, l10n: l10n, autofocus: true),
              const SizedBox(height: 12),
              AuthPasswordField(
                controller: _password,
                l10n: l10n,
                newPassword: true,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('authErrorText'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('authSubmitButton'),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.authRegisterButton),
              ),
              TextButton(
                key: const Key('authToLoginButton'),
                onPressed: () =>
                    context.go(AppRoutes.loginPath(widget.tenantCode)),
                child: Text(l10n.authHaveAccount),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
