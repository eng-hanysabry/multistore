import 'package:multistore_app/features/merchant_contact/data/merchant_contact_api.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_dtos.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact_repository.dart';

class MerchantContactRepositoryImpl implements MerchantContactRepository {
  MerchantContactRepositoryImpl(this._api);

  final MerchantContactApi _api;

  @override
  Future<MerchantContact> get(String tenantCode) async {
    final json = await _api.get(tenantCode);
    return json == null
        ? const MerchantContact()
        : merchantContactFromJson(json);
  }

  @override
  Future<MerchantContact> replace(
    String tenantCode,
    MerchantContact contact,
  ) async => merchantContactFromJson(
    await _api.replace(tenantCode, merchantContactBody(contact)),
  );
}
