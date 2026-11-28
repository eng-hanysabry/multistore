import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Shared auth form validators (B3/B4/B9). Contract rules: email shape,
/// password min 8 (register/reset), verification code exactly 6 digits.
String? emailValidator(AppLocalizations l10n, String? value) {
  final v = value?.trim() ?? '';
  final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);
  return ok ? null : l10n.authEmailInvalid;
}

String? passwordValidator(AppLocalizations l10n, String? value) {
  final v = value ?? '';
  return v.length >= 8 ? null : l10n.authPasswordTooShort;
}

String? codeValidator(AppLocalizations l10n, String? value) {
  final v = value?.trim() ?? '';
  return RegExp(r'^\d{6}$').hasMatch(v) ? null : l10n.authCodeInvalid;
}

/// Email input: LTR even inside RTL layouts (emails are ASCII), with the
/// label/hint following the app locale.
Widget authEmailField({
  required TextEditingController controller,
  required AppLocalizations l10n,
  bool autofocus = false,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: TextFormField(
      key: const Key('authEmailField'),
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: InputDecoration(labelText: l10n.authEmailHint),
      validator: (v) => emailValidator(l10n, v),
    ),
  );
}

/// Password input with a visibility toggle (B11). Stays LTR.
class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.l10n,
    this.newPassword = false,
  });

  final TextEditingController controller;
  final AppLocalizations l10n;
  final bool newPassword;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  var _obscure = true;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextFormField(
        key: const Key('authPasswordField'),
        controller: widget.controller,
        obscureText: _obscure,
        autofillHints: [
          widget.newPassword
              ? AutofillHints.newPassword
              : AutofillHints.password,
        ],
        decoration: InputDecoration(
          labelText: widget.newPassword
              ? widget.l10n.authNewPasswordHint
              : widget.l10n.authPasswordHint,
          suffixIcon: IconButton(
            key: const Key('authPasswordVisibility'),
            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        validator: widget.newPassword
            ? (v) => passwordValidator(widget.l10n, v)
            : null,
      ),
    );
  }
}

/// 6-digit code input: LTR, numeric, maxLength 6.
Widget authCodeField({
  required TextEditingController controller,
  required AppLocalizations l10n,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: TextFormField(
      key: const Key('authCodeField'),
      controller: controller,
      keyboardType: TextInputType.number,
      maxLength: 6,
      decoration: InputDecoration(
        labelText: l10n.authCodeHint,
        counterText: '',
      ),
      validator: (v) => codeValidator(l10n, v),
    ),
  );
}
