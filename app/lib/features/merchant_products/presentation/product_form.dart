import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Quick currency choices. Any other 3-letter code can be typed.
const List<String> quickCurrencies = ['EGP', 'SAR', 'AED', 'USD'];

/// Shared form for Create and Edit (one validation rule set). It validates
/// locally, sends once (the submit button is disabled while the request
/// runs), keeps every entered value on failure and reports success only
/// after [onSubmit] says the API confirmed it.
class ProductForm extends ConsumerStatefulWidget {
  const ProductForm({
    super.key,
    required this.tenantCode,
    required this.submitLabel,
    required this.onSubmit,
    required this.onDone,
    this.initial,
  });

  final String tenantCode;
  final String submitLabel;

  /// Present when editing.
  final MerchantProduct? initial;

  final Future<ProductActionResult> Function(ProductFormInput input) onSubmit;

  /// Called after a confirmed success (the screen navigates).
  final void Function(MerchantProduct? product) onDone;

  @override
  ConsumerState<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<ProductForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.initial?.priceAmount ?? '',
  );
  late final TextEditingController _currency = TextEditingController(
    text: widget.initial?.priceCurrency ?? '',
  );
  late String? _categoryId = widget.initial?.categoryId;
  Map<ProductField, ProductIssue> _issues = const {};
  ProductFailure? _failure;
  bool _unchanged = false;
  bool _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _currency.dispose();
    super.dispose();
  }

  String? _issueText(AppLocalizations l10n, ProductField field) {
    final issue = _issues[field];
    return issue == null ? null : productIssueText(l10n, issue);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _issues = const {};
      _failure = null;
      _unchanged = false;
      _submitting = true;
    });
    final result = await widget.onSubmit(
      ProductFormInput(
        name: _name.text,
        description: _description.text,
        categoryId: _categoryId,
        price: _price.text,
        currency: _currency.text,
      ),
    );
    if (!mounted) return;
    if (result.ok) {
      widget.onDone(result.product);
      return;
    }
    setState(() {
      _submitting = false;
      _issues = result.validation;
      _failure = result.failure;
      _unchanged = result.unchanged;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final categories = ref.watch(merchantCategoriesProvider(widget.tenantCode));
    final categoriesReady = categories.status == MerchantCategoriesStatus.ready;
    final editing = widget.initial != null;
    // Clearing is not offered when the product already has a category.
    final canChooseNone = !(editing && widget.initial!.categoryId != null);
    final known = categories.categories.any((c) => c.id == _categoryId);
    return ListView(
      key: const Key('productFormList'),
      padding: const EdgeInsetsDirectional.all(16),
      children: [
        TextField(
          key: const Key('productNameField'),
          controller: _name,
          enabled: !_submitting,
          decoration: InputDecoration(
            labelText: l10n.merchantProductNameLabel,
            errorText: _issueText(l10n, ProductField.name),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('productDescriptionField'),
          controller: _description,
          enabled: !_submitting,
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: l10n.merchantProductDescriptionLabel,
            errorText: _issueText(l10n, ProductField.description),
          ),
        ),
        const SizedBox(height: 12),
        if (categoriesReady)
          DropdownButtonFormField<String?>(
            key: const Key('productCategoryField'),
            initialValue: known ? _categoryId : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.merchantProductCategoryLabel,
              errorText: _issueText(l10n, ProductField.category),
            ),
            items: [
              if (canChooseNone)
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(l10n.merchantProductCategoryNone),
                ),
              for (final c in categories.categories)
                DropdownMenuItem<String?>(
                  key: Key('productCategoryOption_${c.id}'),
                  value: c.id,
                  child: Text(
                    c.isDraft
                        ? l10n.merchantProductCategoryDraftOption(
                            isolateBidi(c.name),
                          )
                        : isolateBidi(c.name),
                  ),
                ),
            ],
            onChanged: _submitting
                ? null
                : (v) => setState(() => _categoryId = v),
          )
        else
          Text(
            categories.status == MerchantCategoriesStatus.error
                ? l10n.merchantProductCategoriesUnavailable
                : l10n.merchantProductsLoading,
            key: const Key('productCategoryUnavailable'),
          ),
        if (!categoriesReady && _issues[ProductField.category] != null)
          Text(_issueText(l10n, ProductField.category)!),
        const SizedBox(height: 12),
        TextField(
          key: const Key('productPriceField'),
          controller: _price,
          enabled: !_submitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: l10n.merchantProductPriceLabel,
            errorText: _issueText(l10n, ProductField.price),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('productCurrencyField'),
          controller: _currency,
          enabled: !_submitting,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            _UpperCaseFormatter(),
            LengthLimitingTextInputFormatter(3),
          ],
          decoration: InputDecoration(
            labelText: l10n.merchantProductCurrencyLabel,
            errorText: _issueText(l10n, ProductField.currency),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final code in quickCurrencies)
              ActionChip(
                key: Key('productCurrencyChip_$code'),
                label: Text(code),
                onPressed: _submitting
                    ? null
                    : () => setState(() => _currency.text = code),
              ),
          ],
        ),
        if (_failure != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Text(
              productFailureText(l10n, _failure!),
              key: const Key('productFormFailure'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_unchanged)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Text(
              l10n.merchantProductNoChanges,
              key: const Key('productFormNoChanges'),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('productSubmitButton'),
          onPressed: _submitting ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
