import 'package:multistore_app/features/merchant_branding/data/merchant_branding_api.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_dtos.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding_repository.dart';

class MerchantBrandingRepositoryImpl implements MerchantBrandingRepository {
  MerchantBrandingRepositoryImpl(this._api);

  final MerchantBrandingApi _api;

  @override
  Future<MerchantBranding?> get(String tenantCode) async {
    final json = await _api.get(tenantCode);
    return json == null ? null : merchantBrandingFromJson(json);
  }

  @override
  Future<MerchantBranding> update(
    String tenantCode,
    BrandingInput input, {
    String? logoMediaId,
  }) async => merchantBrandingFromJson(
    await _api.update(
      tenantCode,
      brandingUpdateBody(input, logoMediaId: logoMediaId),
    ),
  );
}
