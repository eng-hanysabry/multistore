/// One ACTIVE product image as the backend returned it. The backend's
/// storage keys, file names and image URLs are deliberately not kept: the
/// image is always fetched through the tenant-scoped API path built from the
/// route, never from a server-supplied string.
class MerchantMedia {
  const MerchantMedia({
    required this.id,
    required this.productId,
    required this.contentType,
    this.byteSize,
    this.widthPx,
    this.heightPx,
    this.createdAt,
  });

  final String id;
  final String productId;
  final String contentType;
  final int? byteSize;
  final int? widthPx;
  final int? heightPx;
  final DateTime? createdAt;
}
