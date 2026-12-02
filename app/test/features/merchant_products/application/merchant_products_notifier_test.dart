import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    h = MerchantHarness(role: role, seed: seed);
    backend = FakeProductBackend();
    h.adapter.handler = backend.handle;
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  }

  late final MerchantHarness h;
  late final FakeProductBackend backend;

  MerchantProductsNotifier get list =>
      h.container.read(merchantProductsProvider('acme').notifier);
  MerchantProductsState get listState =>
      h.container.read(merchantProductsProvider('acme'));

  MerchantProductCreateNotifier get creator =>
      h.container.read(merchantProductCreateProvider('acme').notifier);

  ProductRef ref(String id) => ProductRef('acme', id);
  MerchantProductNotifier detail(String id) =>
      h.container.read(merchantProductProvider(ref(id)).notifier);
  ProductDetailState detailState(String id) =>
      h.container.read(merchantProductProvider(ref(id)));

  Future<void> openList() async {
    h.container.listen(merchantProductsProvider('acme'), (_, _) {});
    await h.settle();
    await h.settle();
  }

  Future<void> openCreate() async {
    h.container.listen(merchantProductCreateProvider('acme'), (_, _) {});
    await h.settle();
    await h.settle();
  }

  Future<void> openDetail(String id) async {
    h.container.listen(merchantProductProvider(ref(id)), (_, _) {});
    await h.settle();
    await h.settle();
  }

  void tenantsAnswer(FakeResponse response) {
    h.adapter.routes.remove(_tenants);
    h.adapter.onGet(_tenants, response);
  }

  Future<void> recoverTenants() async {
    tenantsAnswer(FakeResponse(200, [tenantJson('acme', 'Acme')]));
    await h.container.read(merchantTenantsProvider.notifier).refresh();
    await h.settle();
    await h.settle();
  }

  void dispose() => h.dispose();
}

const _cat = '00000001-0000-4000-8000-000000000000';

