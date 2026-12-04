import 'package:dio/dio.dart';

import 'fake_http_adapter.dart';

/// Stateful stand-in for the merchant branding endpoints and the public
/// store profile, following the real service rules (api/src/modules/branding):
/// GET returns the record or an empty body when none exists; PATCH replaces
/// the WHOLE record (an omitted secondaryColor or logoMediaId becomes null),
/// name 1..200, colors exactly `#RRGGBB`, unknown fields rejected with a plain
/// 400. No network is involved.
class FakeBrandingBackend {
  FakeBrandingBackend({this.tenantCode = 'acme'});

  final String tenantCode;

  Map<String, Object?>? record;
  final List<({String method, String path, Object? body})> seen = [];
  final List<({bool Function(String m, String p) match, FakeResponse res})>
  _injected = [];

  String get base => '/t/$tenantCode/merchant/branding';
  String get publicPath => '/t/$tenantCode/store-profile';

  void setRecord({
    String name = 'Acme',
    String primary = '#112233',
    String? secondary = '#AABBCC',
    String? logo,
  }) {
    record = {
      'displayName': name,
      'primaryColor': primary,
      'secondaryColor': secondary,
      'logoMediaId': logo,
      'updatedAt': '2026-12-01T10:00:00.000Z',
    };
  }

  void failNext(String method, FakeResponse res) =>
      _injected.add((match: (m, p) => m == method && p == base, res: res));

  int count(String method) =>
      seen.where((r) => r.method == method && r.path == base).length;

  static FakeResponse error(int status, String code) => FakeResponse(status, {
    'code': code,
    'message': 'Failed.',
    'requestId': 'req-1',
  });

  static bool _hex(Object? v) =>
      v is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v);

  FakeResponse? handle(RequestOptions o, Object? body) {
    final path = o.uri.path;
    if (path == publicPath) {
      final r = record;
      if (r == null) return error(404, 'NOT_FOUND');
      final logo = r['logoMediaId'];
      return FakeResponse(200, {
        'displayName': r['displayName'],
        'primaryColor': r['primaryColor'],
        'secondaryColor': r['secondaryColor'],
        // The real contract: present only when a servable logo exists.
        'logoUrl': logo is String ? '/t/$tenantCode/branding/logo' : null,
        'contactDetails': <String, Object?>{},
      });
    }
    if (path != base) return null;
    seen.add((method: o.method, path: path, body: body));
    for (var i = 0; i < _injected.length; i++) {
      if (_injected[i].match(o.method, path)) {
        return _injected.removeAt(i).res;
      }
    }
    if (o.method == 'GET') {
      return FakeResponse(200, record ?? '');
    }
    if (o.method == 'PATCH') {
      final b = body;
      if (b is! Map) return error(400, 'VALIDATION');
      const allowed = {
        'displayName',
        'primaryColor',
        'secondaryColor',
        'logoMediaId',
      };
      if (b.keys.any((k) => !allowed.contains(k))) {
        return const FakeResponse(400, {'message': 'bad', 'statusCode': 400});
      }
      final name = b['displayName'];
      if (name is! String || name.isEmpty || name.length > 200) {
        return error(400, 'VALIDATION');
      }
      if (!_hex(b['primaryColor'])) return error(400, 'VALIDATION');
      final sec = b['secondaryColor'];
      if (sec != null && !_hex(sec)) return error(400, 'VALIDATION');
      record = {
        'displayName': name,
        'primaryColor': b['primaryColor'],
        'secondaryColor': sec,
        'logoMediaId': b['logoMediaId'],
        'updatedAt': '2026-12-03T10:00:00.000Z',
      };
      return FakeResponse(200, record!);
    }
    return null;
  }
}
