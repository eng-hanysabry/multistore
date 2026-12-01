import 'package:dio/dio.dart';

import 'fake_http_adapter.dart';

/// One failure to inject for the next matching request.
class _Injected {
  _Injected(this.matcher, this.response);
  final bool Function(String method, String path) matcher;
  final FakeResponse response;
}

/// Stateful in-memory stand-in for the merchant category endpoints. It follows
/// the real service rules (name 1..120, publish only DRAFT, unpublish only
/// PUBLISHED, delete only DRAFT, idempotent create/publish) and records what
/// it saw, so tests can assert the exact requests. No network is involved.
class FakeCategoryBackend {
  FakeCategoryBackend({this.tenantCode = 'acme'});

  final String tenantCode;

  /// Category rows in insertion order.
  final List<Map<String, Object?>> rows = [];
  final List<_Injected> _injected = [];
  final Map<String, FakeResponse> _idempotent = {};
  int _nextId = 1;

  /// Every category request: (method, path, idempotency key, body).
  final List<({String method, String path, String? key, Object? body})> seen =
      [];

  String get base => '/t/$tenantCode/merchant/categories';

  Map<String, Object?> add(String name, {String status = 'DRAFT', String? id}) {
    final row = <String, Object?>{
      'id': id ?? 'cat-${_nextId++}',
      'tenantId': 'tenant-internal',
      'name': name,
      'status': status,
      'publishedAt': status == 'PUBLISHED' ? '2026-11-30T08:00:00.000Z' : null,
      'createdBy': 'user-internal',
      'createdAt': '2026-11-30T07:00:00.000Z',
      'updatedAt': '2026-11-30T07:00:00.000Z',
    };
    rows.add(row);
    return row;
  }

  /// Fails the next request for which [matcher] is true with [response].
  void failNext(
    bool Function(String method, String path) matcher,
    FakeResponse response,
  ) => _injected.add(_Injected(matcher, response));

  void failNextMethod(String method, FakeResponse response) =>
      failNext((m, p) => m == method && p.startsWith(base), response);

  int count(String method, {String? suffix}) => seen
      .where(
        (r) =>
            r.method == method && (suffix == null || r.path.endsWith(suffix)),
      )
      .length;

  static FakeResponse error(int status, String code, [String? message]) =>
      FakeResponse(status, {
        'code': code,
        'message': message ?? 'Failed.',
        'requestId': 'req-1',
      });

  /// Install as `adapter.handler = backend.handle`.
  FakeResponse? handle(RequestOptions o, Object? body) {
    final path = o.uri.path;
    if (!path.startsWith(base)) return null;
    final key = o.headers['Idempotency-Key'] as String?;
    seen.add((method: o.method, path: path, key: key, body: body));
    for (var i = 0; i < _injected.length; i++) {
      if (_injected[i].matcher(o.method, path)) {
        return _injected.removeAt(i).response;
      }
    }
    final rest = path.substring(base.length);
    if (rest.isEmpty) {
      if (o.method == 'GET') return FakeResponse(200, rows.map(_pub).toList());
      if (o.method == 'POST') return _create(body, key);
    }
    final parts = rest.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    final row = rows.where((r) => r['id'] == parts.first).firstOrNull;
    if (row == null) return error(404, 'NOT_FOUND');
    if (parts.length == 1 && o.method == 'PATCH') return _rename(row, body);
    if (parts.length == 1 && o.method == 'DELETE') {
      if (row['status'] != 'DRAFT') return error(409, 'INVALID_STATE');
      rows.remove(row);
      return const FakeResponse(204, '');
    }
    if (parts.length == 2 && parts[1] == 'publish') return _publish(row, key);
    if (parts.length == 2 && parts[1] == 'unpublish') {
      if (row['status'] != 'PUBLISHED') return error(409, 'INVALID_STATE');
      row['status'] = 'DRAFT';
      row['publishedAt'] = null;
      return FakeResponse(200, _pub(row));
    }
    return null;
  }

  Map<String, Object?> _pub(Map<String, Object?> r) => Map.of(r);

  FakeResponse _create(Object? body, String? key) {
    final name = body is Map ? body['name'] : null;
    if (name is! String || name.isEmpty || name.length > 120) {
      return error(400, 'VALIDATION');
    }
    if (key != null && _idempotent.containsKey('create:$key')) {
      return _idempotent['create:$key']!;
    }
    final row = add(name);
    final response = FakeResponse(201, _pub(row));
    if (key != null) _idempotent['create:$key'] = response;
    return response;
  }

  FakeResponse _rename(Map<String, Object?> row, Object? body) {
    final name = body is Map ? body['name'] : null;
    if (name is! String || name.isEmpty || name.length > 120) {
      return error(400, 'VALIDATION');
    }
    row['name'] = name;
    return FakeResponse(200, _pub(row));
  }

  FakeResponse _publish(Map<String, Object?> row, String? key) {
    if (key != null && _idempotent.containsKey('publish:$key')) {
      return _idempotent['publish:$key']!;
    }
    if (row['status'] != 'DRAFT') return error(409, 'INVALID_STATE');
    row['status'] = 'PUBLISHED';
    row['publishedAt'] = '2026-11-30T09:00:00.000Z';
    final response = FakeResponse(200, _pub(row));
    if (key != null) _idempotent['publish:$key'] = response;
    return response;
  }
}
