import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/branding/data/branding_dtos.dart';
import 'package:multistore_app/features/branding/data/store_profile_api.dart';
import 'package:multistore_app/features/branding/domain/branding_models.dart';

class BrandingRepositoryImpl implements BrandingRepository {
  BrandingRepositoryImpl(this._api);

  final StoreProfileApi _api;

  @override
  Future<StoreProfile?> getStoreProfile(String tenantCode) async {
    try {
      final json = await _api.getStoreProfile(tenantCode);
      return storeProfileFromJson(json);
    } on ApiError catch (e) {
      // A tenant with no published branding and no contact details answers
      // 404: that is "no profile", not a failure (default theme applies).
      if (e.isNotFound) return null;
      rethrow;
    }
  }
}
