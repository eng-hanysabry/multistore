import 'dart:typed_data';

import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/features/merchant_logo/domain/store_logo.dart';

/// Tenant-bound store logo operations (IP-7 M7). The tenant code is a path
/// segment only; identity comes from the session token. Implementations throw
/// typed AppErrors. The media types ([ImageKind], [OperationCancel]) are the
/// M4 ones, reused through the merchant_media barrel (boundary rule).
abstract class MerchantLogoRepository {
  /// POST /t/{tc}/merchant/branding/logo (multipart part "file"; 201). One
  /// call stores the image AND attaches it as the current logo; a previous
  /// logo is replaced. Sends an Idempotency-Key.
  Future<StoreLogo> upload(
    String tenantCode, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  });

  /// DELETE /t/{tc}/merchant/branding/logo (204, idempotent). [cancel]
  /// aborts the request at the transport; the outcome is then unknown, so
  /// the caller keeps the idempotency key for the retry.
  Future<void> remove(
    String tenantCode, {
    required String idempotencyKey,
    OperationCancel? cancel,
  });

  /// The current logo bytes (display rendition) through the tenant-scoped
  /// public path the backend defines.
  Future<Uint8List> logoBytes(String tenantCode);
}
