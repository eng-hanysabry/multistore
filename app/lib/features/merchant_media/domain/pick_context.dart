import 'dart:convert';

/// The minimum that must outlive a process restart while the Android gallery
/// is open: which store and product the pick belongs to, and whether it was a
/// replace. No file path, no bytes, no token. It is deleted as soon as the
/// pick returns, is recovered, is refused or expires.
class PickContext {
  const PickContext({
    required this.tenantCode,
    required this.productId,
    required this.startedAt,
    this.replaceMediaId,
  });

  final String tenantCode;
  final String productId;
  final String? replaceMediaId;
  final DateTime startedAt;

  /// A pick older than this is not recovered: the user has moved on.
  static const maxAge = Duration(minutes: 30);

  bool isExpired(DateTime now) => now.difference(startedAt) > maxAge;

  String encode() => jsonEncode({
    'tenantCode': tenantCode,
    'productId': productId,
    'startedAt': startedAt.toUtc().toIso8601String(),
    if (replaceMediaId != null) 'replaceMediaId': replaceMediaId,
  });

  /// Null for anything that is not a well-formed record.
  static PickContext? decode(String? raw) {
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final tenant = map['tenantCode'];
      final product = map['productId'];
      final started = map['startedAt'];
      final replace = map['replaceMediaId'];
      if (tenant is! String || tenant.isEmpty) return null;
      if (product is! String || product.isEmpty) return null;
      if (started is! String) return null;
      if (replace != null && (replace is! String || replace.isEmpty)) {
        return null;
      }
      final at = DateTime.tryParse(started);
      if (at == null) return null;
      return PickContext(
        tenantCode: tenant,
        productId: product,
        startedAt: at,
        replaceMediaId: replace as String?,
      );
    } on FormatException {
      return null;
    }
  }
}
