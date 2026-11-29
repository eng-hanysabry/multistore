import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_access/data/merchant_tenants_dtos.dart';

Map<String, dynamic> _ok([Map<String, Object?> over = const {}]) => {
  'tenantCode': 'acme',
  'name': 'Acme',
  'status': 'ACTIVE',
  ...over,
};

void main() {
  test('parses one item', () {
    final t = merchantTenantFromJson(_ok());
    expect(t.tenantCode, 'acme');
    expect(t.name, 'Acme');
  });
  test('ignores unknown extra fields', () {
    expect(
      merchantTenantFromJson(_ok({'tenantId': 'x', 'sales': 5})).tenantCode,
      'acme',
    );
  });
  test('empty list parses to empty', () {
    expect(merchantTenantsFromJson(const []), isEmpty);
  });
  test('keeps backend order', () {
    final l = merchantTenantsFromJson([
      _ok({'tenantCode': 'b', 'name': 'B'}),
      _ok({'tenantCode': 'a', 'name': 'A'}),
    ]);
    expect(l.map((t) => t.tenantCode), ['b', 'a']);
  });
  final bad = <String, Map<String, Object?>>{
    'missing code': {'tenantCode': null},
    'empty code': {'tenantCode': ''},
    'numeric code': {'tenantCode': 5},
    'missing name': {'name': null},
    'empty name': {'name': ''},
    'numeric name': {'name': 7},
    'missing status': {'status': null},
    'unknown status': {'status': 'SUSPENDED'},
    'lowercase status': {'status': 'active'},
    'numeric status': {'status': 1},
  };
  bad.forEach((label, over) {
    test('rejects item: $label', () {
      expect(
        () => merchantTenantFromJson(_ok(over)),
        throwsA(isA<InvalidDataError>()),
      );
    });
    test('one invalid item rejects the whole list: $label', () {
      expect(
        () => merchantTenantsFromJson([
          _ok({'tenantCode': 'good'}),
          _ok(over),
        ]),
        throwsA(isA<InvalidDataError>()),
      );
    });
  });
  for (final item in <Object?>[null, 'str', 5, <Object?>[]]) {
    test('non-object list item $item rejected', () {
      expect(
        () => merchantTenantsFromJson([item]),
        throwsA(isA<InvalidDataError>()),
      );
    });
  }
}
