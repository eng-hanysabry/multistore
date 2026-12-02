import 'package:dio/dio.dart';

import 'fake_http_adapter.dart';

class _Injected {
  _Injected(this.matcher, this.response);
  final bool Function(String method, String path) matcher;
  final FakeResponse response;
}

/// Stateful in-memory stand-in for the merchant product endpoints. It follows
/// the real service rules (name 1..200, description 0..5000, priceAmount a
/// JSON NUMBER with at most 3 decimals and non-negative, price pair both or
/// neither, draft-only edit/delete, publish needs a published category and an
/// active image, delete blocked by media, idempotent create/publish) and
/// records everything it saw. No network is involved.
class FakeProductBackend {
  FakeProductBackend({this.tenantCode = 'acme'});

  final String tenantCode;

  final List<Map<String, Object?>> rows = [];

  /// Category id -> status. A category that is not here does not exist.
  final Map<String, String> categoryStatuses = {};

  /// Product id -> number of ACTIVE images (publish gate).
  final Map<String, int> images = {};

  /// Product ids that have media (delete guard).
  final Set<String> withMedia = {};

  final List<_Injected> _injected = [];
  final Map<String, FakeResponse> _idempotent = {};
  int _nextId = 1;

  /// Every product request: (method, path, idempotency key, body).
  final List<({String method, String path, String? key, Object? body})> seen =
      [];

  String get base => '/t/$tenantCode/merchant/products';

  static const _uuidTail = '0000-4000-8000-000000000000';

  /// A valid UUID for tests, derived from a short number.
  static String uuid(int n) =>
      '${n.toRadixString(16).padLeft(8, '0')}-$_uuidTail';

