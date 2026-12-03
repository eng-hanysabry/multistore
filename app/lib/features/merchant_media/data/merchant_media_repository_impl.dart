import 'package:multistore_app/core/error/app_error.dart';

import 'dart:typed_data';

import 'package:multistore_app/features/merchant_media/data/merchant_media_api.dart';
import 'package:multistore_app/features/merchant_media/data/merchant_media_dtos.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media_repository.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';

class MerchantMediaRepositoryImpl implements MerchantMediaRepository {
  MerchantMediaRepositoryImpl(this._api);

  final MerchantMediaApi _api;

  @override
  Future<List<MerchantMedia>> list(String tenantCode, String productId) async =>
      merchantMediaListFromJson(
        await _api.list(tenantCode, productId),
        productId: productId,
      );

  @override
  Future<MerchantMedia> upload(
    String tenantCode,
    String productId, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) async => merchantMediaFromJson(
    await _api.upload(
      tenantCode,
      productId,
      bytes: bytes,
      kind: kind,
      idempotencyKey: idempotencyKey,
      onProgress: onProgress,
      cancel: cancel,
    ),
    productId: productId,
  );

  @override
  Future<MerchantMedia> replace(
    String tenantCode,
    String productId,
    String mediaId, {
    required Uint8List bytes,
    required ImageKind kind,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) async {
    final media = merchantMediaFromJson(
      await _api.replace(
        tenantCode,
        productId,
        mediaId,
        bytes: bytes,
        kind: kind,
        onProgress: onProgress,
        cancel: cancel,
      ),
      productId: productId,
    );
    // The answer must be about the image that was replaced.
    if (media.id != mediaId) throw const InvalidDataError();
    return media;
  }

  @override
  Future<void> delete(
    String tenantCode,
    String productId,
    String mediaId, {
    required String idempotencyKey,
  }) => _api.delete(tenantCode, productId, mediaId, idempotencyKey);

  @override
  Future<Uint8List> thumbnail(
    String tenantCode,
    String productId,
    String mediaId,
  ) => _api.thumbnail(tenantCode, productId, mediaId);
}
