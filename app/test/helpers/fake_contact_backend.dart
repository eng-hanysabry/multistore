import 'package:dio/dio.dart';

import 'fake_http_adapter.dart';

/// Stateful stand-in for the merchant contact endpoints and the public store
/// profile, following the real backend rules (api/src/modules/branding and
/// common/validation/field-policies.ts):
/// GET returns the stored object, `{}` when nothing is stored.
/// PATCH is a FULL OBJECT REPLACEMENT: only the keys that arrive are stored,
/// a key left out is cleared and `{}` clears everything. `null` and `""` are
/// rejected (they never match the phone/email rules), unknown keys are
/// rejected, phone/whatsapp match `^\+?[0-9]{8,15}$`, email is one plain
/// address of at most 254 characters. No network is involved.
class FakeContactBackend {
  FakeContactBackend({this.tenantCode = 'acme'});

  final String tenantCode;

  Map<String, Object?> stored = {};
  final List<({String method, String path, Object? body})> seen = [];
  final List<({bool Function(String m, String p) match, FakeResponse res})>
  _injected = [];

  String get base => '/t/$tenantCode/merchant/store/contact';
  String get publicPath => '/t/$tenantCode/store-profile';

  void setStored({String? phone, String? whatsapp, String? email}) {
    stored = {'phone': ?phone, 'whatsapp': ?whatsapp, 'email': ?email};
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

  static final RegExp _phone = RegExp(r'^\+?[0-9]{8,15}$');
  static final RegExp _email = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?'
    r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$',
  );

  FakeResponse? handle(RequestOptions o, Object? body) {
    final path = o.uri.path;
    if (path == publicPath) {
      return FakeResponse(200, {
        'displayName': 'Acme',
        'primaryColor': '#112233',
        'secondaryColor': null,
        'logoUrl': null,
        'contactDetails': Map<String, Object?>.from(stored),
      });
    }
    if (path != base) return null;
    seen.add((method: o.method, path: path, body: body));
    for (var i = 0; i < _injected.length; i++) {
      if (_injected[i].match(o.method, path)) {
        return _injected.removeAt(i).res;
      }
    }
    if (o.method == 'GET') return FakeResponse(200, Map.of(stored));
    if (o.method == 'PATCH') {
      final b = body;
      if (b is! Map) return error(400, 'VALIDATION');
      const allowed = {'phone', 'whatsapp', 'email'};
      if (b.keys.any((k) => !allowed.contains(k))) {
        return error(400, 'VALIDATION');
      }
      final next = <String, Object?>{};
      for (final e in b.entries) {
        final v = e.value;
        if (v is! String) return error(400, 'VALIDATION');
        final ok = e.key == 'email'
            ? v.length <= 254 && _email.hasMatch(v)
            : _phone.hasMatch(v);
        if (!ok) return error(400, 'VALIDATION');
        next[e.key as String] = v;
      }
      stored = next;
      return FakeResponse(200, Map.of(stored));
    }
    return null;
  }
}
