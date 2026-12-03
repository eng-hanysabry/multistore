import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:multistore_app/core/storage/record_storage.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

import 'fake_http_adapter.dart';
import 'fake_product_backend.dart';

/// A minimal valid PNG (1x1) used as test image content.
final Uint8List tinyPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);

/// Bytes that start like a JPEG (magic only; enough for local sniffing).
Uint8List fakeJpeg([int length = 64]) => Uint8List.fromList([
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  ...List<int>.filled(length - 4, 1),
]);

Uint8List fakeWebp() => Uint8List.fromList([
  ...'RIFF'.codeUnits,
  0,
  0,
  0,
  0,
  ...'WEBP'.codeUnits,
  ...List<int>.filled(16, 2),
]);

/// Stateful in-memory stand-in for the merchant product media endpoints. It
/// follows the real rules (ACTIVE rows only count, draft-only changes with
/// 409 MEDIA_ON_PUBLISHED_PRODUCT, 404 for an unknown product or image,
/// idempotent upload/delete) and keeps the product backend's image counter
/// in step so Publish sees the uploaded image. No network is involved.
class FakeMediaBackend {
  FakeMediaBackend(this.products, {this.tenantCode = 'acme'});

  final FakeProductBackend products;
  final String tenantCode;

  /// Product id -> media rows (JSON maps as the API returns them).
  final Map<String, List<Map<String, Object?>>> rows = {};
  final Map<String, FakeResponse> _idempotent = {};
  final List<
    ({bool Function(String method, String path) matcher, FakeResponse response})
  >
  _injected = [];
  int _next = 1;

  /// Every media request: (method, path, idempotency key, content type, raw body).
  final List<({String method, String path, String? key, String? contentType})>
  seen = [];

  /// Thumbnail request paths (with query).
  final List<String> imageRequests = [];

  static String mediaId(int n) => FakeProductBackend.uuid(0x5000 + n);

  void failNext(
    bool Function(String method, String path) matcher,
    FakeResponse response,
  ) => _injected.add((matcher: matcher, response: response));

  Map<String, Object?> add(
    String productId, {
    String status = 'ACTIVE',
    String? id,
    String? ownerProductId,
  }) {
    final row = <String, Object?>{
      'id': id ?? mediaId(_next++),
      'productId': ownerProductId ?? productId,
      'kind': 'PRODUCT_IMAGE',
      'status': status,
      'contentType': 'image/webp',
      'byteSize': 1234,
      'widthPx': 800,
      'heightPx': 600,
      'createdAt': '2026-12-01T08:00:00.000Z',
      'imageUrl': '/t/$tenantCode/products/$productId/media/x/image',
    };
    rows.putIfAbsent(productId, () => []).add(row);
    _sync(productId);
    return row;
  }

  void _sync(String productId) {
    products.images[productId] = (rows[productId] ?? const [])
        .where((r) => r['status'] == 'ACTIVE')
        .length;
  }

  int count(String method, {String? suffix}) => seen
      .where(
        (r) =>
            r.method == method && (suffix == null || r.path.endsWith(suffix)),
      )
      .length;

  String base(String productId) =>
      '/t/$tenantCode/merchant/products/$productId/media';

  Map<String, Object?>? _product(String id) =>
      products.rows.where((r) => r['id'] == id).firstOrNull;

