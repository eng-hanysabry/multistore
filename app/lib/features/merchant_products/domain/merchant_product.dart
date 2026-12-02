/// Product lifecycle status. The backend has exactly two states (IP-7 M3):
/// DRAFT and PUBLISHED. Anything else is a contract violation.
enum ProductStatus {
  draft,
  published;

  static ProductStatus? fromWire(Object? value) => switch (value) {
    'DRAFT' => ProductStatus.draft,
    'PUBLISHED' => ProductStatus.published,
    _ => null,
  };
}

/// One merchant product as the backend returned it (ProductRecord). The
/// tenant id and creator id are deliberately not kept: tenant context comes
/// from the route and the authenticated session only. [priceAmount] is the
/// backend's decimal STRING (or null), never converted to a double.
class MerchantProduct {
  const MerchantProduct({
    required this.id,
    required this.name,
    required this.status,
    this.categoryId,
    this.description,
    this.priceAmount,
    this.priceCurrency,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final ProductStatus status;
  final String? categoryId;
  final String? description;
  final String? priceAmount;
  final String? priceCurrency;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isDraft => status == ProductStatus.draft;
  bool get isPublished => status == ProductStatus.published;

  /// Which actions the UI offers. The backend stays the authority: it answers
  /// INVALID_STATE when a stale screen tries something that is not allowed.
  /// Edit, delete and publish only for DRAFT; unpublish only for PUBLISHED.
  bool get canEdit => isDraft;
  bool get canDelete => isDraft;
  bool get canPublish => isDraft;
  bool get canUnpublish => isPublished;
}
