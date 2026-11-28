import 'dart:async';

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

/// Verify Email (B3 + auto-login amendment): on success the endpoint's own
/// tokens are persisted as one session record and the user becomes Customer
/// on the same tenant store. No login call follows verification.
/// Resend has a 60-second cooldown (contract RESEND_COOLDOWN_SECONDS).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({
    super.key,
    required this.tenantCode,
    required this.email,
  });

  final String tenantCode;
  final String email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const _cooldownSeconds = 60;

  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  Timer? _timer;
  var _cooldown = 0;
  var _submitting = false;
  var _resending = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = _cooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) t.cancel();
      });
    });
  }

  Future<void> _verify() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
      _info = null;
    });
    final l10n = AppLocalizations.of(context);
    try {
      final tokens = await ref
          .read(authRepositoryProvider)
          .verifyEmail(email: widget.email, code: _code.text.trim());
      // Auto-login: persist the endpoint's own pair as one record; on a
      // storage failure the controller best-effort logs the session out and
      // the user stays a guest with a safe error (amendment, failure rules).
      await ref.read(sessionControllerProvider.notifier).adoptSession(tokens);
      if (!mounted) return;
      context.go(AppRoutes.storePath(widget.tenantCode));
    } on SessionPersistError {
      if (!mounted) return;
      setState(() => _error = l10n.authSessionPersistError);
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resend() async {
    if (_resending || _cooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    final l10n = AppLocalizations.of(context);
    try {
      await ref
          .read(authRepositoryProvider)
          .resendVerification(email: widget.email);
      if (!mounted) return;
      setState(() => _info = l10n.authRegisterSuccess);
      _startCooldown();
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorText(l10n, e));
      // A server cooldown also starts the local countdown when the wait is
      // known; never invent one.
      if (e is RateLimitError && e.retryAfter != null) _startCooldown();
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.authVerifyTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.authVerifyMessage(widget.email)),
              const SizedBox(height: 16),
              authCodeField(controller: _code, l10n: l10n),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('authErrorText'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_info != null) ...[
                const SizedBox(height: 12),
                Text(_info!, key: const Key('authInfoText')),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('authSubmitButton'),
                onPressed: _submitting ? null : _verify,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.authVerifyButton),
              ),
              TextButton(
                key: const Key('authResendButton'),
                onPressed: (_resending || _cooldown > 0) ? null : _resend,
                child: Text(
                  _cooldown > 0
                      ? l10n.authResendCooldown(_cooldown)
                      : l10n.authResendButton,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
