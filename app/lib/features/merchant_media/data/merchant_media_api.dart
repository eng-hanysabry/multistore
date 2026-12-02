import 'dart:typed_data';

import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';

/// Thin transport for the merchant product media endpoints (IP-7 M4) over the
/// shared [ApiClient]. The tenant code and ids are only ever path segments;
/// the image URL is built here from them, never taken from a response.
class MerchantMediaApi {
  MerchantMediaApi(this._client);

  final ApiClient _client;

  static const _idempotencyHeader = 'Idempotency-Key';
  static const _field = 'file';

  /// The file name sent with the part. The local file name is never used: it
  /// can carry device paths or personal data.
  static String uploadName(ImageKind kind) => 'product-image.${kind.extension}';

  String _base(String tenantCode, String productId) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/products/'
      '${Uri.encodeComponent(productId)}/media';

  RequestCancel? _bridge(OperationCancel? cancel) {
    if (cancel == null) return null;
    final request = RequestCancel();
    cancel.attach(request.cancel);
    return request;
  }

  Future<List<Object?>> list(String tenantCode, String productId) =>
      _client.getJsonList(_base(tenantCode, productId));

  Future<Map<String, dynamic>> upload(
    String tenantCode,
    String productId, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) => _client.postMultipart(
    _base(tenantCode, productId),
    field: _field,
    bytes: bytes,
    filename: uploadName(kind),
    mimeType: kind.mimeType,
    headers: {_idempotencyHeader: idempotencyKey},
    onSendProgress: onProgress,
    cancel: _bridge(cancel),
  );

  Future<Map<String, dynamic>> replace(
    String tenantCode,
    String productId,
    String mediaId, {
    required Uint8List bytes,
    required ImageKind kind,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) => _client.postMultipart(
    '${_base(tenantCode, productId)}/${Uri.encodeComponent(mediaId)}/replace',
    field: _field,
    bytes: bytes,
    filename: uploadName(kind),
    mimeType: kind.mimeType,
    onSendProgress: onProgress,
    cancel: _bridge(cancel),
  );

  Future<void> delete(
    String tenantCode,
    String productId,
    String mediaId,
    String idempotencyKey,
  ) => _client.deleteNoContent(
    '${_base(tenantCode, productId)}/${Uri.encodeComponent(mediaId)}',
    headers: {_idempotencyHeader: idempotencyKey},
  );

  /// GET /t/{tc}/products/{id}/media/{mediaId}/image?size=thumb. The session
  /// token is attached by the shared client, so the backend decides what this
  /// merchant may see (drafts included).
  Future<Uint8List> thumbnail(
    String tenantCode,
    String productId,
    String mediaId,
  ) => _client.getBytes(
    '/t/${Uri.encodeComponent(tenantCode)}/products/'
    '${Uri.encodeComponent(productId)}/media/${Uri.encodeComponent(mediaId)}/image',
    queryParameters: const {'size': 'thumb'},
  );
}
