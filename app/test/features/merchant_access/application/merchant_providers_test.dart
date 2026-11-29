import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _path = '/me/merchant/tenants';

final _failureProbe = Provider<Future<bool> Function(AppError)>(
  (ref) =>
      (error) => handleTenantRequestFailure(ref, error),
);

ApiError _api(int status) => ApiError(status: status, code: 'X', message: 'm');

void main() {
  group('isTenantAccessLoss', () {
    for (final s in [403, 404]) {
      test(
        '$s is access loss',
        () => expect(isTenantAccessLoss(_api(s)), isTrue),
      );
    }
    for (final s in [400, 401, 429, 500, 503]) {
      test(
        '$s is not access loss',
        () => expect(isTenantAccessLoss(_api(s)), isFalse),
      );
    }
    for (final e in <AppError>[
      const ConnectionError(),
      const TimeoutError(),
      const InvalidDataError(),
      const UnexpectedError(),
      const RateLimitError(),
    ]) {
      test('${e.runtimeType} is not access loss', () {
        expect(isTenantAccessLoss(e), isFalse);
      });
    }
  });

  group('tenants notifier', () {
    test('merchant session loads the list', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      final s = h.container.read(merchantTenantsProvider);
      expect(s.isReady, isTrue);
      expect(s.tenants.single.tenantCode, 'a');
      expect(h.hits(_path), 1);
    });
    test('customer session: denied and no merchant request', () async {
      final h = MerchantHarness(role: 'CUSTOMER');
      addTearDown(h.dispose);
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      expect(
        h.container.read(merchantTenantsProvider).status,
        MerchantTenantsStatus.denied,
      );
      expect(h.adapter.requests, isEmpty);
    });
    test('guest session: denied and no merchant request', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      expect(
        h.container.read(merchantTenantsProvider).status,
        MerchantTenantsStatus.denied,
      );
      expect(h.adapter.requests, isEmpty);
    });
    test('restoring session makes no request before it resolves', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      final gate = Completer<void>();
      h.storage.readGate = gate.future;
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      expect(h.adapter.requests, isEmpty);
      gate.complete();
    });
    test('failure sets error state; retry succeeds', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, const FakeResponse(500, {'code': 'X'}));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      var s = h.container.read(merchantTenantsProvider);
      expect(s.status, MerchantTenantsStatus.error);
      expect(s.accessRevoked, isFalse);
      h.adapter.onGet(
        _path,
        FakeResponse(200, [tenantJson('a', 'A')]),
        replace: true,
      );
      await h.container.read(merchantTenantsProvider.notifier).refresh();
      s = h.container.read(merchantTenantsProvider);
      expect(s.isReady, isTrue);
      expect(s.error, isNull);
    });
    for (final status in [403, 404]) {
      test('$status marks accessRevoked', () async {
        final h = MerchantHarness();
        addTearDown(h.dispose);
        h.adapter.onGet(_path, FakeResponse(status, {'code': 'X'}));
        h.container.listen(merchantTenantsProvider, (_, _) {});
        await h.settle();
        final s = h.container.read(merchantTenantsProvider);
        expect(s.status, MerchantTenantsStatus.error);
        expect(s.accessRevoked, isTrue);
      });
    }
    test('invalid contract data is an InvalidDataError state', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, const FakeResponse(200, {'x': 1}));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      expect(
        h.container.read(merchantTenantsProvider).error,
        isA<InvalidDataError>(),
      );
    });
    test('empty list is ready and empty', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, const FakeResponse(200, []));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      final s = h.container.read(merchantTenantsProvider);
      expect(s.isReady, isTrue);
      expect(s.tenants, isEmpty);
    });
    test('logout drops the cached stores', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
      h.adapter.onPost('/auth/logout', const FakeResponse(204, ''));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      await h.container.read(sessionControllerProvider.notifier).signOut();
      await h.settle();
      final s = h.container.read(merchantTenantsProvider);
      expect(s.status, MerchantTenantsStatus.denied);
      expect(s.tenants, isEmpty);
    });
    test('stale answer is discarded when a newer refresh wins', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      final gate = Completer<void>();
      h.adapter.onGet(
        _path,
        FakeResponse(200, [tenantJson('old', 'Old')], gate: gate.future),
      );
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      h.adapter.onGet(
        _path,
        FakeResponse(200, [tenantJson('new', 'New')]),
        replace: true,
      );
      await h.container.read(merchantTenantsProvider.notifier).refresh();
      gate.complete();
      await h.settle();
      expect(
        h.container.read(merchantTenantsProvider).tenants.single.tenantCode,
        'new',
      );
    });
    test('state lookup finds only listed tenants', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
      h.container.listen(merchantTenantsProvider, (_, _) {});
      await h.settle();
      final s = h.container.read(merchantTenantsProvider);
      expect(s.tenantFor('a')?.name, 'A');
      expect(s.tenantFor('b'), isNull);
      expect(s.tenantFor('A'), isNull, reason: 'codes are exact');
    });
  });

  group('merchantStoreProvider', () {
    test('listed store is ready', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
      h.container.listen(merchantStoreProvider('a'), (_, _) {});
      await h.settle();
      final s = h.container.read(merchantStoreProvider('a'));
      expect(s.status, MerchantStoreStatus.ready);
      expect(s.tenant?.name, 'A');
    });
    test('unlisted store is notFound with no tenant data', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
      h.container.listen(merchantStoreProvider('zzz'), (_, _) {});
      await h.settle();
      final s = h.container.read(merchantStoreProvider('zzz'));
      expect(s.status, MerchantStoreStatus.notFound);
      expect(s.tenant, isNull);
    });
    test('loading while the list is in flight', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      final gate = Completer<void>();
      h.adapter.onGet(
        _path,
        FakeResponse(200, [tenantJson('a', 'A')], gate: gate.future),
      );
      h.container.listen(merchantStoreProvider('a'), (_, _) {});
      await h.settle();
      expect(
        h.container.read(merchantStoreProvider('a')).status,
        MerchantStoreStatus.loading,
      );
      gate.complete();
    });
    test('customer session is denied', () async {
      final h = MerchantHarness(role: 'CUSTOMER');
      addTearDown(h.dispose);
      h.container.listen(merchantStoreProvider('a'), (_, _) {});
      await h.settle();
      expect(
        h.container.read(merchantStoreProvider('a')).status,
        MerchantStoreStatus.denied,
      );
    });
    test('list error surfaces as store error', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(_path, const FakeResponse(500, {'code': 'X'}));
      h.container.listen(merchantStoreProvider('a'), (_, _) {});
      await h.settle();
      final s = h.container.read(merchantStoreProvider('a'));
      expect(s.status, MerchantStoreStatus.error);
      expect(s.error, isNotNull);
    });
    test('switching store does not leak the previous store', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.adapter.onGet(
        _path,
        FakeResponse(200, [tenantJson('a', 'A'), tenantJson('b', 'B')]),
      );
      final subA = h.container.listen(merchantStoreProvider('a'), (_, _) {});
      await h.settle();
      subA.close();
      h.container.listen(merchantStoreProvider('b'), (_, _) {});
      expect(
        h.container.read(merchantStoreProvider('b')).tenant?.tenantCode,
        'b',
      );
      expect(h.hits(_path), 1, reason: 'list is shared, not refetched');
    });
  });

  group('handleTenantRequestFailure (mandatory for M2-M7)', () {
    for (final s in [403, 404]) {
      test('$s: handled, list reloaded', () async {
        final h = MerchantHarness();
        addTearDown(h.dispose);
        h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
        h.container.listen(merchantTenantsProvider, (_, _) {});
        await h.settle();
        expect(h.hits(_path), 1);
        h.adapter.onGet(_path, const FakeResponse(200, []), replace: true);
        final handled = await h.container.read(_failureProbe)(_api(s));
        expect(handled, isTrue);
        expect(h.hits(_path), 2);
        expect(h.container.read(merchantTenantsProvider).tenants, isEmpty);
      });
    }
    for (final e in <AppError>[
      _api(401),
      _api(500),
      const ConnectionError(),
      const UnexpectedError(),
    ]) {
      test('${e.runtimeType} is not handled and does not reload', () async {
        final h = MerchantHarness();
        addTearDown(h.dispose);
        h.adapter.onGet(_path, FakeResponse(200, [tenantJson('a', 'A')]));
        h.container.listen(merchantTenantsProvider, (_, _) {});
        await h.settle();
        final handled = await h.container.read(_failureProbe)(e);
        expect(handled, isFalse);
        expect(h.hits(_path), 1);
      });
    }
  });
}
