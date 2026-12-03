import 'dart:typed_data';

import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';

/// Tenant-bound product image operations (IP-7 M4). The tenant code is a path
/// segment only; identity comes from the session token. Implementations throw
/// typed AppErrors.
abstract class MerchantMediaRepository {
  /// GET /t/{tc}/merchant/products/{id}/media: ACTIVE images only.
  Future<List<MerchantMedia>> list(String tenantCode, String productId);

  /// POST .../media (multipart part "file"; 201). Sends an Idempotency-Key.
  Future<MerchantMedia> upload(
    String tenantCode,
    String productId, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  });

  /// POST .../media/{mediaId}/replace (multipart part "file"; 200).
  Future<MerchantMedia> replace(
    String tenantCode,
    String productId,
    String mediaId, {
    required Uint8List bytes,
    required ImageKind kind,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  });

  /// DELETE .../media/{mediaId} (204). Sends an Idempotency-Key.
  Future<void> delete(
    String tenantCode,
    String productId,
    String mediaId, {
    required String idempotencyKey,
  });

  /// The image bytes (thumb rendition) through the tenant-scoped API path.
  Future<Uint8List> thumbnail(
    String tenantCode,
    String productId,
    String mediaId,
  );
}