ProductFormInput _in({
  String name = 'Shoe',
  String description = '',
  String? category,
  String price = '',
  String currency = '',
}) => ProductFormInput(
  name: name,
  description: description,
  categoryId: category,
  price: price,
  currency: currency,
);

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('list', () {
    test('loads all products after the store is confirmed', () async {
      r.backend.add('A');
      r.backend.add('B', status: 'PUBLISHED');
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.ready);
      expect(r.listState.products.map((p) => p.name), ['A', 'B']);
      expect(r.backend.count('GET'), 1);
    });
    test('empty list is a ready state', () async {
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.ready);
      expect(r.listState.products, isEmpty);
    });
    test('no product request before the store list confirms it', () async {
      final gate = Completer<void>();
      r.tenantsAnswer(FakeResponse(200, const [], gate: gate.future));
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.idle);
      expect(r.backend.seen, isEmpty);
      gate.complete();
    });
    test('store not listed: stays idle, no product request', () async {
      r.tenantsAnswer(FakeResponse(200, [tenantJson('x', 'X')]));
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.idle);
      expect(r.backend.seen, isEmpty);
    });
    test('customer and guest sessions make no product request', () async {
      final c = _Rig(role: 'CUSTOMER');
      final g = _Rig(seed: false);
      addTearDown(c.dispose);
      addTearDown(g.dispose);
      await c.openList();
      await g.openList();
      expect(c.listState.status, MerchantProductsStatus.idle);
      expect(g.listState.status, MerchantProductsStatus.idle);
      expect(c.backend.seen, isEmpty);
      expect(g.backend.seen, isEmpty);
    });
    test('failure then retry succeeds', () async {
      r.backend.failNextMethod('GET', const FakeResponse(500, {'x': 1}));
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.error);
      expect(r.listState.failure!.kind, ProductFailureKind.unexpected);
      await r.list.load();
      expect(r.listState.status, MerchantProductsStatus.ready);
    });
    test('network failure and 429 are their own kinds', () async {
      r.backend.failNextMethod('GET', const FakeResponse.offline());
      await r.openList();
      expect(r.listState.failure!.kind, ProductFailureKind.network);
      r.backend.failNextMethod(
        'GET',
        const FakeResponse(
          429,
          {'code': 'RATE_LIMITED', 'message': 'x'},
          headers: {'retry-after': '7'},
        ),
      );
      await r.list.load();
      expect(r.listState.failure!.kind, ProductFailureKind.rateLimited);
      expect(r.listState.failure!.retryAfter, const Duration(seconds: 7));
    });
    test('invalid list shape is an error, not an empty list', () async {
      r.backend.failNextMethod('GET', const FakeResponse(200, {'a': 1}));
      await r.openList();
      expect(r.listState.failure!.kind, ProductFailureKind.invalidData);
    });
  });

  group('create', () {
    test(
      'success only after the API confirms; DRAFT; price is a number',
      () async {
        await r.openCreate();
        final res = await r.creator.create(
          _in(name: '  Shoe  ', price: '10.5', currency: 'egp'),
        );
        expect(res.ok, isTrue);
        expect(res.product!.isDraft, isTrue);
        expect(res.product!.name, 'Shoe');
        final sent = r.backend.seen.single;
        expect(sent.body, {
          'name': 'Shoe',
          'priceAmount': 10.5,
          'priceCurrency': 'EGP',
        });
        expect(sent.key, isNotNull);
      },
    );
    test('invalid input sends nothing', () async {
      await r.openCreate();
      final res = await r.creator.create(
        _in(name: ' ', price: '1.2345', currency: 'EGP'),
      );
      expect(res.ok, isFalse);
      expect(res.validation[ProductField.name], ProductIssue.nameEmpty);
      expect(r.backend.seen, isEmpty);
    });
    test('duplicate submission while running sends one request', () async {
      await r.openCreate();
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'POST',
        FakeResponse(201, const {}, gate: gate.future),
      );
      // First request is gated and its body is not a product: unknown outcome.
      final first = r.creator.create(_in());
      await r.h.settle();
      final second = await r.creator.create(_in());
      expect(second.ignored, isTrue);
      gate.complete();
      await first;
      expect(r.backend.count('POST'), 1);
    });
    test(
      'unknown outcome retries with the SAME key; new payload gets a NEW key',
      () async {
        await r.openCreate();
        r.backend.failNextMethod('POST', const FakeResponse.offline());
        final a = await r.creator.create(_in());
        expect(a.failure!.kind, ProductFailureKind.network);
        final b = await r.creator.create(_in());
        expect(b.ok, isTrue);
        final keys = r.backend.seen.map((s) => s.key).toList();
        expect(keys[0], keys[1], reason: 'same intent, same key');
        // A different create intent uses a different key.
        final c = await r.creator.create(_in(name: 'Boot'));
        expect(c.ok, isTrue);
        expect(r.backend.seen.last.key, isNot(keys[0]));
        expect(r.backend.rows.length, 2);
      },
    );
    test('429 retry reuses the key; a definitive failure drops it', () async {
      await r.openCreate();
      r.backend.failNextMethod(
        'POST',
        const FakeResponse(429, {'code': 'RATE_LIMITED', 'message': 'x'}),
      );
      expect(
        (await r.creator.create(_in())).failure!.kind,
        ProductFailureKind.rateLimited,
      );
      r.backend.failNextMethod(
        'POST',
        FakeProductBackend.error(400, 'VALIDATION'),
      );
      expect(
        (await r.creator.create(_in())).failure!.kind,
        ProductFailureKind.validation,
      );
      expect((await r.creator.create(_in())).ok, isTrue);
      final keys = r.backend.seen.map((s) => s.key).toList();
      expect(keys[0], keys[1], reason: 'retry after 429 keeps the key');
      expect(
        keys[2],
        isNot(keys[1]),
        reason: 'new key after a definitive answer',
      );
    });
    test('same key replays the original product (no duplicate row)', () async {
      await r.openCreate();
      r.backend.failNextMethod('POST', const FakeResponse.offline());
      await r.creator.create(_in());
      await r.creator.create(_in());
      expect(r.backend.rows.length, 1);
    });
    test(
      'unknown category answers 404 as a failure, not a revocation',
      () async {
        await r.openCreate();
        final res = await r.creator.create(_in(category: _cat));
        expect(res.failure!.kind, ProductFailureKind.notFound);
        expect(
          r.h.container.read(merchantProductCreateProvider('acme')).status,
          ProductCreateStatus.ready,
        );
      },
    );
    test('409 and 5xx are mapped; form can retry', () async {
      await r.openCreate();
      r.backend.failNextMethod(
        'POST',
        FakeProductBackend.error(409, 'IDEMPOTENCY_CONFLICT'),
      );
      expect(
        (await r.creator.create(_in())).failure!.kind,
        ProductFailureKind.idempotencyConflict,
      );
      r.backend.failNextMethod('POST', const FakeResponse(500, {'x': 1}));
      expect(
        (await r.creator.create(_in())).failure!.kind,
        ProductFailureKind.unexpected,
      );
    });
  });

  group('details', () {
    test('loads one product by id', () async {
      final row = r.backend.add('A', description: 'd');
      await r.openDetail(row['id']! as String);
      final s = r.detailState(row['id']! as String);
      expect(s.status, ProductDetailStatus.ready);
      expect(s.product!.description, 'd');
    });
    test(
      '404 on the product with the store still listed is Not Found',
      () async {
        await r.openDetail(FakeProductBackend.uuid(99));
        final s = r.detailState(FakeProductBackend.uuid(99));
        expect(s.status, ProductDetailStatus.error);
        expect(s.failure!.kind, ProductFailureKind.notFound);
      },
    );
    test('network failure is retryable', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      r.backend.failNextMethod('GET', const FakeResponse.offline());
      await r.openDetail(id);
      expect(r.detailState(id).failure!.kind, ProductFailureKind.network);
      await r.detail(id).load();
      expect(r.detailState(id).status, ProductDetailStatus.ready);
    });
  });

  group('update', () {
    test('PATCH sends changed fields only and uses the response', () async {
      final row = r.backend.add('A', description: 'old');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r.detail(id).update(_in(name: 'B', description: 'old'));
      expect(res.ok, isTrue);
      final patch = r.backend.seen.firstWhere((s) => s.method == 'PATCH');
      expect(patch.body, {'name': 'B'});
      expect(patch.key, isNull);
      expect(r.detailState(id).product!.name, 'B');
    });
    test('nothing changed: no request and no success', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r.detail(id).update(_in(name: 'A'));
      expect(res.unchanged, isTrue);
      expect(res.ok, isFalse);
      expect(r.backend.count('PATCH'), 0);
    });
    test('clearing a value is refused locally and sends nothing', () async {
      final row = r.backend.add('A', description: 'old');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r.detail(id).update(_in(name: 'A'));
      expect(
        res.validation[ProductField.description],
        ProductIssue.cannotClear,
      );
      expect(r.backend.count('PATCH'), 0);
    });
    test('invalid price is refused locally', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r
          .detail(id)
          .update(_in(name: 'A', price: '1.2345', currency: 'EGP'));
      expect(
        res.validation[ProductField.price],
        ProductIssue.priceTooManyDecimals,
      );
      expect(r.backend.count('PATCH'), 0);
    });
    test('409 INVALID_STATE (published meanwhile) reloads the truth', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      row['status'] = 'PUBLISHED';
      final res = await r.detail(id).update(_in(name: 'B'));
      expect(res.failure!.kind, ProductFailureKind.invalidState);
      await r.h.settle();
      expect(r.detailState(id).product!.isPublished, isTrue);
      expect(r.detailState(id).product!.name, 'A');
    });
    test(
      'network failure keeps the old product (no optimistic change)',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        await r.openDetail(id);
        r.backend.failNextMethod('PATCH', const FakeResponse.offline());
        final res = await r.detail(id).update(_in(name: 'B'));
        expect(res.failure!.kind, ProductFailureKind.network);
        expect(r.detailState(id).product!.name, 'A');
        expect(r.detailState(id).busy, isFalse);
      },
    );
    test('duplicate submission while running sends one PATCH', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'PATCH',
        FakeResponse(
          200,
          FakeProductBackend.error(500, 'X').body,
          gate: gate.future,
        ),
      );
      final first = r.detail(id).update(_in(name: 'B'));
      await r.h.settle();
      expect((await r.detail(id).update(_in(name: 'C'))).ignored, isTrue);
      gate.complete();
      await first;
      expect(r.backend.count('PATCH'), 1);
    });
  });

  group('publish and unpublish', () {
    test(
      'publish success: new status comes from the response, key sent',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        r.backend.images[id] = 1;
        await r.openDetail(id);
        final res = await r.detail(id).publish();
        expect(res.ok, isTrue);
        expect(r.detailState(id).product!.isPublished, isTrue);
        expect(r.backend.seen.last.path, endsWith('/publish'));
        expect(r.backend.seen.last.key, isNotNull);
      },
    );
    test(
      'IMAGE_REQUIRED: stays DRAFT, own failure kind, no local change',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        await r.openDetail(id);
        final res = await r.detail(id).publish();
        expect(res.ok, isFalse);
        expect(res.failure!.kind, ProductFailureKind.imageRequired);
        expect(r.detailState(id).product!.isDraft, isTrue);
        expect(r.detailState(id).busy, isFalse);
        expect(
          r.backend.count('GET', suffix: id),
          1,
          reason: 'no reload is needed',
        );
      },
    );
    test(
      'CATEGORY_NOT_PUBLISHED is a separate failure from IMAGE_REQUIRED',
      () async {
        r.backend.categoryStatuses[_cat] = 'DRAFT';
        final row = r.backend.add('A', categoryId: _cat);
        final id = row['id']! as String;
        r.backend.images[id] = 1;
        await r.openDetail(id);
        final res = await r.detail(id).publish();
        expect(res.failure!.kind, ProductFailureKind.categoryNotPublished);
        expect(r.detailState(id).product!.isDraft, isTrue);
      },
    );
    test(
      'publish retry after an unknown outcome reuses the SAME key',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        r.backend.images[id] = 1;
        await r.openDetail(id);
        r.backend.failNextMethod('POST', const FakeResponse.offline());
        expect(
          (await r.detail(id).publish()).failure!.kind,
          ProductFailureKind.network,
        );
        expect((await r.detail(id).publish()).ok, isTrue);
        final keys = r.backend.seen
            .where((s) => s.method == 'POST')
            .map((s) => s.key)
            .toList();
        expect(keys[0], keys[1]);
      },
    );
    test(
      'a definitive publish answer drops the key (next intent is new)',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        await r.openDetail(id);
        await r.detail(id).publish(); // IMAGE_REQUIRED, definitive
        r.backend.images[id] = 1;
        await r.detail(id).publish();
        final keys = r.backend.seen
            .where((s) => s.method == 'POST')
            .map((s) => s.key)
            .toList();
        expect(keys[0], isNot(keys[1]));
      },
    );
    test('IDEMPOTENCY_CONFLICT is surfaced as its own kind', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      r.backend.failNextMethod(
        'POST',
        FakeProductBackend.error(409, 'IDEMPOTENCY_CONFLICT'),
      );
      expect(
        (await r.detail(id).publish()).failure!.kind,
        ProductFailureKind.idempotencyConflict,
      );
    });
    test('duplicate publish while running sends one request', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      r.backend.images[id] = 1;
      await r.openDetail(id);
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'POST',
        FakeResponse(500, const {'x': 1}, gate: gate.future),
      );
      final first = r.detail(id).publish();
      await r.h.settle();
      expect((await r.detail(id).publish()).ignored, isTrue);
      gate.complete();
      await first;
      expect(r.backend.count('POST'), 1);
    });
    test('unpublish success and INVALID_STATE', () async {
      final row = r.backend.add('A', status: 'PUBLISHED');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r.detail(id).unpublish();
      expect(res.ok, isTrue);
      expect(r.detailState(id).product!.isDraft, isTrue);
      expect(r.backend.seen.last.key, isNull, reason: 'no key on unpublish');
      // Now a DRAFT: the server refuses (the client does not force transitions).
      await r.detail(id).load();
      row['status'] = 'DRAFT';
      final bad = await r.detail(id).unpublish();
      expect(bad.failure!.kind, ProductFailureKind.invalidState);
    });
    test('429 on publish is its own kind and keeps the key', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      r.backend.images[id] = 1;
      await r.openDetail(id);
      r.backend.failNextMethod(
        'POST',
        const FakeResponse(429, {'code': 'RATE_LIMITED', 'message': 'x'}),
      );
      expect(
        (await r.detail(id).publish()).failure!.kind,
        ProductFailureKind.rateLimited,
      );
      expect((await r.detail(id).publish()).ok, isTrue);
      final keys = r.backend.seen
          .where((s) => s.method == 'POST')
          .map((s) => s.key)
          .toList();
      expect(keys[0], keys[1]);
    });
  });

  group('delete', () {
    test('204 removes the product; state becomes deleted', () async {
      final row = r.backend.add('A');
      final id = row['id']! as String;
      await r.openDetail(id);
      final res = await r.detail(id).delete();
      expect(res.ok, isTrue);
      expect(r.detailState(id).status, ProductDetailStatus.deleted);
      expect(r.backend.rows, isEmpty);
    });
    test(
      'PRODUCT_HAS_MEDIA is refused, nothing is deleted, no success',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        r.backend.withMedia.add(id);
        await r.openDetail(id);
        final res = await r.detail(id).delete();
        expect(res.ok, isFalse);
        expect(res.failure!.kind, ProductFailureKind.productHasMedia);
        expect(r.detailState(id).status, ProductDetailStatus.ready);
        expect(r.backend.rows.length, 1);
      },
    );
    test(
      'server refusal of a published product is INVALID_STATE and reloads',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        await r.openDetail(id);
        row['status'] = 'PUBLISHED';
        final res = await r.detail(id).delete();
        expect(res.failure!.kind, ProductFailureKind.invalidState);
        await r.h.settle();
        expect(r.detailState(id).product!.isPublished, isTrue);
      },
    );
  });

  group('404 handling', () {
    test(
      'write 404 with the store still listed: Not Found, state reloads',
      () async {
        final row = r.backend.add('A');
        final id = row['id']! as String;
        await r.openDetail(id);
        r.backend.rows.clear();
        final res = await r.detail(id).update(_in(name: 'B'));
        expect(res.failure!.kind, ProductFailureKind.notFound);
        await r.h.settle();
        expect(r.detailState(id).status, ProductDetailStatus.error);
        expect(r.detailState(id).failure!.kind, ProductFailureKind.notFound);
      },
    );
  });

  group('tenant isolation, switching and stale responses', () {
    test('providers are keyed by tenant: no data crosses stores', () async {
      r.tenantsAnswer(
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
      );
      final other = FakeProductBackend(tenantCode: 'beta');
      other.add('Beta item');
      r.backend.add('Acme item');
      r.h.adapter.handler = (o, b) =>
          r.backend.handle(o, b) ?? other.handle(o, b);
      r.h.container.listen(merchantProductsProvider('acme'), (_, _) {});
      r.h.container.listen(merchantProductsProvider('beta'), (_, _) {});
      await r.h.settle();
      await r.h.settle();
      expect(
        r.h.container
            .read(merchantProductsProvider('acme'))
            .products
            .map((p) => p.name),
        ['Acme item'],
      );
      expect(
        r.h.container
            .read(merchantProductsProvider('beta'))
            .products
            .map((p) => p.name),
        ['Beta item'],
      );
      expect(
        r.backend.seen.every((s) => s.path.startsWith('/t/acme/')),
        isTrue,
      );
      expect(other.seen.every((s) => s.path.startsWith('/t/beta/')), isTrue);
    });
    test('an answer arriving after the screen left is ignored', () async {
      final gate = Completer<void>();
      r.backend.add('Old');
      r.backend.failNextMethod(
        'GET',
        FakeResponse(200, [
          FakeProductBackend().add('Ghost'),
        ], gate: gate.future),
      );
      final sub = r.h.container.listen(
        merchantProductsProvider('acme'),
        (_, _) {},
      );
      await r.h.settle();
      sub.close();
      await r.h.settle();
      gate.complete();
      await r.h.settle();
      // A fresh visit starts from loading, never from the stale answer.
      r.h.container.listen(merchantProductsProvider('acme'), (_, _) {});
      await r.h.settle();
      await r.h.settle();
      expect(
        r.h.container
            .read(merchantProductsProvider('acme'))
            .products
            .map((p) => p.name),
        ['Old'],
      );
    });
    test('a refresh supersedes an older in-flight list answer', () async {
      final gate = Completer<void>();
      r.backend.add('Fresh');
      r.backend.failNextMethod(
        'GET',
        FakeResponse(200, [
          FakeProductBackend().add('Stale'),
        ], gate: gate.future),
      );
      await r.openList();
      expect(r.listState.status, MerchantProductsStatus.loading);
      await r.list.load();
      gate.complete();
      await r.h.settle();
      expect(r.listState.products.map((p) => p.name), ['Fresh']);
    });
  });

  // M2 F-1 regression: a failed tenant-list revalidation after a Product 404
  // must never be read as "store absent" or as an access loss on its own.
  group('revalidation failure is not a revocation (F-1)', () {
    for (final reload in <String, FakeResponse>{
      'network error': const FakeResponse.offline(),
      '500': const FakeResponse(500, {'x': 1}),
      '503': const FakeResponse(503, {'x': 1}),
    }.entries) {
      test(
        'product 404 + tenant reload ${reload.key}: no false revocation, retry works',
        () async {
          final row = r.backend.add('Hat');
          final id = row['id']! as String;
          await r.openDetail(id);
          r.tenantsAnswer(reload.value);
          r.backend.failNextMethod(
            'PATCH',
            FakeProductBackend.error(404, 'NOT_FOUND'),
          );
          final res = await r.detail(id).update(_in(name: 'X'));
          expect(res.ok, isFalse);
          expect(res.failure!.kind, isNot(ProductFailureKind.accessRevoked));
          expect(
            res.failure!.kind,
            isNot(ProductFailureKind.notFound),
            reason: 'not presented as settled either',
          );
          expect(res.failure!.outcomeUnknown, isTrue, reason: 'retryable');
          await r.h.settle();
          expect(
            r.detailState(id).status,
            isNot(ProductDetailStatus.accessRevoked),
          );
          final t = r.h.container.read(merchantTenantsProvider);
          expect(t.status, MerchantTenantsStatus.error);
          expect(t.accessRevoked, isFalse);
          await r.recoverTenants();
          expect(r.detailState(id).status, ProductDetailStatus.ready);
          final again = await r.detail(id).update(_in(name: 'Cap'));
          expect(again.ok, isTrue, reason: 'no stale permanent revocation');
          expect(r.detailState(id).product!.name, 'Cap');
        },
      );
    }
    test('product 404 + list loaded + store absent: revoked', () async {
      final row = r.backend.add('Hat');
      final id = row['id']! as String;
      await r.openDetail(id);
      r.tenantsAnswer(FakeResponse(200, [tenantJson('other', 'Other')]));
      r.backend.failNextMethod(
        'PATCH',
        FakeProductBackend.error(404, 'NOT_FOUND'),
      );
      final res = await r.detail(id).update(_in(name: 'X'));
      expect(res.failure!.kind, ProductFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.detailState(id).status, ProductDetailStatus.accessRevoked);
      expect(r.detailState(id).product, isNull);
    });
    test('product 404 + the reload itself answers 403: revoked', () async {
      final row = r.backend.add('Hat');
      final id = row['id']! as String;
      await r.openDetail(id);
      r.tenantsAnswer(FakeProductBackend.error(403, 'FORBIDDEN'));
      r.backend.failNextMethod(
        'PATCH',
        FakeProductBackend.error(404, 'NOT_FOUND'),
      );
      final res = await r.detail(id).update(_in(name: 'X'));
      expect(res.failure!.kind, ProductFailureKind.accessRevoked);
    });
    test('direct 403 + failed reload is still revoked', () async {
      final row = r.backend.add('Secret');
      final id = row['id']! as String;
      await r.openDetail(id);
      r.tenantsAnswer(const FakeResponse.offline());
      r.backend.failNextMethod(
        'DELETE',
        FakeProductBackend.error(403, 'FORBIDDEN'),
      );
      final res = await r.detail(id).delete();
      expect(res.failure!.kind, ProductFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.detailState(id).status, ProductDetailStatus.accessRevoked);
    });
    test('list 404 + reload failure: error and retry, no revocation', () async {
      r.backend.add('Shoe');
      await r.openList();
      r.tenantsAnswer(const FakeResponse(500, {'x': 1}));
      r.backend.failNextMethod(
        'GET',
        FakeProductBackend.error(404, 'NOT_FOUND'),
      );
      await r.list.load();
      await r.h.settle();
      expect(r.listState.status, isNot(MerchantProductsStatus.accessRevoked));
      expect(r.listState.status, isNot(MerchantProductsStatus.ready));
      await r.recoverTenants();
      expect(r.listState.status, MerchantProductsStatus.ready);
    });
    test('list 404 + store still listed: revoked (tenant level)', () async {
      r.backend.add('Shoe');
      await r.openList();
      r.backend.failNextMethod(
        'GET',
        FakeProductBackend.error(404, 'NOT_FOUND'),
      );
      await r.list.load();
      await r.h.settle();
      expect(r.listState.status, MerchantProductsStatus.accessRevoked);
      expect(r.listState.products, isEmpty);
    });
    test(
      'normal tenant-list load failure: no product request, retry works',
      () async {
        r.backend.add('Shoe');
        r.tenantsAnswer(const FakeResponse(500, {'x': 1}));
        await r.openList();
        expect(r.listState.status, MerchantProductsStatus.idle);
        expect(r.backend.seen, isEmpty);
        await r.recoverTenants();
        expect(r.listState.status, MerchantProductsStatus.ready);
      },
    );
  });

  test('detail state copyWith overrides busy only', () {
    const s = ProductDetailState(status: ProductDetailStatus.loading);
    expect(s.copyWith(busy: true).busy, isTrue);
    expect(s.copyWith().busy, isFalse);
    expect(s.copyWith(busy: true).status, ProductDetailStatus.loading);
  });
}
