import 'package:dio/dio.dart';

import 'fake_branding_backend.dart';
import 'fake_http_adapter.dart';
import 'fake_media_backend.dart';

/// Stateful in-memory stand-in for the merchant store logo endpoints and the
/// public logo read (IP-7 M7), following the real rules
/// (api/src/modules/media/presentation/merchant-logo.controller.ts and
/// api/src/modules/branding/presentation/public-branding.controller.ts):
///
/// - POST /t/{tc}/merchant/branding/logo stores AND attaches in one call
///   (201; `logoMediaId` of the branding record is set; a previous logo is
///   replaced), 409 BRANDING_REQUIRED when there is no branding record, and a
///   replayed Idempotency-Key returns the FIRST response.
/// - DELETE /t/{tc}/merchant/branding/logo answers 204, also when there is
///   no logo (idempotent), and clears `logoMediaId`.
/// - GET /t/{tc}/branding/logo serves bytes only while a logo exists, else
///   404 NOT_FOUND.
///
/// No network is involved.
class FakeLogoBackend {
  FakeLogoBackend(this.branding);

  final FakeBrandingBackend branding;

  /// Current logo media id (mirrors store_branding.logo_media_id).
  String? get logoMediaId => branding.record?['logoMediaId'] as String?;

  final Map<String, FakeResponse> _idempotent = {};
  final List<
    ({bool Function(String method, String path) matcher, FakeResponse response})
  >
  _injected = [];
  int _next = 1;

  /// Every logo write request: (method, path, idempotency key).
  final List<({String method, String path, String? key})> seen = [];

  /// Logo bytes request paths (with query).
  final List<String> bytesRequests = [];

  static const logoIdPrefix = '66666666-6666-4666-8666-';
  static String logoId(int n) =>
      '$logoIdPrefix${n.toString().padLeft(12, '0')}';

  void failNext(
    bool Function(String method, String path) matcher,
    FakeResponse response,
  ) => _injected.add((matcher: matcher, response: response));

  static FakeResponse error(int status, String code) => FakeResponse(status, {
    'code': code,
    'message': 'Failed.',
    'requestId': 'req-1',
  });

  int count(String method) => seen.where((r) => r.method == method).length;

  /// Install by chaining BEFORE the branding handler:
  /// `adapter.handler = (o, b) => logo.handle(o, b) ?? branding.handle(o, b) ?? ...`
  FakeResponse? handle(RequestOptions o, Object? body) {
    final path = o.uri.path;
    final writePath = RegExp(r'^/t/[^/]+/merchant/branding/logo$');
    final readPath = RegExp(r'^/t/[^/]+/branding/logo$');
    if (!writePath.hasMatch(path) && !readPath.hasMatch(path)) return null;
    for (var i = 0; i < _injected.length; i++) {
      if (_injected[i].matcher(o.method, path)) {
        seen.add((method: o.method, path: path, key: _key(o)));
        return _injected.removeAt(i).response;
      }
    }
    if (readPath.hasMatch(path) && !writePath.hasMatch(path)) {
      bytesRequests.add('$path?${o.uri.query}');
      if (logoMediaId == null) return error(404, 'NOT_FOUND');
      return FakeResponse(200, '', bytes: tinyPng);
    }
    if (o.method == 'POST') {
      final key = _key(o);
      seen.add((method: o.method, path: path, key: key));
      if (branding.record == null) return error(409, 'BRANDING_REQUIRED');
      if (key != null && _idempotent.containsKey('up:$key')) {
        return _idempotent['up:$key']!;
      }
      final id = logoId(_next++);
      branding.record = {...branding.record!, 'logoMediaId': id};
      final response = FakeResponse(201, {
        'id': id,
        'kind': 'STORE_LOGO',
        'status': 'ACTIVE',
        'contentType': 'image/webp',
        'byteSize': 1234,
        'widthPx': 512,
        'heightPx': 512,
        'createdAt': '2026-12-04T18:30:00.000Z',
        'logoUrl': '/t/${branding.tenantCode}/branding/logo',
      });
      if (key != null) _idempotent['up:$key'] = response;
      return response;
    }
    if (o.method == 'DELETE') {
      final key = _key(o);
      seen.add((method: o.method, path: path, key: key));
      if (key != null && _idempotent.containsKey('del:$key')) {
        return _idempotent['del:$key']!;
      }
      if (branding.record != null) {
        branding.record = {...branding.record!, 'logoMediaId': null};
      }
      const response = FakeResponse(204, '');
      if (key != null) _idempotent['del:$key'] = response;
      return response;
    }
    return null;
  }

  String? _key(RequestOptions o) => o.headers['Idempotency-Key'] as String?;
}
