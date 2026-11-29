import 'package:multistore_app/features/merchant_access/data/merchant_tenants_api.dart';
import 'package:multistore_app/features/merchant_access/data/merchant_tenants_dtos.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_access_repository.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';

/// [MerchantAccessRepository] over [MerchantTenantsApi]. The API layer already
/// throws typed AppErrors, so this only parses the contract shape.
class MerchantAccessRepositoryImpl implements MerchantAccessRepository {
  MerchantAccessRepositoryImpl(this._api);

  final MerchantTenantsApi _api;

  @override
  Future<List<MerchantTenant>> listTenants() async =>
      merchantTenantsFromJson(await _api.listTenants());
}
