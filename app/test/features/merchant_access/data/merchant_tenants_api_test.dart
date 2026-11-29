import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _path = '/me/merchant/tenants';

Future<MerchantHarness> _ready() async {
  final h = MerchantHarness();
  h.start();
  await h.settle();
  return h;
}

void main() {
  test('GET once with bearer, no query, no body, no tenant header', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(
      _path,
      FakeResponse(200, [tenantJson('a', 'A'), tenantJson('b', 'B')]),
    );
    final list = await h.container
        .read(merchantAccessRepositoryProvider)
        .listTenants();
    expect(list.map((t) => t.tenantCode), ['a', 'b']);
    expect(h.adapter.requests, hasLength(1));
    final uri = h.adapter.requests.single;
    expect(uri.path, _path);
    expect(uri.hasQuery, isFalse);
    expect(h.adapter.methods.single, 'GET');
    expect(h.adapter.bodiesSeen.single, isNull);
    final headers = h.adapter.headersSeen.single.keys.map(
      (k) => k.toLowerCase(),
    );
    expect(headers, isNot(contains('x-tenant-code')));
    expect(headers, isNot(contains('x-tenant-id')));
    expect(
      h.adapter.headersSeen.single.entries
          .firstWhere((e) => e.key.toLowerCase() == 'authorization')
          .value,
      'Bearer m-access',
    );
  });
  test('empty array is a valid empty list', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(_path, const FakeResponse(200, []));
    expect(
      await h.container.read(merchantAccessRepositoryProvider).listTenants(),
      isEmpty,
    );
  });
  test('object instead of array is InvalidDataError', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(_path, const FakeResponse(200, {'items': <Object>[]}));
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<InvalidDataError>()),
    );
  });
  test('invalid item inside array is InvalidDataError', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(
      _path,
      FakeResponse(200, [
        tenantJson('a', 'A'),
        {'tenantCode': 'b'},
      ]),
    );
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<InvalidDataError>()),
    );
  });
  for (final status in [403, 404]) {
    test('status $status maps to ApiError($status)', () async {
      final h = await _ready();
      addTearDown(h.dispose);
      h.adapter.onGet(
        _path,
        FakeResponse(status, {'code': 'X', 'message': 'm'}),
      );
      await expectLater(
        h.container.read(merchantAccessRepositoryProvider).listTenants(),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', status)),
      );
      expect(h.hits(_path), 1, reason: 'no retry loop');
    });
  }
  test('429 maps to RateLimitError', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(
      _path,
      const FakeResponse(429, {'code': 'RATE'}, headers: {'retry-after': '3'}),
    );
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<RateLimitError>()),
    );
  });
  test('500 is a typed error and is not retried', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onGet(_path, const FakeResponse(500, {'code': 'X'}));
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<AppError>()),
    );
    expect(h.hits(_path), 1);
  });
  Map<String, Object> rotated(String role) => {
    'accessToken': 'm-access-2',
    'accessTokenExpiresIn': 900,
    'refreshToken': '44444444-4444-4444-4444-444444444444',
    'role': role,
  };
  test('401 then refresh (merchant role) then success', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onPost('/auth/refresh', FakeResponse(200, rotated('MERCHANT')));
    h.adapter.onGet(_path, const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
    final list = await h.container
        .read(merchantAccessRepositoryProvider)
        .listTenants();
    expect(list, hasLength(1));
    expect(h.hits('/auth/refresh'), 1);
    expect(h.session.isMerchant, isTrue);
    expect(h.storage.written.last.role, 'MERCHANT');
    expect(h.storage.written.last.accessToken, 'm-access-2');
  });
  test('401 then refresh returning customer role ends the session', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onPost('/auth/refresh', FakeResponse(200, rotated('CUSTOMER')));
    h.adapter.onGet(_path, const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<AppError>()),
    );
    await h.settle();
    expect(h.session.status, SessionStatus.guest);
    expect(h.storage.session, isNull);
    expect(h.storage.written, isEmpty);
    expect(h.hits(_path), 1, reason: 'no retry after a role mismatch');
  });
  test('401 then refresh failure clears the session', () async {
    final h = await _ready();
    addTearDown(h.dispose);
    h.adapter.onPost(
      '/auth/refresh',
      const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
    );
    h.adapter.onGet(_path, const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    await expectLater(
      h.container.read(merchantAccessRepositoryProvider).listTenants(),
      throwsA(isA<AppError>()),
    );
    await h.settle();
    expect(h.session.status, SessionStatus.guest);
    expect(h.hits(_path), 1);
  });
}
