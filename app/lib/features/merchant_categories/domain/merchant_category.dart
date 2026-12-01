/// Category lifecycle status. The backend has exactly two states (IP-7 M2):
/// DRAFT and PUBLISHED. Anything else is a contract violation.
enum CategoryStatus {
  draft,
  published;

  static CategoryStatus? fromWire(Object? value) => switch (value) {
    'DRAFT' => CategoryStatus.draft,
    'PUBLISHED' => CategoryStatus.published,
    _ => null,
  };
}

/// One merchant category as the backend returned it (CategoryRecord). The
/// tenant id and creator id in the record are deliberately not kept: tenant
/// context comes from the route and the authenticated session only.
class MerchantCategory {
  const MerchantCategory({
    required this.id,
    required this.name,
    required this.status,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final CategoryStatus status;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isDraft => status == CategoryStatus.draft;
  bool get isPublished => status == CategoryStatus.published;

  /// Which actions the UI offers. The backend stays the authority: it answers
  /// INVALID_STATE when a stale screen tries something that is not allowed.
  /// Rename is allowed in any state; publish and delete only for DRAFT;
  /// unpublish only for PUBLISHED.
  bool get canRename => true;
  bool get canPublish => isDraft;
  bool get canUnpublish => isPublished;
  bool get canDelete => isDraft;
}

/// Backend name rule: 1 to 120 characters. The client trims and rejects a
/// blank name before any request.
const int categoryNameMaxLength = 120;

enum CategoryNameIssue { empty, tooLong }

/// Returns the first problem with [raw], or null when it can be sent.
CategoryNameIssue? validateCategoryName(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return CategoryNameIssue.empty;
  if (name.length > categoryNameMaxLength) return CategoryNameIssue.tooLong;
  return null;
}
