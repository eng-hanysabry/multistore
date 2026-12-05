/// One confirmed store logo as the backend returned it (IP-7 M7). Pure Dart:
/// no Flutter, no dio. The backend's storage keys, file names and URLs are
/// deliberately not kept: the logo bytes are always fetched through the
/// tenant-scoped public path built from the route, never from a server
/// string (the M4 rule).
class StoreLogo {
  const StoreLogo({
    required this.id,
    required this.contentType,
    this.byteSize,
    this.widthPx,
    this.heightPx,
    this.createdAt,
  });

  final String id;
  final String contentType;
  final int? byteSize;
  final int? widthPx;
  final int? heightPx;
  final DateTime? createdAt;
}
