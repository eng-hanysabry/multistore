import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/admin/admin.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/presentation/auth_error_text.dart';
import 'package:multistore_app/features/auth/presentation/widgets/auth_fields.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Login (B4). Generic INVALID_CREDENTIALS; EMAIL_NOT_VERIFIED routes to
/// Verify Email (which auto-logs-in on success). On success the user
/// returns to [from] or their store; tenant context is preserved.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.tenantCode,
    this.from,
    this.mode = AuthRole.customer,
    this.adminEntry = false,
  }) : assert(
         mode == AuthRole.merchant || tenantCode != null || adminEntry,
         'Customer login needs a store, unless it is the Admin entry',
       );

  /// Store context for Customer login (null only for Merchant login).
  final String? tenantCode;

  /// Login mode, always chosen by the entry route: Customer entry sends
  /// CUSTOMER, Merchant entry sends MERCHANT. Never guessed from the email.
  final AuthRole mode;

  bool get isMerchant => mode == AuthRole.merchant;

  /// Internal route to return to after login (validated to be in-app).
  final String? from;

  /// The Admin entry (IP-8): no store context, and the session is only
  /// adopted when the API answers with the server-assigned SUPER_ADMIN role.
  final bool adminEntry;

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
          .login(
            email: _email.text.trim(),
            password: _password.text,
            mode: widget.mode,
          );
      if (widget.adminEntry && tokens.role != AuthRole.superAdmin) {
        // A valid account that is not a Super Admin: no session is adopted
        // here, so the Admin entry cannot leave a half-used session behind.
        if (!mounted) return;
        setState(() => _error = l10n.adminLoginNotAdmin);
        return;
      }
      await ref.read(sessionControllerProvider.notifier).adoptSession(tokens);
      if (!mounted) return;
      final from = widget.from;
      if (widget.adminEntry) {
        context.go(safeAdminReturnPath(from) ?? adminHomeRoute);
        return;
      }
      if (widget.isMerchant) {
        context.go(safeMerchantReturnPath(from) ?? AppRoutes.merchantEntry);
        return;
      }
      context.go(
        from != null && from.startsWith('/t/')
            ? from
            : AppRoutes.storePath(widget.tenantCode!),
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
      appBar: AppBar(
        title: Text(
          widget.adminEntry
              ? l10n.adminLoginTitle
              : widget.isMerchant
              ? l10n.merchantLoginTitle
              : l10n.authLoginTitle,
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.isMerchant) ...[
                Text(
                  l10n.merchantLoginHint,
                  key: const Key('merchantLoginHint'),
                ),
                const SizedBox(height: 12),
              ],
              if (widget.adminEntry) ...[
                Text(l10n.adminLoginHint, key: const Key('adminLoginHint')),
                const SizedBox(height: 12),
              ],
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
              if (_showVerifyLink && widget.tenantCode != null)
                TextButton(
                  key: const Key('authGoToVerifyButton'),
                  onPressed: () => context.go(
                    AppRoutes.verifyEmailPath(
                      widget.tenantCode!,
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
              if (!widget.isMerchant && !widget.adminEntry) ...[
                TextButton(
                  key: const Key('authToResetButton'),
                  onPressed: () => context.go(
                    AppRoutes.resetRequestPath(widget.tenantCode!),
                  ),
                  child: Text(l10n.authForgotPassword),
                ),
                TextButton(
                  key: const Key('authToRegisterButton'),
                  onPressed: () =>
                      context.go(AppRoutes.registerPath(widget.tenantCode!)),
                  child: Text(l10n.authNoAccount),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