  /// Install by chaining: `adapter.handler = (o, b) => media.handle(o, b) ?? products.handle(o, b)`.
  FakeResponse? handle(RequestOptions o, Object? body) {
    final path = o.uri.path;
    final isMediaPath = RegExp(r'^/t/[^/]+/(merchant/)?products/[^/]+/media')
        .hasMatch(path);
    if (isMediaPath) {
      for (var i = 0; i < _injected.length; i++) {
        if (_injected[i].matcher(o.method, path)) {
          if (!path.endsWith('/image')) {
            seen.add((
              method: o.method,
              path: path,
              key: o.headers['Idempotency-Key'] as String?,
              contentType: o.headers['content-type']?.toString(),
            ));
          }
          return _injected.removeAt(i).response;
        }
      }
    }
    final isImage = RegExp(r'^/t/[^/]+/products/[^/]+/media/[^/]+/image$')
        .hasMatch(path);
    if (isImage) {
      imageRequests.add('$path?${o.uri.query}');
      final parts = path.split('/');
      final pid = parts[4];
      final mid = parts[6];
      final row = (rows[pid] ?? const [])
          .where((r) => r['id'] == mid && r['status'] == 'ACTIVE')
          .firstOrNull;
      if (row == null) return FakeProductBackend.error(404, 'NOT_FOUND');
      return FakeResponse(200, '', bytes: tinyPng);
    }
    final m = RegExp(
      r'^/t/[^/]+/merchant/products/([^/]+)/media(?:/([^/]+)(/replace)?)?$',
    ).firstMatch(path);
    if (m == null) return null;
    final productId = m.group(1)!;
    final mediaPart = m.group(2);
    final isReplace = m.group(3) != null;
    final key = o.headers['Idempotency-Key'] as String?;
    seen.add((
      method: o.method,
      path: path,
      key: key,
      contentType:
          o.headers['content-type']?.toString() ??
          o.headers['Content-Type']?.toString(),
    ));
    final product = _product(productId);
    if (product == null) return FakeProductBackend.error(404, 'NOT_FOUND');
    final list = rows.putIfAbsent(productId, () => []);
    if (mediaPart == null && o.method == 'GET') {
      return FakeResponse(200, list.map(Map.of).toList());
    }
    final published = product['status'] == 'PUBLISHED';
    if (mediaPart == null && o.method == 'POST') {
      if (published) {
        return FakeProductBackend.error(409, 'MEDIA_ON_PUBLISHED_PRODUCT');
      }
      if (key != null && _idempotent.containsKey('up:$key')) {
        return _idempotent['up:$key']!;
      }
      final row = add(productId);
      final response = FakeResponse(201, Map.of(row));
      if (key != null) _idempotent['up:$key'] = response;
      return response;
    }
    final row = list.where((r) => r['id'] == mediaPart).firstOrNull;
    if (isReplace && o.method == 'POST') {
      if (published) {
        return FakeProductBackend.error(409, 'MEDIA_ON_PUBLISHED_PRODUCT');
      }
      if (row == null) return FakeProductBackend.error(404, 'NOT_FOUND');
      row['createdAt'] = '2026-12-01T09:00:00.000Z';
      row['byteSize'] = 4321;
      return FakeResponse(200, Map.of(row));
    }
    if (!isReplace && o.method == 'DELETE') {
      if (key != null && _idempotent.containsKey('del:$key')) {
        return _idempotent['del:$key']!;
      }
      if (published) {
        return FakeProductBackend.error(409, 'MEDIA_ON_PUBLISHED_PRODUCT');
      }
      if (row == null) return FakeProductBackend.error(404, 'NOT_FOUND');
      list.remove(row);
      _sync(productId);
      const response = FakeResponse(204, '');
      if (key != null) _idempotent['del:$key'] = response;
      return response;
    }
    return null;
  }
}

/// Scripted gallery: returns the queued outcomes in order.
class FakeImageSource implements ProductImageSource {
  final List<PickOutcome> queue = [];
  int calls = 0;

  /// Lost-data recovery (Android): what the next recovery returns.
  bool supportsRecovery = false;
  final List<PickOutcome> recoveryQueue = [];
  int recoveryCalls = 0;
  Object? recoveryThrows;

  /// Runs while the gallery is "open" (before the pick answers).
  Future<void> Function()? onPick;

  @override
  bool get supportsLostDataRecovery => supportsRecovery;

  @override
  Future<PickOutcome> recoverLostPick() async {
    recoveryCalls++;
    if (recoveryThrows != null) throw recoveryThrows!;
    return recoveryQueue.isEmpty
        ? const PickOutcome.cancelled()
        : recoveryQueue.removeAt(0);
  }

  @override
  Future<PickOutcome> pickFromGallery() async {
    calls++;
    await onPick?.call();
    return queue.isEmpty ? const PickOutcome.cancelled() : queue.removeAt(0);
  }
}

/// In-memory [RecordStorage]; share one instance between two containers to
/// simulate a process restart.
class FakeRecordStorage implements RecordStorage {
  final Map<String, String> values = {};
  bool failReads = false;
  bool failWrites = false;
  bool failDeletes = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('read');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('write');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDeletes) throw StateError('delete');
    values.remove(key);
  }
}
