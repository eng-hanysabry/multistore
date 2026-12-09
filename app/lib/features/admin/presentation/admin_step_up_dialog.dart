import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// D3 password re-entry. Returns the password, or null when the operator
/// cancels. The password is never stored, logged or kept after the call: it
/// goes straight to POST /admin/step-up.
Future<String?> showAdminStepUpDialog(
  BuildContext context, {
  String? errorText,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _AdminStepUpDialog(errorText: errorText),
  );
}

class _AdminStepUpDialog extends StatefulWidget {
  const _AdminStepUpDialog({this.errorText});

  final String? errorText;

  @override
  State<_AdminStepUpDialog> createState() => _AdminStepUpDialogState();
}

class _AdminStepUpDialogState extends State<_AdminStepUpDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.errorText;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _controller.text;
    if (password.isEmpty) {
      final l10n = AppLocalizations.of(context);
      setState(() => _error = l10n.adminStepUpPasswordRequired);
      return;
    }
    Navigator.of(context).pop(password);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.adminStepUpTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.adminStepUpHint),
          const SizedBox(height: 12),
          TextField(
            key: const Key('adminStepUpPasswordField'),
            controller: _controller,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.adminStepUpPassword,
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('adminStepUpCancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.adminCancel),
        ),
        FilledButton(
          key: const Key('adminStepUpSubmit'),
          onPressed: _submit,
          child: Text(l10n.adminStepUpSubmit),
        ),
      ],
    );
  }
}
