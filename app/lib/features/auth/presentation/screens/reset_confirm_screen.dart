import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/auth/presentation/auth_error_text.dart';
import 'package:multistore_app/features/auth/presentation/widgets/auth_fields.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Password reset confirmation (B9): 6-digit code + new password (min 8).
/// On success the user goes to Login; reset never signs anyone in.
class ResetConfirmScreen extends ConsumerStatefulWidget {
  const ResetConfirmScreen({
    super.key,
    required this.tenantCode,
    required this.email,
  });

  final String tenantCode;
  final String email;

  @override
  ConsumerState<ResetConfirmScreen> createState() => _ResetConfirmScreenState();
}

class _ResetConfirmScreenState extends ConsumerState<ResetConfirmScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  var _submitting = false;
  String? _error;
  var _done = false;

  @override
  void dispose() {
    _code.dispose();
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
          .confirmPasswordReset(
            email: widget.email,
            code: _code.text.trim(),
            newPassword: _password.text,
          );
      if (!mounted) return;
      setState(() => _done = true);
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
      appBar: AppBar(title: Text(l10n.authResetConfirmTitle)),
      body: SafeArea(
        child: _done
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.authResetConfirmSuccess,
                      key: const Key('authInfoText'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('authSubmitButton'),
                      onPressed: () =>
                          context.go(AppRoutes.loginPath(widget.tenantCode)),
                      child: Text(l10n.authLoginButton),
                    ),
                  ],
                ),
              )
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(l10n.authVerifyMessage(widget.email)),
                    const SizedBox(height: 16),
                    authCodeField(controller: _code, l10n: l10n),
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
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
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
                          : Text(l10n.authResetConfirmButton),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
