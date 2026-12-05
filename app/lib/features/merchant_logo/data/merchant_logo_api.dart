import 'dart:typed_data';

import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

/// Thin transport for the merchant store logo endpoints (IP-7 M7) over the
/// shared [ApiClient]. The tenant code is only ever a path segment; no tenant
/// id, user id or tenant header is sent.
///
/// Contract (api/src/modules/media/presentation/merchant-logo.controller.ts):
/// POST and DELETE `/t/{tenantCode}/merchant/branding/logo`. The POST stores
/// the image AND makes it the current store logo in one atomic transaction
/// (a previous logo is replaced); there is no separate attach step.
class MerchantLogoApi {
  MerchantLogoApi(this._client);

  final ApiClient _client;

  static const _idempotencyHeader = 'Idempotency-Key';
  static const _field = 'file';

  /// The file name sent with the part. The local file name is never used: it
  /// can carry device paths or personal data.
  static String uploadName(ImageKind kind) => 'store-logo.${kind.extension}';

  String _path(String tenantCode) =>
      '/t/${Uri.encodeComponent(tenantCode)}/merchant/branding/logo';

  /// MerchantLogoController_upload (201). Sends an Idempotency-Key.
  Future<Map<String, dynamic>> upload(
    String tenantCode, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) {
    RequestCancel? request;
    if (cancel != null) {
      request = RequestCancel();
      cancel.attach(request.cancel);
    }
    return _client.postMultipart(
      _path(tenantCode),
      field: _field,
      bytes: bytes,
      filename: uploadName(kind),
      mimeType: kind.mimeType,
      headers: {_idempotencyHeader: idempotencyKey},
      onSendProgress: onProgress,
      cancel: request,
    );
  }

  /// MerchantLogoController_remove (204). Sends an Idempotency-Key. The
  /// backend also answers 204 when there is no logo (idempotent). [cancel]
  /// aborts the request at the transport (same [OperationCancel] wiring as
  /// the upload); a cancelled request does NOT prove the server kept the
  /// logo, so the caller treats it as outcome unknown and keeps the key.
  Future<void> remove(
    String tenantCode, {
    required String idempotencyKey,
    OperationCancel? cancel,
  }) {
    RequestCancel? request;
    if (cancel != null) {
      request = RequestCancel();
      cancel.attach(request.cancel);
    }
    return _client.deleteNoContent(
      _path(tenantCode),
      headers: {_idempotencyHeader: idempotencyKey},
      cancel: request,
    );
  }

  /// PublicBrandingController_serveLogo: GET /t/{tc}/branding/logo?size=...
  /// The session token is attached by the shared client; the backend decides
  /// what this caller may see. 404 when the store has no servable logo.
  Future<Uint8List> logoBytes(String tenantCode, {String size = 'display'}) =>
      _client.getBytes(
        '/t/${Uri.encodeComponent(tenantCode)}/branding/logo',
        queryParameters: {'size': size},
      );
}
