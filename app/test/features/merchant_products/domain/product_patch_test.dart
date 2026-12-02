import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';
import 'package:multistore_app/features/merchant_products/domain/product_patch.dart';

const _cat = '00000001-0000-4000-8000-000000000000';
const _cat2 = '00000002-0000-4000-8000-000000000000';

MerchantProduct _p({
  String? description,
  String? categoryId,
  String? amount,
  String? currency,
}) => MerchantProduct(
  id: 'p',
  name: 'Shoe',
  status: ProductStatus.draft,
  description: description,
  categoryId: categoryId,
  priceAmount: amount,
  priceCurrency: currency,
);

ProductFormInput _in({
  String name = 'Shoe',
  String description = '',
  String? category,
  String price = '',
  String currency = '',
}) => ProductFormInput(
  name: name,
  description: description,
  categoryId: category,
  price: price,
  currency: currency,
);

void main() {
  test('nothing changed: empty plan, no request', () {
    final plan = planProductPatch(
      _p(description: 'd', categoryId: _cat, amount: '10.500', currency: 'EGP'),
      _in(description: 'd', category: _cat, price: '10.5', currency: 'EGP'),
    );
    expect(plan.ok, isTrue);
    expect(plan.hasChanges, isFalse);
  });
  test('only changed fields are sent', () {
    final plan = planProductPatch(
      _p(description: 'd'),
      _in(name: 'Boot', description: 'd'),
    );
    expect(plan.body, {'name': 'Boot'});
  });
  test('adding a field to an empty product sends just that field', () {
    final plan = planProductPatch(
      _p(),
      _in(description: 'new', category: _cat),
    );
    expect(plan.body, {'description': 'new', 'categoryId': _cat});
  });
  test('price change sends the amount and currency together as a number', () {
    final plan = planProductPatch(
      _p(amount: '10.000', currency: 'EGP'),
      _in(price: '12.25', currency: 'EGP'),
    );
    expect(plan.body, {'priceAmount': 12.25, 'priceCurrency': 'EGP'});
    final cur = planProductPatch(
      _p(amount: '10.000', currency: 'EGP'),
      _in(price: '10', currency: 'USD'),
    );
    expect(cur.body, {'priceAmount': 10, 'priceCurrency': 'USD'});
  });
  test('category can be changed to another category', () {
    final plan = planProductPatch(_p(categoryId: _cat), _in(category: _cat2));
    expect(plan.body, {'categoryId': _cat2});
  });
  test('clearing a field with a value is blocked and sends no null', () {
    final plan = planProductPatch(
      _p(description: 'd', categoryId: _cat, amount: '1.000', currency: 'EGP'),
      _in(),
    );
    expect(plan.ok, isFalse);
    expect(plan.body, isEmpty);
    expect(plan.issues[ProductField.description], ProductIssue.cannotClear);
    expect(plan.issues[ProductField.category], ProductIssue.cannotClear);
    expect(plan.issues[ProductField.price], ProductIssue.cannotClear);
  });
  test('empty description on a product without one is not a change', () {
    expect(planProductPatch(_p(), _in()).hasChanges, isFalse);
  });
  test('invalid input is reported by the shared validator', () {
    final plan = planProductPatch(_p(), _in(price: '1.2345', currency: 'EGP'));
    expect(plan.issues[ProductField.price], ProductIssue.priceTooManyDecimals);
  });
}
