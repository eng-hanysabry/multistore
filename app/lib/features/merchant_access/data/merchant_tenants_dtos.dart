import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';

/// Contract-shaped parsing for GET /me/merchant/tenants (IP-7 M1). Any
/// deviation from `MerchantTenantDto` is an [InvalidDataError], never a guess.

/// One item: `tenantCode`, `name` and `status` are required strings, and
/// `status` must be the documented value.
MerchantTenant merchantTenantFromJson(Map<String, dynamic> json) {
  final code = json['tenantCode'];
  final name = json['name'];
  final status = MerchantTenantStatus.tryParse(json['status']);
  if (code is! String || code.isEmpty) throw const InvalidDataError();
  if (name is! String || name.isEmpty) throw const InvalidDataError();
  if (status == null) throw const InvalidDataError();
  return MerchantTenant(tenantCode: code, name: name, status: status);
}

/// The whole list: one invalid item rejects the ENTIRE answer, so a partial
/// or half-understood store list is never shown or cached.
List<MerchantTenant> merchantTenantsFromJson(List<Object?> items) => [
  for (final item in items)
    if (item is Map<String, dynamic>)
      merchantTenantFromJson(item)
    else
      throw const InvalidDataError(),
];