  Map<String, Object?> add(
    String name, {
    String status = 'DRAFT',
    String? id,
    String? description,
    String? categoryId,
    String? priceAmount,
    String? priceCurrency,
  }) {
    final row = <String, Object?>{
      'id': id ?? uuid(_nextId++),
      'tenantId': 'tenant-internal',
      'categoryId': categoryId,
      'name': name,
      'description': description,
      'priceAmount': priceAmount,
      'priceCurrency': priceCurrency,
      'status': status,
      'publishedAt': status == 'PUBLISHED' ? '2026-11-30T08:00:00.000Z' : null,
      'createdBy': 'user-internal',
      'createdAt': '2026-11-30T07:00:00.000Z',
      'updatedAt': '2026-11-30T07:00:00.000Z',
    };
    rows.add(row);
    return row;
  }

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
      if (o.method == 'GET') {
        return FakeResponse(200, rows.map(Map.of).toList());
      }
      if (o.method == 'POST') return _create(body, key);
    }
    final parts = rest.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    final row = rows.where((r) => r['id'] == parts.first).firstOrNull;
    if (row == null) return error(404, 'NOT_FOUND');
    if (parts.length == 1 && o.method == 'GET') {
      return FakeResponse(200, Map.of(row));
    }
    if (parts.length == 1 && o.method == 'PATCH') return _update(row, body);
    if (parts.length == 1 && o.method == 'DELETE') {
      if (row['status'] != 'DRAFT') return error(409, 'INVALID_STATE');
      if (withMedia.contains(row['id'])) return error(409, 'PRODUCT_HAS_MEDIA');
      rows.remove(row);
      return const FakeResponse(204, '');
    }
    if (parts.length == 2 && parts[1] == 'publish') return _publish(row, key);
    if (parts.length == 2 && parts[1] == 'unpublish') {
      if (row['status'] != 'PUBLISHED') return error(409, 'INVALID_STATE');
      row['status'] = 'DRAFT';
      row['publishedAt'] = null;
      return FakeResponse(200, Map.of(row));
    }
    return null;
  }

  /// null when valid, else the 400 response.
  FakeResponse? _validate(Map<Object?, Object?> body, {required bool partial}) {
    final name = body['name'];
    if (!partial || body.containsKey('name')) {
      if (name is! String || name.isEmpty || name.length > 200) {
        return error(400, 'VALIDATION');
      }
    }
    final description = body['description'];
    if (description != null &&
        (description is! String || description.length > 5000)) {
      return error(400, 'VALIDATION');
    }
    final amount = body['priceAmount'];
    if (amount != null) {
      // The DTO is IsNumber: a quoted string is rejected.
      if (amount is! num || amount < 0) return error(400, 'VALIDATION');
      final text = amount.toString();
      final dot = text.indexOf('.');
      if (dot != -1 && text.length - dot - 1 > 3) {
        return error(400, 'VALIDATION');
      }
    }
    final currency = body['priceCurrency'];
    if (currency != null &&
        (currency is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(currency))) {
      return error(400, 'VALIDATION');
    }
    return null;
  }

  String? _amountText(Object? n) =>
      n == null ? null : (n as num).toStringAsFixed(3);

  FakeResponse _create(Object? body, String? key) {
    if (body is! Map<Object?, Object?>) return error(400, 'VALIDATION');
    final bad = _validate(body, partial: false);
    if (bad != null) return bad;
    final amount = body['priceAmount'];
    final currency = body['priceCurrency'];
    if ((amount == null) != (currency == null)) return error(400, 'VALIDATION');
    final category = body['categoryId'] as String?;
    if (category != null && !categoryStatuses.containsKey(category)) {
      return error(404, 'NOT_FOUND');
    }
    if (key != null && _idempotent.containsKey('create:$key')) {
      return _idempotent['create:$key']!;
    }
    final row = add(
      body['name']! as String,
      description: body['description'] as String?,
      categoryId: category,
      priceAmount: _amountText(amount),
      priceCurrency: currency as String?,
    );
    final response = FakeResponse(201, Map.of(row));
    if (key != null) _idempotent['create:$key'] = response;
    return response;
  }

  FakeResponse _update(Map<String, Object?> row, Object? body) {
    if (body is! Map<Object?, Object?>) return error(400, 'VALIDATION');
    final bad = _validate(body, partial: true);
    if (bad != null) return bad;
    if (row['status'] != 'DRAFT') return error(409, 'INVALID_STATE');
    final category = body['categoryId'] as String?;
    if (category != null && !categoryStatuses.containsKey(category)) {
      return error(404, 'NOT_FOUND');
    }
    final amount = body.containsKey('priceAmount')
        ? _amountText(body['priceAmount'])
        : row['priceAmount'] as String?;
    final currency = body.containsKey('priceCurrency')
        ? body['priceCurrency'] as String?
        : row['priceCurrency'] as String?;
    if ((amount == null) != (currency == null)) return error(400, 'VALIDATION');
    for (final k in ['name', 'description', 'categoryId']) {
      if (body.containsKey(k)) row[k] = body[k];
    }
    row['priceAmount'] = amount;
    row['priceCurrency'] = currency;
    row['updatedAt'] = '2026-12-01T07:00:00.000Z';
    return FakeResponse(200, Map.of(row));
  }

  FakeResponse _publish(Map<String, Object?> row, String? key) {
    if (key != null && _idempotent.containsKey('publish:$key')) {
      return _idempotent['publish:$key']!;
    }
    if (row['status'] != 'DRAFT') return error(409, 'INVALID_STATE');
    final category = row['categoryId'] as String?;
    if (category != null && categoryStatuses[category] != 'PUBLISHED') {
      return error(409, 'CATEGORY_NOT_PUBLISHED');
    }
    if ((images[row['id']] ?? 0) < 1) return error(409, 'IMAGE_REQUIRED');
    row['status'] = 'PUBLISHED';
    row['publishedAt'] = '2026-12-01T09:00:00.000Z';
    final response = FakeResponse(200, Map.of(row));
    if (key != null) _idempotent['publish:$key'] = response;
    return response;
  }
}
