import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/presentation/auth_error_text.dart';
import 'package:multistore_app/features/auth/presentation/widgets/auth_fields.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Login (B4). Generic INVALID_CREDENTIALS; EMAIL_NOT_VERIFIED routes to
/// Verify Email (which auto-logs-in on success). On success the user
/// returns to [from] or their store; tenant context is preserved.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, required this.tenantCode, this.from});

  final String tenantCode;

  /// Internal route to return to after login (validated to be in-app).
  final String? from;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _submitting = false;
  String? _error;
  var _showVerifyLink = false;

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
      _showVerifyLink = false;
    });
    final l10n = AppLocalizations.of(context);
    try {
      final tokens = await ref
          .read(authRepositoryProvider)
          .login(email: _email.text.trim(), password: _password.text);
      await ref.read(sessionControllerProvider.notifier).adoptSession(tokens);
      if (!mounted) return;
      final from = widget.from;
      context.go(
        from != null && from.startsWith('/t/')
            ? from
            : AppRoutes.storePath(widget.tenantCode),
      );
    } on SessionPersistError {
      if (!mounted) return;
      setState(() => _error = l10n.authSessionPersistError);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = authErrorText(l10n, e);
        _showVerifyLink = e.code == 'EMAIL_NOT_VERIFIED';
      });
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.authLoginTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              authEmailField(controller: _email, l10n: l10n, autofocus: true),
              const SizedBox(height: 12),
              AuthPasswordField(controller: _password, l10n: l10n),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('authErrorText'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_showVerifyLink)
                TextButton(
                  key: const Key('authGoToVerifyButton'),
                  onPressed: () => context.go(
                    AppRoutes.verifyEmailPath(
                      widget.tenantCode,
                      _email.text.trim(),
                    ),
                  ),
                  child: Text(l10n.authGoToVerify),
                ),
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
                    : Text(l10n.authLoginButton),
              ),
              TextButton(
                key: const Key('authToResetButton'),
                onPressed: () =>
                    context.go(AppRoutes.resetRequestPath(widget.tenantCode)),
                child: Text(l10n.authForgotPassword),
              ),
              TextButton(
                key: const Key('authToRegisterButton'),
                onPressed: () =>
                    context.go(AppRoutes.registerPath(widget.tenantCode)),
                child: Text(l10n.authNoAccount),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
