import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_categories/application/merchant_categories_providers.dart';
import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';
import 'package:multistore_app/features/merchant_categories/presentation/category_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Name form shared by create and rename. It validates locally, sends once
/// (the submit button is disabled while the request runs) and stays open on
/// failure, showing the localized reason. It closes only after the API
/// confirmed success.
class CategoryNameDialog extends ConsumerStatefulWidget {
  const CategoryNameDialog({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    this.initialName = '',
  });

  final String title;
  final String submitLabel;
  final String initialName;
  final Future<CategoryActionResult> Function(String name) onSubmit;

  @override
  ConsumerState<CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends ConsumerState<CategoryNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  CategoryNameIssue? _issue;
  CategoryFailure? _failure;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final issue = validateCategoryName(_controller.text);
    if (issue != null) {
      setState(() {
        _issue = issue;
        _failure = null;
      });
      return;
    }
    setState(() {
      _issue = null;
      _failure = null;
      _submitting = true;
    });
    final result = await widget.onSubmit(_controller.text);
    if (!mounted) return;
    if (result.ok ||
        result.failure?.kind == CategoryFailureKind.accessRevoked) {
      Navigator.of(context).pop(result.ok);
      return;
    }
    setState(() {
      _submitting = false;
      _failure = result.failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final errorText = _issue != null
        ? categoryNameIssueText(l10n, _issue!)
        : null;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('categoryNameField'),
            controller: _controller,
            autofocus: true,
            enabled: !_submitting,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: l10n.merchantCategoryNameLabel,
              errorText: errorText,
            ),
          ),
          if (_failure != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8),
              child: Text(
                categoryFailureText(l10n, _failure!),
                key: const Key('categoryNameFailure'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('categoryNameCancel'),
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: Text(l10n.merchantCategoryCancel),
        ),
        FilledButton(
          key: const Key('categoryNameSubmit'),
          onPressed: _submitting ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}
