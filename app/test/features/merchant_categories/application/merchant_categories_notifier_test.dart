import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_categories/application/merchant_categories_providers.dart';
import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';

import '../../../helpers/fake_category_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    h = MerchantHarness(role: role, seed: seed);
    backend = FakeCategoryBackend();
    h.adapter.handler = backend.handle;
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  }

  late final MerchantHarness h;
  late final FakeCategoryBackend backend;

  MerchantCategoriesNotifier get notifier =>
      h.container.read(merchantCategoriesProvider('acme').notifier);
  MerchantCategoriesState get state =>
      h.container.read(merchantCategoriesProvider('acme'));

  Future<void> open() async {
    h.container.listen(merchantCategoriesProvider('acme'), (_, _) {});
    await h.settle();
    await h.settle();
  }

  void dispose() => h.dispose();
}

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('loading', () {
    test('loads published and drafts after the store is confirmed', () async {
      r.backend.add('Shoes', status: 'PUBLISHED');
      r.backend.add('Hats');
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.ready);
      expect(r.state.published.map((c) => c.name), ['Shoes']);
      expect(r.state.drafts.map((c) => c.name), ['Hats']);
    });
    test('empty list is a ready state', () async {
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.ready);
      expect(r.state.categories, isEmpty);
    });
    test('no category request before the store list confirms it', () async {
      final gate = Completer<void>();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, const [], gate: gate.future),
      );
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.idle);
      expect(r.backend.seen, isEmpty);
      gate.complete();
    });
    test(
      'store not listed: stays idle and never requests categories',
      () async {
        r.h.adapter.routes.remove(_tenants);
        r.h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('x', 'X')]));
        await r.open();
        expect(r.state.status, MerchantCategoriesStatus.idle);
        expect(r.backend.seen, isEmpty);
      },
    );
    test('customer session makes no category request', () async {
      final c = _Rig(role: 'CUSTOMER');
      addTearDown(c.dispose);
      await c.open();
      expect(c.state.status, MerchantCategoriesStatus.idle);
      expect(c.backend.seen, isEmpty);
    });
    test('guest session makes no category request', () async {
      final g = _Rig(seed: false);
      addTearDown(g.dispose);
      await g.open();
      expect(g.state.status, MerchantCategoriesStatus.idle);
      expect(g.backend.seen, isEmpty);
    });
    test('failure then retry succeeds', () async {
      r.backend.failNextMethod('GET', const FakeResponse(500, {'x': 1}));
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.error);
      expect(r.state.failure!.kind, CategoryFailureKind.unexpected);
      await r.notifier.load();
      expect(r.state.status, MerchantCategoriesStatus.ready);
    });
    test('network failure is its own kind', () async {
      r.backend.failNextMethod('GET', const FakeResponse.offline());
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.error);
    });
    test('invalid list shape is an error, not an empty list', () async {
      r.backend.failNextMethod('GET', const FakeResponse(200, {'a': 1}));
      await r.open();
      expect(r.state.status, MerchantCategoriesStatus.error);
      expect(r.state.failure!.kind, CategoryFailureKind.invalidData);
    });
  });

  group('create', () {
    test(
      'success is reported only after the API confirms; list updated',
      () async {
        await r.open();
        final result = await r.notifier.create('  Hats  ');
        expect(result.ok, isTrue);
        expect(result.category!.isDraft, isTrue);
        expect(r.state.drafts.map((c) => c.name), ['Hats']);
        expect(r.backend.seen.where((s) => s.method == 'POST').single.body, {
          'name': 'Hats',
        });
        expect(r.state.creating, isFalse);
      },
    );
    test('blank and over-long names never reach the API', () async {
      await r.open();
      expect(
        (await r.notifier.create('   ')).failure!.kind,
        CategoryFailureKind.validation,
      );
      expect(
        (await r.notifier.create('a' * 121)).failure!.kind,
        CategoryFailureKind.validation,
      );
      expect(r.backend.count('POST'), 0);
    });
    test('double tap sends one request', () async {
      await r.open();
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'POST',
        FakeResponse(201, r.backend.add('Hats'), gate: gate.future),
      );
      r.backend.rows.clear();
      final first = r.notifier.create('Hats');
      final second = await r.notifier.create('Hats');
      expect(second.ignored, isTrue);
      gate.complete();
      await first;
      expect(r.backend.count('POST'), 1);
    });
    test('network failure keeps the same key for the retry', () async {
      await r.open();
      r.backend.failNextMethod('POST', const FakeResponse.offline());
      final fail = await r.notifier.create('Hats');
      expect(fail.failure!.kind, CategoryFailureKind.network);
      expect(r.state.categories, isEmpty, reason: 'no success shown');
      final ok = await r.notifier.create('Hats');
      expect(ok.ok, isTrue);
      final keys = r.backend.seen
          .where((s) => s.method == 'POST')
          .map((s) => s.key)
          .toList();
      expect(keys, hasLength(2));
      expect(keys[0], isNotNull);
      expect(keys[1], keys[0]);
    });
    test('a different name or a later create uses a new key', () async {
      await r.open();
      await r.notifier.create('A');
      await r.notifier.create('A');
      await r.notifier.create('B');
      final keys = r.backend.seen
          .where((s) => s.method == 'POST')
          .map((s) => s.key)
          .toSet();
      expect(keys, hasLength(3));
    });
    test('validation error from the API is mapped, nothing added', () async {
      await r.open();
      r.backend.failNextMethod(
        'POST',
        FakeCategoryBackend.error(400, 'VALIDATION'),
      );
      final res = await r.notifier.create('Hats');
      expect(res.ok, isFalse);
      expect(res.failure!.kind, CategoryFailureKind.validation);
      expect(r.state.categories, isEmpty);
    });
    test('definitive failure drops the key (next attempt is new)', () async {
      await r.open();
      r.backend.failNextMethod(
        'POST',
        FakeCategoryBackend.error(400, 'VALIDATION'),
      );
      await r.notifier.create('Hats');
      await r.notifier.create('Hats');
      final keys = r.backend.seen
          .where((s) => s.method == 'POST')
          .map((s) => s.key)
          .toSet();
      expect(keys, hasLength(2));
    });
    test('failed reload after success marks the list stale', () async {
      await r.open();
      r.backend.failNext(
        (m, p) => m == 'GET',
        const FakeResponse(500, {'x': 1}),
      );
      final res = await r.notifier.create('Hats');
      expect(res.ok, isTrue);
      expect(r.state.stale, isTrue);
      expect(r.state.drafts.map((c) => c.name), ['Hats']);
      await r.notifier.load();
      expect(r.state.stale, isFalse);
    });
  });

  group('rename, publish, unpublish, delete', () {
    test('rename updates the list from the API answer', () async {
      final row = r.backend.add('Hats');
      await r.open();
      final res = await r.notifier.rename(row['id']! as String, ' Caps ');
      expect(res.ok, isTrue);
      expect(r.state.categories.single.name, 'Caps');
      expect(r.backend.seen.firstWhere((s) => s.method == 'PATCH').body, {
        'name': 'Caps',
      });
    });
    test('rename validates locally', () async {
      final row = r.backend.add('Hats');
      await r.open();
      final res = await r.notifier.rename(row['id']! as String, '');
      expect(res.failure!.kind, CategoryFailureKind.validation);
      expect(r.backend.count('PATCH'), 0);
    });
    test('publish moves the draft to published with a key', () async {
      final row = r.backend.add('Hats');
      await r.open();
      final res = await r.notifier.publish(row['id']! as String);
      expect(res.ok, isTrue);
      expect(r.state.published.single.name, 'Hats');
      expect(
        r.backend.seen.firstWhere((s) => s.path.endsWith('/publish')).key,
        isNotNull,
      );
    });
    test('publish retry after network failure reuses the key', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.backend.failNext(
        (m, p) => p.endsWith('/publish'),
        const FakeResponse.offline(),
      );
      final first = await r.notifier.publish(row['id']! as String);
      expect(first.failure!.kind, CategoryFailureKind.network);
      expect(r.state.drafts, isNotEmpty, reason: 'not shown as published');
      await r.notifier.publish(row['id']! as String);
      final keys = r.backend.seen
          .where((s) => s.path.endsWith('/publish'))
          .map((s) => s.key)
          .toList();
      expect(keys[1], keys[0]);
    });
    test('unpublish moves the category back to drafts, no key', () async {
      final row = r.backend.add('Hats', status: 'PUBLISHED');
      await r.open();
      final res = await r.notifier.unpublish(row['id']! as String);
      expect(res.ok, isTrue);
      expect(r.state.drafts.single.name, 'Hats');
      expect(
        r.backend.seen.firstWhere((s) => s.path.endsWith('/unpublish')).key,
        isNull,
      );
    });
    test('delete removes a draft', () async {
      final row = r.backend.add('Hats');
      await r.open();
      final res = await r.notifier.delete(row['id']! as String);
      expect(res.ok, isTrue);
      expect(r.state.categories, isEmpty);
    });
    test('ignored while the same category has a write in flight', () async {
      final row = r.backend.add('Hats');
      await r.open();
      final gate = Completer<void>();
      r.backend.failNext(
        (m, p) => p.endsWith('/publish'),
        FakeResponse(200, {...row, 'status': 'PUBLISHED'}, gate: gate.future),
      );
      final first = r.notifier.publish(row['id']! as String);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(r.state.busyIds, contains(row['id']));
      expect((await r.notifier.delete(row['id']! as String)).ignored, isTrue);
      gate.complete();
      await first;
      expect(r.state.busyIds, isEmpty);
    });
  });

  group('backend error codes', () {
    final cases = <String, (String, int, String, CategoryFailureKind)>{
      'INVALID_STATE on delete': (
        'DELETE',
        409,
        'INVALID_STATE',
        CategoryFailureKind.invalidState,
      ),
      'CATEGORY_IN_USE on delete': (
        'DELETE',
        409,
        'CATEGORY_IN_USE',
        CategoryFailureKind.categoryInUse,
      ),
      'CATEGORY_HAS_PUBLISHED_PRODUCTS on unpublish': (
        'POST',
        409,
        'CATEGORY_HAS_PUBLISHED_PRODUCTS',
        CategoryFailureKind.categoryHasPublishedProducts,
      ),
      'VALIDATION on rename': (
        'PATCH',
        400,
        'VALIDATION',
        CategoryFailureKind.validation,
      ),
    };
    cases.forEach((label, c) {
      test(label, () async {
        final row = r.backend.add('Hats', status: 'PUBLISHED');
        await r.open();
        r.backend.failNextMethod(c.$1, FakeCategoryBackend.error(c.$2, c.$3));
        final id = row['id']! as String;
        final res = switch (c.$1) {
          'DELETE' => await r.notifier.delete(id),
          'PATCH' => await r.notifier.rename(id, 'New'),
          _ => await r.notifier.unpublish(id),
        };
        expect(res.ok, isFalse);
        expect(res.failure!.kind, c.$4);
        await r.h.settle();
        expect(r.state.status, MerchantCategoriesStatus.ready);
        if (c.$4 != CategoryFailureKind.validation) {
          // Server state differs from the screen: the list was reloaded.
          expect(r.backend.count('GET'), greaterThan(1));
        }
      });
    });
    test('NOT_FOUND on one category with the store still listed', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.backend.rows.clear();
      final res = await r.notifier.publish(row['id']! as String);
      expect(res.failure!.kind, CategoryFailureKind.notFound);
      await r.h.settle();
      await r.h.settle();
      expect(r.state.status, MerchantCategoriesStatus.ready);
      expect(r.state.categories, isEmpty);
    });
    test('rate limit keeps the publish key', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.backend.failNext(
        (m, p) => p.endsWith('/publish'),
        const FakeResponse(429, {}, headers: {'retry-after': '3'}),
      );
      final res = await r.notifier.publish(row['id']! as String);
      expect(res.failure!.kind, CategoryFailureKind.rateLimited);
      expect(res.failure!.retryAfter, const Duration(seconds: 3));
      await r.notifier.publish(row['id']! as String);
      final keys = r.backend.seen
          .where((s) => s.path.endsWith('/publish'))
          .map((s) => s.key)
          .toList();
      expect(keys[1], keys[0]);
    });
  });

  group('tenant access revocation', () {
    test('403 on a write: access revoked, tenant data dropped', () async {
      final row = r.backend.add('Secret');
      await r.open();
      // The store list now fails with 403 as well: membership is gone.
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, FakeCategoryBackend.error(403, 'FORBIDDEN'));
      r.backend.failNextMethod(
        'DELETE',
        FakeCategoryBackend.error(403, 'FORBIDDEN'),
      );
      final res = await r.notifier.delete(row['id']! as String);
      expect(res.failure!.kind, CategoryFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.state.status, MerchantCategoriesStatus.accessRevoked);
      expect(r.state.categories, isEmpty);
      final t = r.h.container.read(merchantTenantsProvider);
      expect(t.accessRevoked, isTrue);
    });
    test('403 on the list: revoked, not a network error', () async {
      r.backend.failNextMethod(
        'GET',
        FakeCategoryBackend.error(403, 'FORBIDDEN'),
      );
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      await r.open();
      // Tenant list still lists the store after the helper reload, but a 403
      // is always an access loss.
      expect(r.state.status, MerchantCategoriesStatus.accessRevoked);
      expect(r.state.categories, isEmpty);
      expect(r.backend.count('GET'), 1, reason: 'no reload loop');
    });
    test('404 on a write with the store gone: revoked', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, const FakeResponse(200, []));
      r.backend.failNextMethod(
        'PATCH',
        FakeCategoryBackend.error(404, 'NOT_FOUND'),
      );
      final res = await r.notifier.rename(row['id']! as String, 'X');
      expect(res.failure!.kind, CategoryFailureKind.accessRevoked);
    });
    test('401 is not an access loss', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.backend.failNextMethod(
        'DELETE',
        FakeCategoryBackend.error(401, 'UNAUTHENTICATED'),
      );
      final res = await r.notifier.delete(row['id']! as String);
      expect(res.failure!.kind, isNot(CategoryFailureKind.accessRevoked));
    });
  });
  // F-1 (IP-7 M2 review): a failed tenant-list revalidation after a 403/404
  // must never be read as "store absent" or as an access loss on its own.
  group('revalidation failure is not a revocation (F-1)', () {
    void tenantsAnswer(_Rig r, FakeResponse response) {
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, response);
    }

    Future<void> recoverTenants(_Rig r) async {
      tenantsAnswer(r, FakeResponse(200, [tenantJson('acme', 'Acme')]));
      await r.h.container.read(merchantTenantsProvider.notifier).refresh();
      await r.h.settle();
      await r.h.settle();
    }

    for (final reload in <String, FakeResponse>{
      'network error': const FakeResponse.offline(),
      '500': const FakeResponse(500, {'x': 1}),
      '503': const FakeResponse(503, {'x': 1}),
    }.entries) {
      test('category 404 + tenant reload ${reload.key}: no revocation, '
          'retryable failure, retry works', () async {
        final row = r.backend.add('Hats');
        await r.open();
        tenantsAnswer(r, reload.value);
        r.backend.failNextMethod(
          'PATCH',
          FakeCategoryBackend.error(404, 'NOT_FOUND'),
        );
        final res = await r.notifier.rename(row['id']! as String, 'X');
        expect(res.ok, isFalse);
        expect(
          res.failure!.kind,
          isNot(CategoryFailureKind.accessRevoked),
          reason: 'a failed reload says nothing about the store',
        );
        expect(
          res.failure!.kind,
          isNot(CategoryFailureKind.notFound),
          reason: 'not presented as a settled missing category either',
        );
        expect(res.failure!.outcomeUnknown, isTrue, reason: 'retryable');
        await r.h.settle();
        expect(r.state.status, isNot(MerchantCategoriesStatus.accessRevoked));
        final t = r.h.container.read(merchantTenantsProvider);
        expect(t.status, MerchantTenantsStatus.error);
        expect(t.accessRevoked, isFalse);
        // Connectivity returns: no new session, no app restart.
        await recoverTenants(r);
        expect(r.state.status, MerchantCategoriesStatus.ready);
        expect(r.state.categories.map((c) => c.name), ['Hats']);
        final again = await r.notifier.rename(row['id']! as String, 'Caps');
        expect(again.ok, isTrue, reason: 'no stale permanent _revoked');
        expect(r.state.categories.single.name, 'Caps');
      });
    }

    test('category 404 + tenant list loaded + store present: not found, '
        'no revocation', () async {
      final row = r.backend.add('Hats');
      await r.open();
      r.backend.rows.clear();
      r.backend.failNextMethod(
        'PATCH',
        FakeCategoryBackend.error(404, 'NOT_FOUND'),
      );
      final res = await r.notifier.rename(row['id']! as String, 'X');
      expect(res.failure!.kind, CategoryFailureKind.notFound);
      await r.h.settle();
      expect(r.state.status, MerchantCategoriesStatus.ready);
    });

    test('category 404 + tenant list loaded + store absent: revoked', () async {
      final row = r.backend.add('Hats');
      await r.open();
      tenantsAnswer(r, FakeResponse(200, [tenantJson('other', 'Other')]));
      r.backend.failNextMethod(
        'PATCH',
        FakeCategoryBackend.error(404, 'NOT_FOUND'),
      );
      final res = await r.notifier.rename(row['id']! as String, 'X');
      expect(res.failure!.kind, CategoryFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.state.status, MerchantCategoriesStatus.accessRevoked);
      expect(r.state.categories, isEmpty);
    });

    test(
      'category 404 + the tenant reload itself answers 403: revoked',
      () async {
        final row = r.backend.add('Hats');
        await r.open();
        tenantsAnswer(r, FakeCategoryBackend.error(403, 'FORBIDDEN'));
        r.backend.failNextMethod(
          'PATCH',
          FakeCategoryBackend.error(404, 'NOT_FOUND'),
        );
        final res = await r.notifier.rename(row['id']! as String, 'X');
        expect(res.failure!.kind, CategoryFailureKind.accessRevoked);
        await r.h.settle();
        expect(r.state.status, MerchantCategoriesStatus.accessRevoked);
        expect(r.state.categories, isEmpty);
      },
    );

    for (final reload in <String, FakeResponse>{
      'network error': const FakeResponse.offline(),
      '500': const FakeResponse(500, {'x': 1}),
    }.entries) {
      test(
        'direct 403 + tenant reload ${reload.key}: still access revoked',
        () async {
          final row = r.backend.add('Secret');
          await r.open();
          tenantsAnswer(r, reload.value);
          r.backend.failNextMethod(
            'DELETE',
            FakeCategoryBackend.error(403, 'FORBIDDEN'),
          );
          final res = await r.notifier.delete(row['id']! as String);
          expect(res.failure!.kind, CategoryFailureKind.accessRevoked);
          await r.h.settle();
          expect(r.state.status, MerchantCategoriesStatus.accessRevoked);
          expect(r.state.categories, isEmpty);
        },
      );
    }

    for (final failure in <String, FakeResponse>{
      'network error': const FakeResponse.offline(),
      '500': const FakeResponse(500, {'x': 1}),
      '503': const FakeResponse(503, {'x': 1}),
    }.entries) {
      test('normal tenant-list load ${failure.key}: error and retry, no '
          'revocation, no category request, retry works', () async {
        r.backend.add('Shoes');
        tenantsAnswer(r, failure.value);
        await r.open();
        expect(r.state.status, MerchantCategoriesStatus.idle);
        expect(r.backend.seen, isEmpty);
        final t = r.h.container.read(merchantTenantsProvider);
        expect(t.status, MerchantTenantsStatus.error);
        expect(t.accessRevoked, isFalse);
        await recoverTenants(r);
        expect(r.state.status, MerchantCategoriesStatus.ready);
        expect(r.state.categories.map((c) => c.name), ['Shoes']);
      });
    }
  });
}
