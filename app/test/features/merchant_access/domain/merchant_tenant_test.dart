import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';

void main() {
  test('only ACTIVE is a documented status', () {
    expect(MerchantTenantStatus.values, [MerchantTenantStatus.active]);
    expect(MerchantTenantStatus.active.wire, 'ACTIVE');
  });
  test('tryParse ACTIVE', () {
    expect(
      MerchantTenantStatus.tryParse('ACTIVE'),
      MerchantTenantStatus.active,
    );
  });
  for (final v in [null, '', 'active', 'SUSPENDED', 'INACTIVE', 1, false]) {
    test('tryParse rejects $v', () {
      expect(MerchantTenantStatus.tryParse(v), isNull);
    });
  }
  test('model keeps fields and toString shows only the code', () {
    const t = MerchantTenant(
      tenantCode: 'acme',
      name: 'Acme Store',
      status: MerchantTenantStatus.active,
    );
    expect(t.tenantCode, 'acme');
    expect(t.name, 'Acme Store');
    expect(t.toString(), 'MerchantTenant(acme)');
  });
}
