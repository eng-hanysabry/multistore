import 'dart:typed_data';

import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/features/merchant_logo/data/merchant_logo_api.dart';
import 'package:multistore_app/features/merchant_logo/data/store_logo_dto.dart';
import 'package:multistore_app/features/merchant_logo/domain/merchant_logo_repository.dart';
import 'package:multistore_app/features/merchant_logo/domain/store_logo.dart';

class MerchantLogoRepositoryImpl implements MerchantLogoRepository {
  MerchantLogoRepositoryImpl(this._api);

  final MerchantLogoApi _api;

  @override
  Future<StoreLogo> upload(
    String tenantCode, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) async => storeLogoFromJson(
    await _api.upload(
      tenantCode,
      bytes: bytes,
      kind: kind,
      idempotencyKey: idempotencyKey,
      onProgress: onProgress,
      cancel: cancel,
    ),
  );

  @override
  Future<void> remove(
    String tenantCode, {
    required String idempotencyKey,
    OperationCancel? cancel,
  }) => _api.remove(tenantCode, idempotencyKey: idempotencyKey, cancel: cancel);

  @override
  Future<Uint8List> logoBytes(String tenantCode) => _api.logoBytes(tenantCode);
}
